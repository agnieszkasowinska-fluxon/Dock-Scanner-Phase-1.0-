// Checks the deployed site serves this build, completely (tool/ship.sh,
// step 5). Usage: node tool/qa/check_live.mjs https://dock-scanner.vercel.app "<build label>"
const [, , baseArg, label] = process.argv;
const base = baseArg.replace(/\/$/, '');
const failures = [];
const check = (ok, what) => {
  console.log(`  ${ok ? '✓' : '✗'} ${what}`);
  if (!ok) failures.push(what);
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// The production alias can take a few seconds to point at the new deployment.
let live = '';
for (let i = 0; i < 40 && live !== label; i++) {
  if (i) await sleep(3000);
  try {
    live = (await (await fetch(`${base}/build.json?t=${Date.now()}`, { cache: 'no-store' })).json()).build;
  } catch {}
}
check(live === label, `${base} serves build "${label}"${live !== label ? ` (serves "${live}")` : ''}`);

const index = await fetch(`${base}/`);
check(index.ok && (index.headers.get('permissions-policy') ?? '').includes('camera=(self)'), 'Camera allowed (Permissions-Policy)');
const revalidated = async (p) => /no-cache|max-age=0\b/.test((await fetch(`${base}/${p}`, { method: 'HEAD' })).headers.get('cache-control') ?? '');
const shell = ['', 'index.html', 'sw.js', 'main.dart.js'];
check((await Promise.all(shell.map(revalidated))).every(Boolean), 'App shell and service worker revalidated on every load, so updates arrive');

// Every precached file must download, or the service worker never installs
// and the app doesn't work offline.
const sw = await (await fetch(`${base}/sw.js`)).text();
const urls = [...sw.matchAll(/url:"([^"]+)"/g)].map((m) => m[1]);
const bad = [];
for (let i = 0; i < urls.length; i += 6) {
  await Promise.all(urls.slice(i, i + 6).map(async (u) => {
    const r = await fetch(`${base}/${u}`);
    await r.arrayBuffer();
    if (!r.ok) bad.push(`${u} → ${r.status}`);
  }));
}
check(urls.length > 20 && bad.length === 0, `All ${urls.length} offline files download${bad.length ? ` (${bad.join(', ')})` : ''}`);

const wasm = await fetch(`${base}/vendor/barcode-detector/zxing_reader.wasm`, { method: 'HEAD' });
check(wasm.ok && wasm.headers.get('content-type') === 'application/wasm', 'Barcode fallback reader served as WebAssembly');

check((await fetch(`${base}/emulator.html`, { method: 'HEAD' })).status === 404 ||
  !(await (await fetch(`${base}/emulator.html`)).text()).includes('Dock Scanner emulator'), 'Dev emulator not deployed');

if (failures.length) {
  console.error(`\n${failures.length} live check(s) failed.`);
  process.exit(1);
}
