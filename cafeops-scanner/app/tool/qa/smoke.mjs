// Real-life smoke test of a release build (tool/ship.sh, steps 3 and 5).
// Headless Chrome films a printed barcode through a fake camera, the way a
// phone camera would, and the test walks the app through its accessibility
// tree (`?qa=1`).
//
// Usage: node tool/qa/smoke.mjs <base url> [build label]
// Screenshots go to build/qa/<host>/.
import { spawn, execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const [, , baseArg, label] = process.argv;
if (!baseArg) throw new Error('usage: smoke.mjs <base url> [build label]');
const base = baseArg.replace(/\/$/, '');
const fixtures = fileURLToPath(new URL('./fixtures/', import.meta.url));
const outDir = join('build', 'qa', new URL(base).host.replace(/[^\w.-]/g, '_'));
rmSync(outDir, { recursive: true, force: true });
mkdirSync(outDir, { recursive: true });

const UA = {
  android: 'Mozilla/5.0 (Linux; Android 15; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Mobile Safari/537.36',
  iphone: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1',
};
const PRODUCT = /Facial Tissue 3-pack/; // GTIN 036000291452, printed in the barcode fixture
const QR_TAG = 'QR-104202';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const tmp = mkdtempSync(join(tmpdir(), 'dock-qa-'));

// Chrome loops a .y4m file as the camera feed.
const video = join(tmp, 'barcode.y4m');
execFileSync('ffmpeg', ['-v', 'error', '-loop', '1', '-i', join(fixtures, 'barcode-036000291452.png'),
  '-frames:v', '10', '-r', '10', '-pix_fmt', 'yuv420p', '-y', video]);
const qrDataUrl = 'data:image/png;base64,' + readFileSync(join(fixtures, 'qr-QR-104202.png')).toString('base64');

const port = 9300 + Math.floor(Math.random() * 600);
const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', [
  '--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${join(tmp, 'profile')}`,
  '--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream',
  `--use-file-for-fake-video-capture=${video}`, '--window-size=400,820', '--no-first-run', 'about:blank',
], { stdio: 'ignore' });

let ws;
let nextId = 0;
const pending = new Map();
let exceptions = [];

async function connect() {
  for (let i = 0; i < 75; i++) {
    try {
      const page = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === 'page');
      if (page) return page.webSocketDebuggerUrl;
    } catch {}
    await sleep(200);
  }
  throw new Error('Chrome did not start');
}

function send(method, params = {}) {
  return new Promise((resolve, reject) => {
    const id = ++nextId;
    pending.set(id, (msg) => (msg.error ? reject(new Error(`${method}: ${msg.error.message}`)) : resolve(msg.result)));
    ws.send(JSON.stringify({ id, method, params }));
  });
}

async function evaluate(expression) {
  const r = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
  if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description ?? r.exceptionDetails.text);
  return r.result.value;
}

// The smallest semantics node whose label or text matches, with its centre.
const find = (re) => evaluate(`(() => {
  const re = new RegExp(${JSON.stringify(re.source)}, ${JSON.stringify(re.flags)});
  let best = null;
  for (const e of document.querySelectorAll('flt-semantics')) {
    if (!re.test((e.getAttribute('aria-label') || '') + ' ' + e.textContent)) continue;
    const r = e.getBoundingClientRect();
    if (!r.width || !r.height) continue;
    if (!best || r.width * r.height < best.area) best = { area: r.width * r.height, x: r.x + r.width / 2, y: r.y + r.height / 2 };
  }
  return best;
})()`);

async function waitFor(re, timeout = 30000) {
  const end = Date.now() + timeout;
  while (Date.now() < end) {
    const hit = await find(re).catch(() => null);
    if (hit) return hit;
    await sleep(250);
  }
  throw new Error(`"${re.source}" not on screen after ${timeout / 1000}s`);
}

async function tap(re) {
  const { x, y } = await waitFor(re);
  for (const type of ['mousePressed', 'mouseReleased']) {
    await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
  }
}

async function screenshot(name) {
  const r = await send('Page.captureScreenshot', { format: 'png' });
  writeFileSync(join(outDir, `${name}.png`), Buffer.from(r.data, 'base64'));
}

async function open(path, ua = UA.android) {
  await send('Emulation.setUserAgentOverride', { userAgent: ua });
  await send('Page.navigate', { url: base + path });
}

