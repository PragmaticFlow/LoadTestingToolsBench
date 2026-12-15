#!/usr/bin/env bash
# Runs on the load generator droplet (as root). Installs the load testing tools and
# prepares the tests in /opt/bench/tests. Safe to run again: it updates what is there.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

BENCH=/opt/bench

echo "==> apt packages: JDK 25, Maven, Python venv"
apt-get update -qq
apt-get install -y -qq ca-certificates curl gnupg python3-venv openjdk-25-jdk-headless maven >/dev/null

echo "==> k6"
if ! command -v k6 >/dev/null; then
  gpg --batch --yes --no-default-keyring --keyring /usr/share/keyrings/k6-archive-keyring.gpg \
    --keyserver hkp://keyserver.ubuntu.com:80 --recv-keys C5AD17C747E3415A3642D57D77C6C491D6AC1D69
  echo "deb [signed-by=/usr/share/keyrings/k6-archive-keyring.gpg] https://dl.k6.io/deb stable main" \
    > /etc/apt/sources.list.d/k6.list
  apt-get update -qq
fi
apt-get install -y -qq k6 >/dev/null

echo "==> JMeter (on JDK 21: the Groovy 3 in JMeter 5.6.3 does not run on JDK 25)"
apt-get install -y -qq openjdk-21-jre-headless >/dev/null
JMETER_VERSION="${JMETER_VERSION:-5.6.3}"
if [ "$(cat /opt/jmeter/.version 2>/dev/null)" != "$JMETER_VERSION" ]; then
  TGZ="apache-jmeter-$JMETER_VERSION.tgz"
  for MIRROR in https://dlcdn.apache.org/jmeter/binaries https://archive.apache.org/dist/jmeter/binaries; do
    curl -fsSL -o "/tmp/$TGZ" "$MIRROR/$TGZ" && curl -fsSL -o "/tmp/$TGZ.sha512" "$MIRROR/$TGZ.sha512" && break
  done
  (cd /tmp && echo "$(awk '{print $1}' "$TGZ.sha512")  $TGZ" | sha512sum -c --quiet -)
  rm -rf /opt/jmeter && mkdir -p /opt/jmeter
  tar -xzf "/tmp/$TGZ" -C /opt/jmeter --strip-components=1
  echo "$JMETER_VERSION" > /opt/jmeter/.version
  rm -f "/tmp/$TGZ" "/tmp/$TGZ.sha512"
fi

echo "==> .NET 10 SDK"
if ! /usr/share/dotnet/dotnet --list-sdks 2>/dev/null | grep -q '^10\.'; then
  curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
  bash /tmp/dotnet-install.sh --channel 10.0 --install-dir /usr/share/dotnet >/dev/null
  ln -sf /usr/share/dotnet/dotnet /usr/local/bin/dotnet
fi
cat > /etc/profile.d/dotnet.sh <<'EOF'
export DOTNET_ROOT=/usr/share/dotnet
export DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_NOLOGO=1
EOF
. /etc/profile.d/dotnet.sh

echo "==> Network tuning for load generation"
cat > /etc/sysctl.d/99-bench-loadgen.conf <<'EOF'
net.core.somaxconn = 65535
net.core.netdev_max_backlog = 65535
net.ipv4.ip_local_port_range = 1024 65535
net.ipv4.tcp_tw_reuse = 1
net.ipv4.tcp_fin_timeout = 15
fs.file-max = 2097152
EOF
sysctl --system >/dev/null

echo "==> Locust: venv + requirements"
python3 -m venv "$BENCH/tests/Locust/.venv"
"$BENCH/tests/Locust/.venv/bin/pip" install -q --upgrade pip
"$BENCH/tests/Locust/.venv/bin/pip" install -q -r "$BENCH/tests/Locust/requirements.txt"

echo "==> Gatling: download dependencies and compile the simulation"
(cd "$BENCH/tests/Gatling" && mvn -q -B test-compile)

echo "==> NBomber: build Release"
dotnet build "$BENCH/tests/NBomber/LoadTests.NBomber.csproj" -c Release -v quiet -nologo >/dev/null

echo
echo "==> Installed versions"
echo "k6:      $(k6 version | head -1)"
echo "locust:  $("$BENCH/tests/Locust/.venv/bin/locust" --version 2>&1 | head -1)"
echo "java:    $(java -version 2>&1 | head -1)"
echo "maven:   $(mvn -v 2>/dev/null | head -1)"
echo "jmeter:  $(cat /opt/jmeter/.version) on $(ls -d /usr/lib/jvm/java-21-openjdk-* | head -1)"
echo "dotnet:  $(dotnet --version)"
