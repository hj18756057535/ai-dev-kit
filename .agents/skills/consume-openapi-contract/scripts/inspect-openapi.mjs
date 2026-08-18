#!/usr/bin/env node

import { createHash } from "node:crypto";
import { readFile, writeFile } from "node:fs/promises";
import { createRequire } from "node:module";
import { resolve } from "node:path";

const METHODS = new Set(["get", "put", "post", "delete", "options", "head", "patch", "trace", "query"]);

function fail(message) {
  throw new Error(message);
}

function usage() {
  return `inspect-openapi

Commands:
  summary     --input <file-or-url>
  operations  --input <file-or-url> [--tag <text>] [--path <text>] [--method <verb>]
  operation   --input <file-or-url> --method <verb> --path <exact-path>
  schemas     --input <file-or-url> [--name <text>]
  fingerprint --input <file-or-url>
  diff        --before <file-or-url> --after <file-or-url>

Common options:
  --timeout-ms <number>
  --bearer-env <environment-variable>
  --basic-user-env <environment-variable>
  --basic-password-env <environment-variable>
  --output <new-file>`;
}

function parseArgs(argv) {
  const [command, ...rest] = argv;
  if (!command || command === "--help" || command === "-h") {
    return { command: "help", options: {} };
  }

  const options = {};
  for (let index = 0; index < rest.length; index += 1) {
    const token = rest[index];
    if (!token.startsWith("--")) fail(`Unexpected argument: ${token}`);
    const name = token.slice(2);
    const value = rest[index + 1];
    if (!value || value.startsWith("--")) fail(`Missing value for --${name}`);
    options[name] = value;
    index += 1;
  }
  return { command, options };
}

function required(options, name) {
  const value = options[name];
  if (!value) fail(`Missing required option --${name}`);
  return value;
}

function timeoutValue(options) {
  const value = Number(options["timeout-ms"] ?? 30000);
  if (!Number.isInteger(value) || value <= 0) fail("--timeout-ms must be a positive integer");
  return value;
}

function buildHeaders(options) {
  const headers = { accept: "application/json, application/yaml, text/yaml, */*" };
  const bearerName = options["bearer-env"];
  const userName = options["basic-user-env"];
  const passwordName = options["basic-password-env"];

  if (bearerName && (userName || passwordName)) fail("Choose bearer or basic authentication, not both");
  if (bearerName) {
    const token = process.env[bearerName];
    if (!token) fail(`Environment variable ${bearerName} is empty or missing`);
    headers.authorization = `Bearer ${token}`;
  }
  if (userName || passwordName) {
    if (!userName || !passwordName) fail("Basic authentication requires both --basic-user-env and --basic-password-env");
    const user = process.env[userName];
    const password = process.env[passwordName];
    if (user === undefined || password === undefined) fail("Basic authentication environment variable is missing");
    headers.authorization = `Basic ${Buffer.from(`${user}:${password}`).toString("base64")}`;
  }
  return headers;
}

async function readSource(location, options) {
  if (/^https?:\/\//i.test(location)) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutValue(options));
    try {
      const response = await fetch(location, { headers: buildHeaders(options), signal: controller.signal });
      if (!response.ok) fail(`OpenAPI request failed with HTTP ${response.status}`);
      return await response.text();
    } finally {
      clearTimeout(timer);
    }
  }
  return readFile(resolve(location), "utf8");
}

function tryLoadYaml(text) {
  const candidates = [
    createRequire(resolve(process.cwd(), "package.json")),
    createRequire(import.meta.url),
  ];
  for (const requireFrom of candidates) {
    try {
      const yaml = requireFrom("yaml");
      const parse = yaml.parse ?? yaml.default?.parse;
      if (typeof parse === "function") return parse(text);
    } catch (error) {
      if (error?.code !== "MODULE_NOT_FOUND") throw error;
    }
  }
  fail('Input is not JSON. Install the "yaml" package in the target workspace or provide the JSON form of the contract.');
}

