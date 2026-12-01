# Dock Scanner (prototype)

The CafeOps receiving loop as a Flutter web app you can install as a PWA: **New receiving** → guided **capture** (5 photos per item) → **QR tagging**. Behavior follows `../docs/spec/` (files 00–04).

- Dark mode, Material 3 Expressive (our own tokens in `lib/core/theme/`, shapes from `material_ui`).
- Real camera on a phone: barcode and QR via the browser's `BarcodeDetector` (Chrome on Android), lot and best-by via self-hosted Tesseract.js.
- Desktop browsers, or `?sim=1`, use a simulated camera with the design's sample photos. The flask icon opens Demo controls for edge cases.
- Nothing is sent anywhere. Batches, items, photos and the unfinished item are stored on the device (IndexedDB).

## Commands

```bash
flutter test            # unit + widget flow tests
tool/build_web.sh       # release build + Workbox service worker (offline app shell)
tool/serve.sh           # serve build/web on 127.0.0.1:8080
tool/deploy.sh          # Vercel preview; add --prod for production
```

First load is about 13 MB (CanvasKit, app, fonts) and is cached for offline use. OCR files (about 11 MB) load the first time step 2 runs.
