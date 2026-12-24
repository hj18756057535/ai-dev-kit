#!/usr/bin/env node
/**
 * Zero-dependency headless Chromium CDP capturer for Slidev -> slides.json (+ optional PNGs).
 * Requires Node >= 22 (uses built-in fetch + WebSocket) and any local Chrome / Playwright Chromium binary.
 */
import { spawn } from 'node:child_process'
import fs from 'node:fs'
import fsp from 'node:fs/promises'
import net from 'node:net'
import os from 'node:os'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const __dirname = path.dirname(fileURLToPath(import.meta.url))

function parseArgs(argv) {
  const out = { url: 'http://127.0.0.1:3030', pages: 0, out: '', screenshots: '', chrome: '', waitMs: 500 }
  for (let i = 0; i < argv.length; i++) {
    const k = argv[i]
    if (k === '--url') out.url = argv[++i]
    else if (k === '--pages') out.pages = parseInt(argv[++i], 10) || 0
    else if (k === '--out') out.out = argv[++i]
    else if (k === '--screenshots') out.screenshots = argv[++i]
    else if (k === '--chrome') out.chrome = argv[++i]
    else if (k === '--font') out.font = argv[++i]
    else if (k === '--wait') out.waitMs = parseInt(argv[++i], 10) || 500
  }
  if (!out.out) throw new Error('--out <slides.json> is required')
  return out
}

function findChrome(explicit) {
  const candidates = []
  if (explicit) candidates.push(explicit)
  if (process.env.CHROME_BIN) candidates.push(process.env.CHROME_BIN)

  // Playwright cached Chromium / headless shell (macOS, Linux, Windows)
  const pwRoots = [
    path.join(os.homedir(), 'Library', 'Caches', 'ms-playwright'),
    path.join(os.homedir(), '.cache', 'ms-playwright'),
    ...(process.env.LOCALAPPDATA ? [path.join(process.env.LOCALAPPDATA, 'ms-playwright')] : []),
  ]
  for (const pwRoot of pwRoots) {
    if (!fs.existsSync(pwRoot)) continue
    const dirs = fs.readdirSync(pwRoot).sort().reverse()
    for (const d of dirs) {
      if (d.startsWith('chromium_headless_shell-')) {
        for (const rel of [
          ['chrome-headless-shell-mac-arm64', 'chrome-headless-shell'],
          ['chrome-headless-shell-mac-x64', 'chrome-headless-shell'],
          ['chrome-linux', 'headless_shell'],
          ['chrome-headless-shell-linux64', 'chrome-headless-shell'],
          ['chrome-win', 'headless_shell.exe'],
        ]) {
          candidates.push(path.join(pwRoot, d, ...rel))
        }
      }
      if (d.startsWith('chromium-')) {
        for (const rel of [
          ['chrome-mac-arm64', 'Google Chrome for Testing.app', 'Contents', 'MacOS', 'Google Chrome for Testing'],
          ['chrome-mac-x64', 'Google Chrome for Testing.app', 'Contents', 'MacOS', 'Google Chrome for Testing'],
          ['chrome-mac', 'Chromium.app', 'Contents', 'MacOS', 'Chromium'],
          ['chrome-linux', 'chrome'],
          ['chrome-win', 'chrome.exe'],
        ]) {
          candidates.push(path.join(pwRoot, d, ...rel))
        }
      }
    }
  }

  // Standard system browsers (macOS, Linux, Windows)
  candidates.push(
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
    '/Applications/Chromium.app/Contents/MacOS/Chromium',
    '/usr/bin/google-chrome',
    '/usr/bin/google-chrome-stable',
    '/usr/bin/chromium',
    '/usr/bin/chromium-browser',
    '/usr/bin/microsoft-edge',
    'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    'C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe',
    'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
    'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
  )
  if (process.env.LOCALAPPDATA) {
    candidates.push(path.join(process.env.LOCALAPPDATA, 'Google', 'Chrome', 'Application', 'chrome.exe'))
  }

  for (const c of candidates) {
    if (c && fs.existsSync(c)) return c
  }
  throw new Error('No Chrome/Chromium binary found. Set CHROME_BIN or install Google Chrome.')
}