function parseDocument(text) {
  try {
    return JSON.parse(text);
  } catch {
    return tryLoadYaml(text);
  }
}

function detectSpec(document) {
  if (!document || typeof document !== "object" || Array.isArray(document)) fail("Contract root must be an object");
  if (document.swagger === "2.0") return { family: "Swagger", version: "2.0" };
  if (typeof document.openapi === "string" && /^3\.\d+(?:\.\d+)?(?:[-+].*)?$/.test(document.openapi)) {
    return { family: "OpenAPI", version: document.openapi };
  }
  fail("Supported contracts are Swagger 2.0 and OpenAPI 3.x");
}

function canonical(value) {
  if (Array.isArray(value)) return value.map(canonical);
  if (value && typeof value === "object") {
    return Object.fromEntries(Object.keys(value).sort().map((key) => [key, canonical(value[key])]));
  }
  return value;
}

function fingerprint(document) {
  return createHash("sha256").update(JSON.stringify(canonical(document))).digest("hex");
}

async function loadContract(location, options) {
  const text = await readSource(location, options);
  const document = parseDocument(text);
  const spec = detectSpec(document);
  return { location, document, spec, fingerprint: fingerprint(document) };
}

function info(contract) {
  return {
    source: contract.location,
    specification: contract.spec,
    title: contract.document.info?.title ?? null,
    apiVersion: contract.document.info?.version ?? null,
    fingerprint: contract.fingerprint,
  };
}

function operations(document) {
  const result = [];
  for (const [pathName, pathItem] of Object.entries(document.paths ?? {})) {
    if (!pathItem || typeof pathItem !== "object") continue;
    for (const [method, operation] of Object.entries(pathItem)) {
      if (!METHODS.has(method.toLowerCase()) || !operation || typeof operation !== "object") continue;
      result.push({
        method: method.toUpperCase(),
        path: pathName,
        operationId: operation.operationId ?? null,
        summary: operation.summary ?? null,
        tags: operation.tags ?? [],
        deprecated: operation.deprecated === true,
        parameterCount: [...(pathItem.parameters ?? []), ...(operation.parameters ?? [])].length,
        responses: Object.keys(operation.responses ?? {}).sort(),
      });
    }
  }
  return result.sort((left, right) => `${left.path}:${left.method}`.localeCompare(`${right.path}:${right.method}`));
}

function schemaEntries(document) {
  return Object.entries(document.components?.schemas ?? document.definitions ?? {}).sort(([left], [right]) => left.localeCompare(right));
}

function decodePointerPart(value) {
  return value.replace(/~1/g, "/").replace(/~0/g, "~");
}

function resolveLocalRef(document, ref) {
  if (!ref.startsWith("#/")) return undefined;
  let current = document;
  for (const part of ref.slice(2).split("/").map(decodePointerPart)) {
    current = current?.[part];
  }
  return current;
}

function collectReferences(document, value, local = new Map(), external = new Set()) {
  if (!value || typeof value !== "object") return { local, external };
  if (Array.isArray(value)) {
    value.forEach((item) => collectReferences(document, item, local, external));
    return { local, external };
  }
  if (typeof value.$ref === "string") {
    if (value.$ref.startsWith("#/")) {
      if (!local.has(value.$ref)) {
        const resolved = resolveLocalRef(document, value.$ref);
        local.set(value.$ref, resolved ?? null);
        collectReferences(document, resolved, local, external);
      }
    } else {
      external.add(value.$ref);
    }
  }
  Object.values(value).forEach((item) => collectReferences(document, item, local, external));
  return { local, external };
}

function selectOperation(document, pathName, methodName) {
  const pathItem = document.paths?.[pathName];
  if (!pathItem) fail(`Path not found: ${pathName}`);
  const method = methodName.toLowerCase();
  const operation = pathItem[method];
  if (!operation) fail(`Operation not found: ${methodName.toUpperCase()} ${pathName}`);
  const refs = collectReferences(document, { pathParameters: pathItem.parameters ?? [], operation });
  return {
    method: method.toUpperCase(),
    path: pathName,
    pathParameters: pathItem.parameters ?? [],
    operation,
    localReferences: Object.fromEntries(refs.local),
    externalReferences: [...refs.external].sort(),
  };
}

