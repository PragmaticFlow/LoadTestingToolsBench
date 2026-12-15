#!/usr/bin/env bash
# Runs on the droplet (as root). Called by deploy.sh from the extracted bundle dir.
set -euo pipefail

BUNDLE_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR=/opt/targetapi

echo "==> Installing TargetApi to $APP_DIR"
systemctl stop targetapi 2>/dev/null || true
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR"
cp -r "$BUNDLE_DIR/app/." "$APP_DIR/"
chmod +x "$APP_DIR/TargetApi"

# Optional runtime settings (e.g. GZIP=true). Kept across deploys.
[ -f /etc/default/targetapi ] || echo "GZIP=false" > /etc/default/targetapi

echo "==> Applying network tuning for benchmarking"
cat > /etc/sysctl.d/99-targetapi-bench.conf <<'EOF'
net.core.somaxconn = 65535
net.ipv4.tcp_max_syn_backlog = 65535
net.core.netdev_max_backlog = 65535
net.ipv4.ip_local_port_range = 1024 65535
net.ipv4.tcp_tw_reuse = 1
net.ipv4.tcp_fin_timeout = 15
fs.file-max = 2097152
EOF
sysctl --system >/dev/null

echo "==> Installing systemd service"
cp "$BUNDLE_DIR/targetapi.service" /etc/systemd/system/targetapi.service
systemctl daemon-reload
systemctl enable --now targetapi

if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
  echo "==> ufw is active: allowing port 5000"
  ufw allow 5000/tcp >/dev/null
fi

echo "==> Waiting for health check"
for i in $(seq 1 30); do
  if curl -fsS http://127.0.0.1:5000/api/stats >/dev/null 2>&1; then
    echo "TargetApi is up: $(curl -fsS http://127.0.0.1:5000/api/stats)"
    rm -rf "$BUNDLE_DIR"
    exit 0
  fi
  sleep 1
done

echo "TargetApi did not respond on :5000. Recent logs:" >&2
journalctl -u targetapi -n 50 --no-pager >&2
exit 1
