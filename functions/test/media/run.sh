#!/usr/bin/env bash
# Ejecutar únicamente con un emulador nuevo, local y efímero.
set -euo pipefail
cd "$(dirname "$0")"
: "${FIRESTORE_JAR:?Ruta al JAR del emulador de Firestore}"
: "${LIVEKIT_BIN:?Ruta al ejecutable livekit-server}"
dir=$(mktemp -d)
trap 'for pid in ${lk:-} ${fs:-};do kill "$pid" 2>/dev/null || true;done; rm -rf "$dir"' EXIT
export FIRESTORE_EMULATOR_HOST=127.0.0.1:18137 GCLOUD_PROJECT=demo-attra
export NO_PROXY=localhost,127.0.0.1 no_proxy=localhost,127.0.0.1
unset GOOGLE_APPLICATION_CREDENTIALS FIREBASE_CONFIG
export NODE_EXTRA_CA_CERTS=$dir/test.pem TEST_KEY_FILE=$dir/test.key
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=localhost' -addext "subjectAltName=IP:127.0.0.1" -keyout "$TEST_KEY_FILE" -out "$NODE_EXTRA_CA_CERTS" 2>/dev/null
export LIVEKIT_API_KEY=local-attra-test LIVEKIT_URL=wss://127.0.0.1:17443
LIVEKIT_API_SECRET=$(openssl rand -hex 32);export LIVEKIT_API_SECRET
java -Xmx512m -jar "$FIRESTORE_JAR" --host 127.0.0.1 --port 18137 --project_id demo-attra >"$dir/firestore.log" 2>&1 &
fs=$!
cat >"$dir/livekit.yaml" <<END
port: 17880
bind_addresses: ["127.0.0.1"]
rtc:
  node_ip: 127.0.0.1
  use_external_ip: false
  enable_loopback_candidate: true
  port_range_start: 17900
  port_range_end: 17950
  tcp_port: 17881
  interfaces:
    includes: ["lo"]
END
LIVEKIT_KEYS="$LIVEKIT_API_KEY: $LIVEKIT_API_SECRET" "$LIVEKIT_BIN" --config "$dir/livekit.yaml" >"$dir/lk.log" 2>&1 &
lk=$!
for i in {1..70}; do
  kill -0 "$fs" || { tail -n 3 "$dir/firestore.log";exit 1; }
  kill -0 "$lk" || { tail -n 4 "$dir/lk.log";exit 1; }
  if grep -q 'API endpoint:' "$dir/firestore.log" && curl -fs http://127.0.0.1:17880/ >/dev/null;then break;fi
  sleep .25
done
node run.cjs

