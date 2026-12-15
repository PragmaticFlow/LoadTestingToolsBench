#!/usr/bin/env bash
# Publishes TargetApi (self-contained, linux-x64) and installs it on a droplet as a systemd service.
#
# Usage:
#   ./deploy/deploy.sh <host> [user]
#
# Auth: an SSH key is used if you have one set up. Otherwise set DEPLOY_PASSWORD
# in the environment (do not commit it), or type the password when ssh asks.
#
# The whole deploy uses a single SSH connection: the bundle is streamed over stdin.
set -euo pipefail

HOST="${1:?usage: deploy.sh <host> [user]}"
USER_NAME="${2:-root}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/deploy/out"
BUNDLE="$OUT/bundle"

echo "==> Publishing TargetApi for linux-x64"
rm -rf "$OUT"
mkdir -p "$BUNDLE"
dotnet publish "$ROOT/src/TargetApi/TargetApi.csproj" \
  -c Release -r linux-x64 --self-contained true \
  -p:DebugType=None -p:DebugSymbols=false \
  -o "$BUNDLE/app"

cp "$ROOT/deploy/install.sh" "$ROOT/deploy/targetapi.service" "$BUNDLE/"
# Make sure the scripts have LF line endings even when checked out on Windows
sed -i 's/\r$//' "$BUNDLE/install.sh" "$BUNDLE/targetapi.service"

tar -czf "$OUT/bundle.tar.gz" -C "$BUNDLE" .
echo "==> Bundle: $(du -h "$OUT/bundle.tar.gz" | cut -f1)"

SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o ConnectTimeout=15)

if [ -n "${DEPLOY_PASSWORD:-}" ]; then
  ASKPASS="$(mktemp)"
  trap 'rm -f "$ASKPASS"' EXIT
  printf '#!/bin/sh\nprintf "%%s\\n" "$DEPLOY_PASSWORD"\n' > "$ASKPASS"
  chmod +x "$ASKPASS"
  export DEPLOY_PASSWORD SSH_ASKPASS="$ASKPASS" SSH_ASKPASS_REQUIRE=force DISPLAY="${DISPLAY:-:0}"
  SSH_OPTS+=(-o PreferredAuthentications=password,keyboard-interactive -o PubkeyAuthentication=no)
fi

echo "==> Uploading and installing on $USER_NAME@$HOST"
ssh "${SSH_OPTS[@]}" "$USER_NAME@$HOST" \
  'D=$(mktemp -d) && tar -xzf - -C "$D" && bash "$D/install.sh"' < "$OUT/bundle.tar.gz"

echo "==> Done. TargetApi listens on http://$HOST:5000"
