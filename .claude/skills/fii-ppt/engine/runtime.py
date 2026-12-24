"""按命令准备运行环境。下载和构建缓存都在用户目录，绝不改系统 PATH。"""
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

HERE = Path(__file__).resolve().parent
CACHE = Path(os.environ.get("FII_PPT_CACHE") or Path.home() / ".cache" / "fii-ppt").resolve()
OFFLINE = os.environ.get("FII_PPT_OFFLINE") == "1"
WIN = os.name == "nt"
NODE_VERSION = "24.11.1"
PLATFORM = {"Windows": "win", "Darwin": "darwin", "Linux": "linux"}.get(platform.system())
ARCH = {"amd64": "x64", "x86_64": "x64", "arm64": "arm64", "aarch64": "arm64"}.get(platform.machine().lower())


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()[:12]


def fetch(url):
    if OFFLINE:
        raise RuntimeError(f"离线缓存不完整，请预先在同平台执行 setup 并复制 {CACHE}")
    with urllib.request.urlopen(url, timeout=90) as response:
        return response.read()


def unpack(url, dest, checksum=None):
    payload = fetch(url)
    if checksum and hashlib.sha256(payload).hexdigest() != checksum:
        raise RuntimeError("运行时校验失败，停止解压")
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        archive = Path(tmp) / url.rsplit("/", 1)[1]
        archive.write_bytes(payload)
        if url.endswith(".zip"):
            with zipfile.ZipFile(archive) as z:
                z.extractall(tmp)
                if not WIN:
                    for info in z.infolist():
                        if info.external_attr >> 16 & 0o111:
                            (Path(tmp) / info.filename).chmod(0o755)
        else:
            subprocess.run(["tar", "-xf", archive, "-C", tmp], check=True)
        root, = [p for p in Path(tmp).iterdir() if p.is_dir()]
        root.rename(dest)


def compatible(version):
    return (22, 18, 0) <= version < (23,) or (24, 11, 0) <= version < (25,)


def node_runtime(require_npm=False):
    root = CACHE / ("node-" + NODE_VERSION)
    exe = "node.exe" if WIN else "bin/node"
    candidates = [os.getenv("FII_PPT_NODE"), root / exe, shutil.which("node")]
    candidates += sorted((Path.home() / "AppData/Local/mise/installs/node").glob("*/node.exe"), reverse=True)
    candidates.append(Path.home() / ".cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node.exe")
    for path in filter(None, candidates):
        if not Path(path).is_file() or "shims" in Path(path).parts:
            continue
        if require_npm and not Path(path).with_name("npm.cmd" if WIN else "npm").is_file():
            continue
        try:
            raw = subprocess.check_output([path, "-p", "process.versions.node"], text=True, timeout=8)
            if compatible(tuple(map(int, raw.strip().split(".")))):
                return Path(path)
        except (ValueError, OSError, subprocess.SubprocessError):
            continue
    if not PLATFORM or not ARCH:
        raise RuntimeError("请通过 FII_PPT_NODE 指定兼容的 Node.js")
    base = f"https://nodejs.org/dist/v{NODE_VERSION}/"
    filename = f"node-v{NODE_VERSION}-{PLATFORM}-{ARCH}" + (".zip" if WIN else ".tar.gz")
    hashes = dict(line.split()[::-1] for line in fetch(base + "SHASUMS256.txt").decode().splitlines())
    unpack(base + filename, root, hashes[filename])
    return root / exe


def python_packages():
    check = ("import pptx,lxml.etree,xlsxwriter;from importlib.metadata import version;"
             "assert int(version('python-pptx').split('.')[0])>=1 and lxml.etree.LXML_VERSION[0]>=5 "
             "and int(xlsxwriter.__version__.split('.')[0])>=3")
    req = HERE / "requirements.txt"
    env = CACHE / f"py{sys.version_info.major}{sys.version_info.minor}-{digest(req)}"
    exe = "Scripts/python.exe" if WIN else "bin/python"
    for candidate in (env / exe, Path(sys.executable), HERE / ".venv" / exe):
        if candidate.is_file() and subprocess.run([candidate, "-c", check], stderr=subprocess.DEVNULL).returncode == 0:
            return candidate
    if OFFLINE and not (CACHE / "wheels").is_dir():
        raise RuntimeError(f"离线模式缺少 Python 包，请将预下载的依赖放入 {CACHE / 'wheels'}")
    subprocess.run([sys.executable, "-m", "venv", env], check=True)
    options = ["--no-index", "--find-links", CACHE / "wheels"] if OFFLINE else []
    subprocess.run([env / exe, "-m", "pip", "install", "--disable-pip-version-check", *options, "-r", req], check=True)
    subprocess.run([env / exe, "-c", check], check=True)
    return env / exe