// A fresh start, as on a phone that has never received anything (keeps the
// installed service worker).
const clearAppData = () => send('Storage.clearDataForOrigin', { origin: new URL(base).origin, storageTypes: 'indexeddb,local_storage' });

const results = [];
async function scenario(name, run) {
  exceptions = [];
  const slug = name.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/-$/, '');
  try {
    const note = await run();
    if (exceptions.length) throw new Error(`uncaught error: ${exceptions[0]}`);
    await screenshot(slug);
    results.push(true);
    console.log(`  ✓ ${name}${note ? ` (${note})` : ''}`);
  } catch (e) {
    results.push(false);
    console.log(`  ✗ ${name}: ${e.message}`);
    await screenshot(`FAILED-${slug}`).catch(() => {});
  }
}

try {
  ws = new WebSocket(await connect());
  await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id && pending.has(d.id)) { pending.get(d.id)(d); pending.delete(d.id); }
    if (d.method === 'Runtime.exceptionThrown') {
      exceptions.push(d.params.exceptionDetails.exception?.description ?? d.params.exceptionDetails.text);
    }
  };
  await send('Runtime.enable');
  await send('Page.enable');
  await send('Network.enable');
  await send('Emulation.setDeviceMetricsOverride', { width: 400, height: 820, deviceScaleFactor: 1, mobile: true });

  await scenario('App starts on New receiving', async () => {
    await open('/?qa=1');
    await waitFor(/New receiving/);
    if (label) await waitFor(new RegExp('Build ' + label.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')));
    return label ? `shows Build ${label}` : '';
  });

  await scenario('Starts offline from the service worker', async () => {
    const cached = await evaluate(`Promise.race([
      navigator.serviceWorker.ready.then(async () => {
        const keys = await caches.keys();
        const pre = keys.find((k) => k.includes('precache'));
        return pre ? (await (await caches.open(pre)).keys()).length : 0;
      }),
      new Promise((r) => setTimeout(() => r(-1), 60000)),
    ])`);
    if (cached <= 0) throw new Error(cached < 0 ? 'service worker never became ready' : 'nothing precached');
    await send('Network.emulateNetworkConditions', { offline: true, latency: 0, downloadThroughput: -1, uploadThroughput: -1 });
    try {
      await open('/?qa=1');
      await waitFor(/New receiving/);
    } finally {
      await send('Network.emulateNetworkConditions', { offline: false, latency: 0, downloadThroughput: -1, uploadThroughput: -1 });
    }
    return `${cached} files cached`;
  });

  const engine = () => evaluate(`window.BarcodeDetectionAPI ? 'fallback reader' : 'built-in detector'`);
  const scanBarcode = async (query, ua) => {
    await send('Page.navigate', { url: 'about:blank' }); // closes the app's database
    await clearAppData();
    await open(`/?qa=1&camera=real${query}`, ua);
    await tap(/Skip/);
    await waitFor(/Capture photo/);
    await sleep(2500); // camera starts, focuses, finds the barcode
    await tap(/Capture photo/);
    await waitFor(PRODUCT, 20000);
  };

  await scenario('Android: camera reads the barcode', async () => {
    await scanBarcode('', UA.android);
    return `${await engine()}`;
  });

  await scenario('iPhone: camera reads the barcode', async () => {
    await scanBarcode('&barcode=zxing', UA.iphone);
    return `${await engine()}`;
  });

  await scenario('iPhone: fallback reader reads a QR tag', async () => {
    const read = await evaluate(`(async () => {
      const img = new Image();
      img.src = ${JSON.stringify(qrDataUrl)};
      await img.decode();
      const found = await new BarcodeDetectionAPI.BarcodeDetector({ formats: ['qr_code'] }).detect(img);
      return found.map((c) => c.rawValue).join(', ');
    })()`);
    if (read !== QR_TAG) throw new Error(`read "${read}", expected ${QR_TAG}`);
    return read;
  });
} finally {
  try { await send('Browser.close'); } catch {}
  chrome.kill();
  await sleep(300);
  rmSync(tmp, { recursive: true, force: true });
}

const failed = results.filter((ok) => !ok).length;
console.log(`  Screenshots: ${outDir}/`);
if (failed || results.length === 0) {
  console.error(`\n${failed || 'All'} smoke test(s) failed.`);
  process.exit(1);
}