function getFreePort() {
  return new Promise((resolve, reject) => {
    const srv = net.createServer()
    srv.listen(0, '127.0.0.1', () => {
      const { port } = srv.address()
      srv.close(() => resolve(port))
    })
    srv.on('error', reject)
  })
}

async function waitForDevTools(port, timeoutMs = 15000) {
  const deadline = Date.now() + timeoutMs
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`http://127.0.0.1:${port}/json/list`)
      if (res.ok) {
        const list = await res.json()
        const page = list.find(t => t.type === 'page' && t.webSocketDebuggerUrl)
        if (page) return page.webSocketDebuggerUrl
      }
    } catch {}
    await new Promise(r => setTimeout(r, 150))
  }
  throw new Error('Timed out waiting for headless Chrome DevTools endpoint')
}

class CDPClient {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl)
    this.nextId = 1
    this.pending = new Map()
    this.ready = new Promise((resolve, reject) => {
      this.ws.addEventListener('open', resolve, { once: true })
      this.ws.addEventListener('error', reject, { once: true })
    })
    this.ws.addEventListener('message', (ev) => {
      const msg = JSON.parse(String(ev.data))
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id)
        this.pending.delete(msg.id)
        if (msg.error) reject(new Error(msg.error.message || JSON.stringify(msg.error)))
        else resolve(msg.result)
      }
    })
  }

  async send(method, params = {}) {
    await this.ready
    const id = this.nextId++
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject })
      this.ws.send(JSON.stringify({ id, method, params }))
    })
  }

  async evaluate(expression, awaitPromise = true) {
    const res = await this.send('Runtime.evaluate', {
      expression,
      returnByValue: true,
      awaitPromise,
    })
    if (res.exceptionDetails) {
      const desc = res.exceptionDetails.exception?.description || res.exceptionDetails.text
      throw new Error(`Page evaluation error: ${desc}`)
    }
    return res.result?.value
  }

  close() {
    try { this.ws.close() } catch {}
  }
}

async function waitForSelector(cdp, selector, timeoutMs = 15000) {
  const deadline = Date.now() + timeoutMs
  while (Date.now() < deadline) {
    const ok = await cdp.evaluate(`Boolean(document.querySelector(${JSON.stringify(selector)}))`, false)
    if (ok) return
    await new Promise(r => setTimeout(r, 120))
  }
  throw new Error(`Timed out waiting for selector: ${selector}`)
}

