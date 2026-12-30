#!/usr/bin/env bash
# Ejecutar en una copia de trabajo. No despliega ni firma binarios.
set -euo pipefail
cd "$(dirname "$0")/.."
for binary in flutter dart npm node python3; do
  command -v "$binary" >/dev/null || { echo "Falta $binary"; exit 1; }
done
flutter pub get
flutter gen-l10n
dart format lib test
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
python3 -B -m unittest discover -s tool -p 'test_*.py'
(
  cd functions
  npm ci
  npm run build
  node --test test/*.test.js
)
if [ -z "${FIRESTORE_EMULATOR_HOST:-}" ]; then
  echo "Reglas pendientes. Repite con emulador Firestore aislado y la base attra-database."
  exit 2
fi
echo "Verifica también Storage, push, compras y medios en el entorno de pruebas."

