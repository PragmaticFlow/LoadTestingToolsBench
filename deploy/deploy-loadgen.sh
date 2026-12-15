#!/usr/bin/env bash
# Copies tests/ to a load generator droplet (/opt/bench) and installs
# Gatling (JDK 25 + Maven), JMeter (JDK 21), k6, Locust and NBomber (.NET 10 SDK) there.
# Run it again after you change the tests: it syncs them and rebuilds.
#
# Usage:
#   ./deploy/deploy-loadgen.sh <host> [user]
#
# Auth: an SSH key is used if you have one set up. Otherwise set DEPLOY_PASSWORD
# in the environment (do not commit it), or type the password when ssh asks.
set -euo pipefail

HOST="${1:?usage: deploy-loadgen.sh <host> [user]}"
USER_NAME="${2:-root}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/deploy/out"
mkdir -p "$OUT"

echo "==> Packing tests"
STAGE="$OUT/loadgen"
rm -rf "$STAGE"
mkdir -p "$STAGE"
tar -C "$ROOT" -cf - \
  --exclude='bin' --exclude='obj' --exclude='target' --exclude='.venv' --exclude='__pycache__' \
  --exclude='reports' --exclude='tests/JMeter/results' tests | tar -C "$STAGE" -xf -
cp "$ROOT/deploy/loadgen/install-tools.sh" "$ROOT/deploy/loadgen/run.sh" "$STAGE/"
# LF line endings for everything that runs on Linux
find "$STAGE" -type f \( -name '*.sh' -o -name '*.py' -o -name '*.js' -o -name '*.txt' -o -name '*.properties' \) -exec sed -i 's/\r$//' {} +
tar -czf "$OUT/loadgen.tar.gz" -C "$STAGE" .

SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 -o ServerAliveInterval=30)

if [ -n "${DEPLOY_PASSWORD:-}" ]; then
  ASKPASS="$(mktemp)"
  trap 'rm -f "$ASKPASS"' EXIT
  printf '#!/bin/sh\nprintf "%%s\\n" "$DEPLOY_PASSWORD"\n' > "$ASKPASS"
  chmod +x "$ASKPASS"
  export DEPLOY_PASSWORD SSH_ASKPASS="$ASKPASS" SSH_ASKPASS_REQUIRE=force DISPLAY="${DISPLAY:-:0}"
  SSH_OPTS+=(-o PreferredAuthentications=password,keyboard-interactive -o PubkeyAuthentication=no)
fi

echo "==> Uploading and installing on $USER_NAME@$HOST"
# tests/ is replaced, but build outputs and the Locust venv are kept in place to save time
ssh "${SSH_OPTS[@]}" "$USER_NAME@$HOST" '
  set -e
  D=$(mktemp -d) && tar -xzf - -C "$D"
  mkdir -p /opt/bench/tests /opt/bench/results
  cp -r "$D/tests/." /opt/bench/tests/
  install -m 755 "$D/install-tools.sh" "$D/run.sh" /opt/bench/
  rm -rf "$D"
  bash /opt/bench/install-tools.sh
' < "$OUT/loadgen.tar.gz"

echo "==> Done. Run a benchmark with:  ssh $USER_NAME@$HOST BASE_URL=http://<target-api-host>:5000 /opt/bench/run.sh <k6|locust|gatling|jmeter|nbomber|nbomber-ws>"
