#!/usr/bin/env bash
# Runs the JMeter HTTP scenario in non-GUI mode and makes the HTML report.
#
# Usage:
#   BASE_URL=http://localhost:5000 VUS=300 DURATION_SEC=180 USER_DATA_SIZE=0 ./run.sh [results dir]
#
# BASE_URL can be a comma-separated list of TargetApi URLs: each VU always uses the same one.
#
# Needs JMeter 5.6.3 on PATH, or JMETER_HOME set, and Java 17 or 21 (JAVA_HOME): on Java 25 the
# Groovy 3 that JMeter 5.6.3 includes fails and JMeter exits at test start. The results dir (default ./results/<UTC timestamp>) gets:
#   results.jtl   every request (CSV)
#   jmeter.log    JMeter's log
#   report/       the HTML report (open report/index.html; percentiles are in report/statistics.json)
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
JMETER="${JMETER_HOME:+$JMETER_HOME/bin/}jmeter"
OUT="${1:-$DIR/results/$(date -u +%Y%m%d-%H%M%S)}"
mkdir -p "$OUT"

# the test plan reads BASE_URL, VUS, DURATION_SEC and USER_DATA_SIZE from the environment
"$JMETER" -n -t "$DIR/users.jmx" -q "$DIR/bench.properties" \
  -l "$OUT/results.jtl" -j "$OUT/jmeter.log"

# the report is made after the test, so it does not use CPU during the test
"$JMETER" -g "$OUT/results.jtl" -q "$DIR/bench.properties" -o "$OUT/report" -j "$OUT/report.log"
echo "report: $OUT/report/index.html"