async function main() {
  if (process.argv.includes('--find-browser')) {
    console.log(findChrome())
    return
  }
  const args = parseArgs(process.argv.slice(2))
  const chromeBin = findChrome(args.chrome)
  const extractSrc = await fsp.readFile(path.join(__dirname, 'extract.js'), 'utf8')
  const port = await getFreePort()
  const profileDir = await fsp.mkdtemp(path.join(os.tmpdir(), 'fii-ppt-chrome-'))

  const isHeadlessShell = /headless[-_]shell/.test(path.basename(chromeBin))
  const chromeArgs = [
    ...(isHeadlessShell ? [] : ['--headless=new']),
    `--remote-debugging-port=${port}`,
    '--remote-debugging-address=127.0.0.1',
    `--user-data-dir=${profileDir}`,
    '--no-first-run',
    '--no-default-browser-check',
    '--disable-gpu',
    '--disable-extensions',
    '--disable-background-networking',
    '--window-size=1920,1080',
    'about:blank',
  ]

  const child = spawn(chromeBin, chromeArgs, { stdio: ['ignore', 'ignore', 'pipe'] })
  let stderr = ''
  child.stderr.on('data', d => { stderr += d.toString() })

  let cdp = null
  try {
    const wsUrl = await waitForDevTools(port)
    cdp = new CDPClient(wsUrl)
    await cdp.send('Page.enable')
    await cdp.send('Runtime.enable')
    await cdp.send('Emulation.setDeviceMetricsOverride', {
      width: 1920,
      height: 1080,
      deviceScaleFactor: 1,
      mobile: false,
    })

    const baseUrl = args.url.replace(/\/$/, '')
    await cdp.send('Page.navigate', { url: `${baseUrl}/1` })
    await waitForSelector(cdp, '.slidev-page-1 .slidev-layout', 65000)

    let totalPages = args.pages
    if (!totalPages) {
      totalPages = await cdp.evaluate(`(() => {
        const foot = document.querySelector('.slidev-page-1 .foot b');
        if (foot && /\\d+\\/(\\d+)/.test(foot.textContent)) return parseInt(RegExp.$1, 10);
        return 0;
      })()`, false)
    }
    if (!totalPages) {
      // Cover slides omit page numbers; probe slide 2's footer or slidev overview
      await cdp.send('Page.navigate', { url: `${baseUrl}/2` })
      await new Promise(r => setTimeout(r, 600))
      totalPages = await cdp.evaluate(`(() => {
        const foot = document.querySelector('.slidev-page-2 .foot b');
        if (foot && /\\d+\\/(\\d+)/.test(foot.textContent)) return parseInt(RegExp.$1, 10);
        return 1;
      })()`, false)
      await cdp.send('Page.navigate', { url: `${baseUrl}/1` })
      await waitForSelector(cdp, '.slidev-page-1 .slidev-layout', 15000)
    }

    if (args.screenshots) {
      await fsp.mkdir(args.screenshots, { recursive: true })
    }

    const all = []
    for (let n = 1; n <= totalPages; n++) {
      if (n > 1) {
        await cdp.send('Page.navigate', { url: `${baseUrl}/${n}` })
      }
      await waitForSelector(cdp, `.slidev-page-${n} .slidev-layout`, 15000)
      if (args.font) {
        await cdp.evaluate(`document.querySelectorAll('.slidev-layout, .slidev-layout *').forEach(el => el.style.setProperty('font-family', ${JSON.stringify(args.font)}, 'important'))`)
      }
      await cdp.evaluate(`(async () => {
        if (document.fonts && document.fonts.ready) await document.fonts.ready;
        const imgs = [...document.querySelectorAll('.slidev-page-${n} img')];
        await Promise.all(imgs.map(im => im.complete ? Promise.resolve() : new Promise(r => { im.onload = r; im.onerror = r; })));
      })()`, true)
      await new Promise(r => setTimeout(r, args.waitMs))

      const slideData = await cdp.evaluate(`(${extractSrc})(${n})`, true)
      if (slideData.total && slideData.total !== totalPages)
        throw new Error(`Expected ${totalPages} slides, Slidev rendered ${slideData.total}`)
      all.push(slideData)

      if (args.screenshots) {
        const shot = await cdp.send('Page.captureScreenshot', { format: 'png' })
        await fsp.writeFile(
          path.join(args.screenshots, `slide-${String(n).padStart(2, '0')}.png`),
          Buffer.from(shot.data, 'base64'),
        )
      }
      console.log(`captured slide ${n}/${totalPages} (${slideData.items.length} items, layout=${slideData.layout}, transition=${slideData.transition})`)
    }

    await fsp.mkdir(path.dirname(path.resolve(args.out)), { recursive: true })
    await fsp.writeFile(args.out, JSON.stringify(all))
    console.log(`wrote ${args.out} (${all.length} slides)`)
  } catch (err) {
    if (stderr.trim()) console.error(stderr.trim())
    throw err
  } finally {
    if (cdp) cdp.close()
    try { child.kill('SIGTERM') } catch {}
    await new Promise(r => setTimeout(r, 200))
    try { child.kill('SIGKILL') } catch {}
    if (path.dirname(profileDir) !== os.tmpdir() || !path.basename(profileDir).startsWith('fii-ppt-chrome-')) throw new Error('Unexpected profile path')
    await fsp.rm(profileDir, { recursive: true, force: true, maxRetries: 6, retryDelay: 250 })
  }
}

main().catch((err) => {
  console.error(err)
  process.exit(1)
})
