#!/usr/bin/env bash
# Runs one benchmark on the load generator droplet and keeps its results.
#
# Usage:
#   BASE_URL=http://<target-api-host>:5000 /opt/bench/run.sh <k6|locust|gatling|jmeter|nbomber|nbomber-ws>
#
# Env vars:
#   BASE_URL          required: the TargetApi URL (use the private VPC address of the API droplet).
#                     Several API droplets: a comma-separated list, e.g.
#                     BASE_URL=http://10.0.0.2:5000,http://10.0.0.3:5000
#                     Each virtual user always sends to the same host (VU number modulo the number
#                     of hosts), so the VUs are spread evenly over the hosts.
#   VUS               virtual users, default 300
#   DURATION_SEC      test duration, default 180
#   USER_DATA_SIZE    random bytes per user in the payload, default 0
#   LOCUST_PROCESSES  Locust worker processes (-1 = one per CPU), default: Locust's single process
#
# Results: /opt/bench/results/<tool>-<UTC timestamp>/ (console.log + the tool's own reports)
set -euo pipefail

TOOL="${1:?usage: run.sh <k6|locust|gatling|jmeter|nbomber|nbomber-ws>}"
BENCH=/opt/bench
T="$BENCH/tests"

export BASE_URL="${BASE_URL:?set BASE_URL to the TargetApi URL, e.g. http://<target-api-host>:5000}"
export VUS="${VUS:-300}"
export DURATION_SEC="${DURATION_SEC:-180}"
export USER_DATA_SIZE="${USER_DATA_SIZE:-0}"
[ -f /etc/profile.d/dotnet.sh ] && . /etc/profile.d/dotnet.sh

ulimit -n 1048576

OUT="$BENCH/results/$TOOL-$(date -u +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"
LOG="$OUT/console.log"

echo "tool=$TOOL BASE_URL=$BASE_URL VUS=$VUS DURATION_SEC=$DURATION_SEC USER_DATA_SIZE=$USER_DATA_SIZE" | tee "$LOG"
# every host in BASE_URL (comma-separated)
IFS=',' read -r -a TARGETS <<< "$BASE_URL"
target_stats() {
  local url
  for url in "${TARGETS[@]}"; do
    url="${url// /}"; url="${url%/}"
    if [ -n "$url" ]; then
      echo "target stats $1 ($url): $(curl -fsS -m 5 "$url/api/stats")" | tee -a "$LOG"
    fi
  done
}
target_stats before

# load generator CPU/memory every 5 s: shows if the load generator is the bottleneck
vmstat -n 5 > "$OUT/vmstat.log" &
VMSTAT_PID=$!

# memory of the tool's own processes every 2 s, in MB:
#   PSS = memory used, shared pages split between the processes that share them (sums correctly)
#   RSS = resident memory of each process (counts shared pages once per process)
# Gatling: "gatling" is the JVM that runs the simulation, "maven" is the JVM that starts it.
case "$TOOL" in
  k6)         MEM_PARTS=("k6=^k6 run") ;;
  locust)     MEM_PARTS=("locust=locust -f locustfile.py") ;;
  gatling)    MEM_PARTS=("gatling=io.gatling.app.Gatling" "maven=plexus-classworlds") ;;
  jmeter)     MEM_PARTS=("jmeter=ApacheJMeter.jar") ;;
  nbomber*)   MEM_PARTS=("nbomber=LoadTests.NBomber.dll") ;;