function operationMap(document) {
  const map = new Map();
  for (const item of operations(document)) {
    const selected = selectOperation(document, item.path, item.method);
    map.set(`${item.method} ${item.path}`, canonical(selected));
  }
  return map;
}

function compareMaps(before, after) {
  const beforeKeys = new Set(before.keys());
  const afterKeys = new Set(after.keys());
  return {
    added: [...afterKeys].filter((key) => !beforeKeys.has(key)).sort(),
    removed: [...beforeKeys].filter((key) => !afterKeys.has(key)).sort(),
    changed: [...beforeKeys]
      .filter((key) => afterKeys.has(key) && JSON.stringify(before.get(key)) !== JSON.stringify(after.get(key)))
      .sort(),
  };
}

function schemaMap(document) {
  return new Map(schemaEntries(document).map(([name, schema]) => [name, canonical(schema)]));
}

async function execute(command, options) {
  if (command === "help") return { usage: usage() };
  if (command === "diff") {
    const before = await loadContract(required(options, "before"), options);
    const after = await loadContract(required(options, "after"), options);
    const operationDiff = compareMaps(operationMap(before.document), operationMap(after.document));
    const schemaDiff = compareMaps(schemaMap(before.document), schemaMap(after.document));
    return {
      before: info(before),
      after: info(after),
      operations: operationDiff,
      schemas: schemaDiff,
      requiresSemanticReview: operationDiff.removed.length > 0 || operationDiff.changed.length > 0 || schemaDiff.removed.length > 0 || schemaDiff.changed.length > 0,
    };
  }

  const contract = await loadContract(required(options, "input"), options);
  if (command === "summary") {
    return {
      ...info(contract),
      pathCount: Object.keys(contract.document.paths ?? {}).length,
      operationCount: operations(contract.document).length,
      schemaCount: schemaEntries(contract.document).length,
      servers: contract.document.servers ?? null,
      swagger2Host: contract.document.host ?? null,
      swagger2BasePath: contract.document.basePath ?? null,
    };
  }
  if (command === "fingerprint") return info(contract);
  if (command === "operations") {
    const tag = options.tag?.toLowerCase();
    const pathFilter = options.path?.toLowerCase();
    const method = options.method?.toUpperCase();
    const selected = operations(contract.document).filter((item) =>
      (!tag || item.tags.some((value) => String(value).toLowerCase().includes(tag))) &&
      (!pathFilter || item.path.toLowerCase().includes(pathFilter)) &&
      (!method || item.method === method));
    return { contract: info(contract), count: selected.length, operations: selected };
  }
  if (command === "operation") {
    return { contract: info(contract), ...selectOperation(contract.document, required(options, "path"), required(options, "method")) };
  }
  if (command === "schemas") {
    const nameFilter = options.name?.toLowerCase();
    const selected = schemaEntries(contract.document)
      .filter(([name]) => !nameFilter || name.toLowerCase().includes(nameFilter))
      .map(([name, schema]) => ({ name, schema }));
    return { contract: info(contract), count: selected.length, schemas: selected };
  }
  fail(`Unknown command: ${command}`);
}

async function emit(result, options) {
  const output = `${JSON.stringify(result, null, 2)}\n`;
  if (options.output) {
    await writeFile(resolve(options.output), output, { encoding: "utf8", flag: "wx" });
    process.stdout.write(`${resolve(options.output)}\n`);
    return;
  }
  process.stdout.write(output);
}

try {
  const { command, options } = parseArgs(process.argv.slice(2));
  await emit(await execute(command, options), options);
} catch (error) {
  process.stderr.write(`inspect-openapi: ${error.message}\n`);
  process.exitCode = 1;
}