def slidev_runtime():
    node = node_runtime()
    os.environ["PATH"] = str(node.parent) + os.pathsep + os.environ.get("PATH", "")
    lock = HERE / "package-lock.json"
    base = CACHE / ("slidev-" + digest(lock))
    cli = Path("node_modules/@slidev/cli/bin/slidev.mjs")
    def ready(directory):
        try:
            for name, version in json.loads((HERE / "package.json").read_text("utf-8"))["devDependencies"].items():
                if json.loads((directory / "node_modules" / name / "package.json").read_text("utf-8"))["version"] != version:
                    return False
            return (directory / cli).is_file()
        except (OSError, ValueError, KeyError):
            return False
    if not ready(base) and ready(HERE):
        return node, HERE / cli, HERE / "theme"
    if not ready(base):
        npm_name = "npm.cmd" if WIN else "npm"
        npm = shutil.which(npm_name)
        if not npm or "shims" in Path(npm).parts:
            node = node_runtime(require_npm=True)
            npm = node.with_name(npm_name)
            os.environ["PATH"] = str(node.parent) + os.pathsep + os.environ["PATH"]
        if base.exists():
            raise RuntimeError(f"已有缓存不完整，请指定空白 FII_PPT_CACHE 重试：{base}")
        CACHE.mkdir(exist_ok=True, parents=True)
        with tempfile.TemporaryDirectory(dir=CACHE) as tmp:
            stage = Path(tmp) / "install"
            stage.mkdir()
            for f in (lock, HERE / "package.json"):
                shutil.copy2(f, stage)
            subprocess.run([npm, "ci", "--include=dev", "--no-fund", "--no-audit", "--ignore-scripts",
                            "--offline" if OFFLINE else "--prefer-offline"], cwd=stage, check=True)
            if not ready(stage):
                raise RuntimeError("Slidev 依赖不完整")
            stage.rename(base)
    # 主题位于缓存的 node_modules 旁，避免向用户项目写链接或安装依赖。
    theme = HERE / "theme"
    key = hashlib.sha256()
    for f in sorted(theme.rglob("*")):
        if f.is_file():
            key.update(str(f.relative_to(theme)).encode())
            key.update(f.read_bytes())
    target = base / ("theme-" + key.hexdigest()[:12])
    if not target.is_dir():
        with tempfile.TemporaryDirectory(dir=base) as tmp:
            shutil.copytree(theme, Path(tmp) / "theme").rename(target)
    return node, base / cli, target


def browser(node):
    probe = subprocess.run([node, HERE / "export/capture.mjs", "--find-browser"], capture_output=True, encoding="utf-8")
    if probe.returncode == 0:
        return probe.stdout.strip()
    key = {("win", "x64"): "win64", ("linux", "x64"): "linux64",
           ("darwin", "arm64"): "mac-arm64", ("darwin", "x64"): "mac-x64"}.get((PLATFORM, ARCH))
    if not key:
        raise RuntimeError("此平台请通过 CHROME_BIN 指定 Chrome 或 Edge")
    target = CACHE / ("headless-" + key)
    if not target.exists():
        meta = json.loads(fetch("https://googlechromelabs.github.io/chrome-for-testing/last-known-good-versions-with-downloads.json"))
        choices = meta["channels"]["Stable"]["downloads"]["chrome-headless-shell"]
        url = next(c["url"] for c in choices if c["platform"] == key)
        if not url.startswith("https://storage.googleapis.com/chrome-for-testing-public/"):
            raise RuntimeError("无法确认浏览器下载来源")
        unpack(url, target)
    binary = target / ("chrome-headless-shell.exe" if WIN else "chrome-headless-shell")
    subprocess.run([binary, "--version"], check=True, timeout=10)
    return str(binary)


def prepare(command):
    if command in ("setup", "export"):
        python = python_packages()
        if python != Path(sys.executable):
            raise SystemExit(subprocess.call([python, "-X", "utf8", "-B", *sys.argv]))
    node, cli, theme = slidev_runtime()
    if command != "preview":
        os.environ["CHROME_BIN"] = browser(node)
    if command == "setup":
        print("Python:", sys.executable, "\nNode:", node, "\nSlidev:", cli, "\nBrowser:", os.environ["CHROME_BIN"])
    return [str(node), str(cli)], theme.as_posix()
