// Static checks on a release build before it ships (tool/ship.sh, step 3).
// Usage: node tool/qa/check_build.mjs build/web "<build label>"
import { existsSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

const [, , dir = 'build/web', label] = process.argv;
const failures = [];
const check = (ok, what) => {
  console.log(`  ${ok ? '✓' : '✗'} ${what}`);
  if (!ok) failures.push(what);
};
const file = (p) => join(dir, p);

// Files the app needs on a real phone: barcode fallback (iPhone), OCR,
// install and offline.
const required = [
  'index.html', 'manifest.json', 'sw.js', 'flutter_bootstrap.js', 'main.dart.js', 'build.json',
  'canvaskit/canvaskit.js', 'canvaskit/chromium/canvaskit.wasm',
  'vendor/barcode-detector/ponyfill.js', 'vendor/barcode-detector/zxing_reader.wasm',
  'vendor/tesseract/tesseract.min.js', 'vendor/tesseract/worker.min.js',
  'vendor/tesseract/core/tesseract-core-lstm.wasm.js',
  'vendor/tesseract/core/tesseract-core-simd-lstm.wasm.js',
  'vendor/tesseract/core/tesseract-core-relaxedsimd-lstm.wasm.js',
  'vendor/tesseract/lang/eng.traineddata.gz',
  'icons/Icon-192.png', 'icons/Icon-512.png', 'icons/apple-touch-icon.png',
];
const missing = required.filter((p) => !existsSync(file(p)));
check(missing.length === 0, `Required files present${missing.length ? ` (missing: ${missing.join(', ')})` : ''}`);

check(!existsSync(file('emulator.html')), 'Dev-only emulator page left out');

const manifest = JSON.parse(readFileSync(file('manifest.json'), 'utf8'));
const badIcons = (manifest.icons ?? []).filter((i) => !existsSync(file(i.src)));
check(manifest.display === 'standalone' && badIcons.length === 0, 'Manifest installable (standalone, icons exist)');

// Every URL the service worker precaches must exist, or install fails and
// the app doesn't work offline.
const sw = readFileSync(file('sw.js'), 'utf8');
const urls = [...sw.matchAll(/url:"([^"]+)"/g)].map((m) => m[1]);
const absent = urls.filter((u) => !existsSync(file(u)));
check(urls.length > 20 && absent.length === 0,
  `Service worker precaches ${urls.length} files, all present${absent.length ? ` (missing: ${absent.join(', ')})` : ''}`);
check(!urls.includes('emulator.html') && !urls.includes('vercel.json'), 'No dev or host files in the precache');

const budget = 20 * 1024 * 1024;
const bytes = urls.filter((u) => existsSync(file(u))).reduce((n, u) => n + statSync(file(u)).size, 0);
check(bytes <= budget, `Offline download ${(bytes / 1048576).toFixed(1)} MB (budget ${budget / 1048576} MB)`);

if (label) {
  const stamped = JSON.parse(readFileSync(file('build.json'), 'utf8')).build === label;
  const baked = readFileSync(file('main.dart.js'), 'utf8').includes(label);
  check(stamped && baked, `Build stamped "${label}"`);
}

if (failures.length) {
  console.error(`\n${failures.length} build check(s) failed.`);
  process.exit(1);
}