esac
mem_sample() {
  local line="$(date +%s)" tp=0 tr=0 part name pat pss rss procs
  for part in "${MEM_PARTS[@]}"; do
    name="${part%%=*}"; pat="${part#*=}"; pss=0; rss=0; procs=0
    for pid in $(pgrep -f -- "$pat"); do
      [ "$pid" = "$BASHPID" ] && continue
      read -r p r < <(awk '/^Pss:/ {p=$2} /^Rss:/ {r=$2} END {print p+0, r+0}' "/proc/$pid/smaps_rollup" 2>/dev/null) || continue
      pss=$((pss + p)); rss=$((rss + r)); procs=$((procs + 1))
    done
    line="$line $name:pss=$((pss / 1024)),rss=$((rss / 1024)),procs=$procs"
    tp=$((tp + pss)); tr=$((tr + rss))
  done
  echo "$line total:pss=$((tp / 1024)),rss=$((tr / 1024))"
}
( while true; do mem_sample; sleep 2; done ) > "$OUT/mem.log" 2>/dev/null &
MEM_PID=$!
stop_sampling() { kill $VMSTAT_PID $MEM_PID 2>/dev/null || true; }
trap stop_sampling EXIT

mem_summary() {
  # peak and average over the samples where the tool was running
  awk '{ for (i = 2; i <= NF; i++) { split($i, a, ":"); n = a[1]; split(a[2], kv, ",");
           split(kv[1], p, "="); split(kv[2], r, "=");
           if (n == "total" && p[2] == 0) next
           P[n] = p[2]; R[n] = r[2] }
         for (n in P) if (P[n] > 0) { c[n]++; sp[n] += P[n]; if (P[n] > mp[n]) mp[n] = P[n]; if (R[n] > mr[n]) mr[n] = R[n] } }
       END { for (n in c) printf "memory %-8s PSS peak %5d MB, avg %5d MB | RSS peak %5d MB (%d samples)\n", n, mp[n], sp[n] / c[n], mr[n], c[n] }' "$OUT/mem.log" | sort
}

case "$TOOL" in
  k6)
    k6 run --summary-export "$OUT/summary.json" "$T/k6/script.js" 2>&1 | tee -a "$LOG"
    ;;
  locust)
    cd "$T/Locust"
    # --host is required; locustfile.py picks each user's host from BASE_URL
    .venv/bin/locust -f locustfile.py --headless --host "${TARGETS[0]// /}" \
      ${LOCUST_PROCESSES:+--processes "$LOCUST_PROCESSES"} \
      --only-summary --csv "$OUT/locust" --html "$OUT/report.html" 2>&1 | tee -a "$LOG"
    ;;
  gatling)
    cd "$T/Gatling"
    rm -rf target/gatling
    mvn -B -q gatling:test 2>&1 | tee -a "$LOG"
    cp -r target/gatling "$OUT/"
    ;;
  jmeter)
    # JMeter 5.6.3 runs on JDK 21: its Groovy 3 does not run on JDK 25 (the JVM exits at test start)
    export JAVA_HOME="$(ls -d /usr/lib/jvm/java-21-openjdk-* | head -1)"
    JM=(-q "$T/JMeter/bench.properties")
    /opt/jmeter/bin/jmeter -n -t "$T/JMeter/users.jmx" "${JM[@]}" \
      -l "$OUT/results.jtl" -j "$OUT/jmeter.log" 2>&1 | tee -a "$LOG"
    # the HTML report (percentiles: report/statistics.json) is made after the test;
    # stop the CPU/memory sampling first, so that it does not count
    stop_sampling
    echo "making the HTML report..." | tee -a "$LOG"
    /opt/jmeter/bin/jmeter -g "$OUT/results.jtl" "${JM[@]}" -o "$OUT/report" -j "$OUT/report.log" >/dev/null 2>&1
    ;;
  nbomber|nbomber-ws)
    # NBomber writes ./reports relative to the working directory
    cd "$OUT"
    ARGS=(); [ "$TOOL" = nbomber-ws ] && ARGS=(ws)
    dotnet "$T/NBomber/bin/Release/net10.0/LoadTests.NBomber.dll" "${ARGS[@]}" 2>&1 | tee -a "$LOG"
    ;;
  *)
    echo "unknown tool: $TOOL" >&2; exit 2 ;;
esac

target_stats after
mem_summary | tee -a "$LOG"
echo "results: $OUT"
