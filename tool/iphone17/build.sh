#!/usr/bin/env bash
# Ejecutar desde la raíz de Attra. No despliega Firebase ni modifica main.dart.
set -euo pipefail
out="${1:-build/iphone17}"
if [[ "${2:-}" != "--copy" ]]; then
  flutter pub get
  flutter build web --release --no-pub --no-web-resources-cdn --base-href /app/ --no-wasm-dry-run --target lib/main_iphone.dart -O2 --dart-define=BROWSER_IMAGE_DECODING_ENABLED=false
fi
mkdir -p "$out/app/assets/local"
cp tool/iphone17/index.html "$out/"
cp -R build/web/. "$out/app/"
# Un directorio reutilizado puede conservar el vídeo de acceso de la 1.0.95.
rm -f -- "$out/app/assets/assets/login/attraloginvideoprueba.mp4"
cp tool/iphone17/local/*.jpg "$out/app/assets/local/"
# La compilación es Dart -> JS con CanvasKit. Conservamos ambos motores
# CanvasKit (estándar y Chromium), descartamos símbolos y motores no usados.
find "$out/app/canvaskit" -type f \( -name '*.symbols' -o -name 'skwasm*' -o -name 'wimp*' \) -delete
chmod -R u+rwX,go+rX "$out"
