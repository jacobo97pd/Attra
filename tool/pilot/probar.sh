#!/bin/sh
set -eu
cd "$(dirname "$0")"
node -e "let [a,b]=process.versions.node.split('.').map(Number);process.exit((a===24 && b>=15)||a>=26?0:1)" || {
  echo "Instala Node.js 24 LTS desde la versión 24.15 en https://nodejs.org/"
  exit 1
}
npm ci --no-fund --no-audit --ignore-scripts
npm --prefix server ci --no-fund --no-audit --ignore-scripts --omit=dev
node run.mjs --check
if [ "${1:-}" != "--check" ]; then node run.mjs; fi
