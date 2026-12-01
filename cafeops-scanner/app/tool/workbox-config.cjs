// Offline app shell for the PWA (Flutter no longer generates a caching
// service worker). Run after `flutter build web`; see tool/build_web.sh.
module.exports = {
  globDirectory: 'build/web/',
  globPatterns: ['**/*.{js,mjs,wasm,json,html,png,jpg,svg,ttf,otf,woff2,css,frag,bin,symbols}'],
  // Precache only what Chrome on Android needs to start offline. Large or
  // rarely used files are cached on first use instead (runtimeCaching):
  // OCR (step 2 only), sample photos (simulated camera), CanvasKit builds
  // for other browsers, and debug symbols.
  globIgnores: [
    'vendor/tesseract/**',
    'assets/assets/sim/**',
    'assets/NOTICES',
    'canvaskit/canvaskit.wasm',
    'canvaskit/skwasm*',
    'canvaskit/wimp*',
    'canvaskit/webparagraph/**',
    '**/*.symbols',
    '**/*.map',
    'flutter_service_worker.js',
    'vercel.json',
    'sw.js',
    'build.json',
    'emulator.html',
  ],
  maximumFileSizeToCacheInBytes: 40 * 1024 * 1024,
  swDest: 'build/web/sw.js',
  navigateFallback: 'index.html',
  skipWaiting: true,
  clientsClaim: true,
  cleanupOutdatedCaches: true,
  runtimeCaching: [
    {
      urlPattern: ({ url }) => url.pathname.includes('/vendor/tesseract/'),
      handler: 'CacheFirst',
      options: { cacheName: 'ocr', expiration: { maxEntries: 20 } },
    },
    {
      urlPattern: ({ url }) =>
        url.pathname.includes('/assets/assets/sim/') || url.pathname.includes('/canvaskit/'),
      handler: 'CacheFirst',
      options: { cacheName: 'on-demand', expiration: { maxEntries: 40 } },
    },
  ],
};
