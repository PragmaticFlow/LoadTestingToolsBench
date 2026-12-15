# LoadTesting Tools Bench

A head-to-head benchmark of four load testing tools, **NBomber, Gatling, Locust and k6**. Each tool runs the
same HTTP scenario against the same .NET API on the same cloud hardware, and we measure how much load each
tool can generate and what that costs in CPU and RAM on the load generator.

All tools are on their latest release (December 2026). Each tool ran alone, with the target API restarted
before every run. Every run finished with **0 failed requests and all response checks passing**.

## Results at a glance

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="results/charts/throughput-dark.svg">
  <img alt="Throughput in requests per second. Small response: NBomber 45,934, Gatling 44,182, Locust 8,529, k6 8,078. Medium: NBomber 22,908, Gatling 22,658, Locust 6,832, k6 4,760. Large: NBomber 10,811, Gatling 9,742, Locust 4,474, k6 2,456." src="results/charts/throughput-light.svg">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="results/charts/latency-p99-dark.svg">
  <img alt="p99 latency in ms. Small: NBomber 26, Gatling 48, Locust 50, k6 138. Medium: NBomber 46, Gatling 62, Locust 65, k6 209. Large: NBomber 86, Gatling 135, Locust 100, k6 374." src="results/charts/latency-p99-light.svg">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="results/charts/memory-dark.svg">
  <img alt="Peak RAM (PSS) of the load testing tool in MB. Small: NBomber 176, Gatling 595, Locust 100, k6 551. Medium: NBomber 171, Gatling 588, Locust 106, k6 533. Large: NBomber 181, Gatling 643, Locust 127, k6 535." src="results/charts/memory-light.svg">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="results/charts/cpu-per-request-dark.svg">
  <img alt="Load generator CPU time per request in microseconds. Small: NBomber 78, Gatling 72, Locust 464, k6 490. Medium: NBomber 124, Gatling 161, Locust 580, k6 832. Large: NBomber 211, Gatling 398, Locust 885, k6 1,612." src="results/charts/cpu-per-request-light.svg">
</picture>

### Key findings

- **NBomber generated the most requests per second at every response size.** Gatling came close: 96%, 99%
  and 90% of NBomber's throughput for the small, medium and large response. Locust reached 19–41% and k6
  18–23%.
- **In the NBomber and Gatling runs, the target API was the limit.** The API ran at 91–97% CPU. NBomber
  still had spare CPU on the load generator (it used 90%, 71% and 57% of it), so its real maximum is higher
  than these numbers show. To measure it, give the target API more CPU than the load generator.
- **k6 and Locust were limited by their own CPU use.** They used 99% of the load generator's CPU while the API
  ran at only 45–57%. Their throughput shows how much JavaScript (k6) and Python (Locust) work fits on
  4 vCPUs.
- **CPU per request:** Gatling uses the least CPU per request for the small response (72 µs, NBomber 78 µs).
  As the payload grows, its cost grows faster than NBomber's: 161 µs against 124 µs for the medium response,
  398 µs against 211 µs for the large one. k6 uses the most CPU per request at every size.
- **Latency:** NBomber has the lowest p99 at every size. Gatling's median is about the same as NBomber's, but
  its maximum is 865–1,503 ms in every run.
- **Memory:** Locust uses the least RAM (100–127 MB for 5 processes), then NBomber (171–181 MB), k6
  (533–551 MB) and Gatling (588–643 MB, including ~175 MB for the Maven JVM that starts it).
- **The results repeat.** We ran the full matrix twice. Each tool's throughput in the second round is within
  ±4.5% of the first round.

## Detailed results

500 virtual users, 3 minutes, gzip on, one tool at a time. Latency is the tool's own measurement of
each HTTP request.

#### Small: ~1.3 KB response (no `byte[]` data)

| Tool | Req/s | vs NBomber | p50 | p95 | p99 | max | RAM peak (PSS) | Load generator CPU | CPU per request | Target API CPU | Requests | Failed |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|
| NBomber | **45,934** | 100% | 10.0 ms | 15.3 ms | 26.0 ms | 223 ms | 176 MB | 90% | 78 µs | 95% | 8,268,130 | 0 |
| Gatling | **44,182** | 96% | 10 ms | 17 ms | 48 ms | 907 ms | 595 MB ¹ | 79% | 72 µs | 91% | 7,952,754 | 0 |
| Locust | **8,529** | 19% | 31 ms | 42 ms | 50 ms | 153 ms | 100 MB | 99% | 464 µs | 45% | 1,538,522 | 0 |
| k6 | **8,078** | 18% | 41.4 ms | 106 ms | 138 ms | 373 ms | 551 MB | 99% | 490 µs | 57% | 1,454,516 | 0 |

#### Medium: ~8 KB response (5 KB of `byte[]` data)

| Tool | Req/s | vs NBomber | p50 | p95 | p99 | max | RAM peak (PSS) | Load generator CPU | CPU per request | Target API CPU | Requests | Failed |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|
| NBomber | **22,908** | 100% | 21.1 ms | 31.2 ms | 45.7 ms | 231 ms | 171 MB | 71% | 124 µs | 97% | 4,123,508 | 0 |
| Gatling | **22,658** | 99% | 20 ms | 39 ms | 62 ms | 865 ms | 588 MB ¹ | 91% | 161 µs | 92% | 4,078,458 | 0 |
| Locust | **6,832** | 30% | 39 ms | 54 ms | 65 ms | 215 ms | 106 MB | 99% | 580 µs | 46% | 1,233,110 | 0 |
| k6 | **4,760** | 21% | 78.0 ms | 159 ms | 209 ms | 470 ms | 533 MB | 99% | 832 µs | 51% | 857,150 | 0 |

#### Large: ~28 KB response (20 KB of `byte[]` data)

| Tool | Req/s | vs NBomber | p50 | p95 | p99 | max | RAM peak (PSS) | Load generator CPU | CPU per request | Target API CPU | Requests | Failed |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|
| NBomber | **10,811** | 100% | 45.9 ms | 63.6 ms | 85.9 ms | 324 ms | 181 MB | 57% | 211 µs | 97% | 1,945,952 | 0 |
| Gatling | **9,742** | 90% | 44 ms | 91 ms | 135 ms | 1,503 ms | 643 MB ¹ | 97% | 398 µs | 91% | 1,753,558 | 0 |
| Locust | **4,474** | 41% | 63 ms | 88 ms | 100 ms | 311 ms | 127 MB | 99% | 885 µs | 49% | 807,119 | 0 |
| k6 | **2,456** | 23% | 155 ms | 279 ms | 374 ms | 840 ms | 535 MB | 99% | 1,612 µs | 50% | 442,442 | 0 |

¹ Gatling runs in two JVMs: the JVM that runs the simulation (423 / 412 / 469 MB) and the Maven JVM that
starts it (172 / 184 / 174 MB). If you start Gatling without Maven, only the first one counts.

**What the columns mean**

- **Req/s**: HTTP requests per second, POST and GET together, as reported by the tool.
- **RAM peak (PSS)**: the highest memory use of the tool's own processes, sampled every 2 s. PSS divides
  memory that processes share between them, so the Locust master and its 4 workers are not counted
  several times.
- **Load generator CPU**: average CPU use of the whole load generator droplet during the run.
- **CPU per request**: load generator CPU time for each request: average CPU use × 4 vCPUs ÷ req/s. This shows
  how efficient a tool is, whatever the API's speed.
- **Target API CPU**: average CPU use of the API droplet during the run. When it is above 90%, the API limits
  the result, not the tool.

#### Connections: long-lived HTTP/1.1 keep-alive

Every tool opened **one TCP connection per virtual user and reused it for the whole run**: 500 virtual users,
500 connections, open from start to end. All requests used **HTTP/1.1**; no tool used HTTP/2.

| Tool | New TCP connections to the API (small / medium / large) | Open connections during the run | HTTP version |
|---|---|---|---|
| NBomber | 502 / 502 / 502 | 500 | HTTP/1.1 |
| Gatling | 502 / 502 / 502 | 500 | HTTP/1.1 |
| Locust | 502 / 502 / 502 | 500 | HTTP/1.1 |
| k6 | 504 / 504 / 515 | 500 | HTTP/1.1 |

The two connections above 500 are the API status checks that `run.sh` sends before and after each run.
k6 reopened 2–13 connections per run.

How we measured on the API droplet:

- **New connections**: an `iptables` rule counted the SYN packets to port 5000.
- **Open connections**: `ss` counted the established connections every 5 s.
- **HTTP version**: a 2-second `tcpdump` in each run captured the request lines (`POST /api/users HTTP/1.1`).

#### Repeatability

Each tool's req/s in the first and second round of the full matrix:

| Tool | Small: round 1 → round 2 | Medium | Large |
|---|---|---|---|
| NBomber | 46,733 → 45,934 (-1.7%) | 23,555 → 22,908 (-2.7%) | 10,693 → 10,811 (+1.1%) |
| Gatling | 45,688 → 44,182 (-3.3%) | 21,692 → 22,658 (+4.5%) | 9,580 → 9,742 (+1.7%) |
| Locust | 8,363 → 8,529 (+2.0%) | 6,588 → 6,832 (+3.7%) | 4,438 → 4,474 (+0.8%) |
| k6 | 8,090 → 8,078 (-0.2%) | 4,584 → 4,760 (+3.8%) | 2,432 → 2,456 (+1.0%) |

The tables and charts use round 2, which also measured RAM.

## Test setup

### Infrastructure

| | Load generator | Target API |
|---|---|---|
| Cloud | DigitalOcean, region LON1 | DigitalOcean, region LON1 |
| Size | 4 vCPU, 8 GB RAM | 4 vCPU, 8 GB RAM |
| CPU | Intel Xeon Platinum 8280 (1 thread per core) | Intel Xeon Platinum 8280 (1 thread per core) |
| OS | Ubuntu 24.04.5 LTS, kernel 6.8 | Ubuntu 24.04.5 LTS, kernel 6.8 |
| Network | private VPC between the droplets | private VPC between the droplets |

The network was not a limit: the busiest run moved ~160 MB/s (~1.3 Gbit/s) in each direction. Both droplets
have the same network tuning (`somaxconn`, `ip_local_port_range`, `tcp_tw_reuse`, file limits).
See [deploy/install.sh](deploy/install.sh) and [deploy/loadgen/install-tools.sh](deploy/loadgen/install-tools.sh).

### Tools and runtimes

| Tool | Version | Runtime | How it ran |
|---|---|---|---|
| **NBomber** | NBomber 6.8.0-beta.6, NBomber.Http 7.1.0-beta.2 | .NET 10 (runtime 10.0.16) | Release build, Server GC with DATAS, one `HttpClient` per virtual user |
| **Gatling** | 3.16.1, gatling-maven-plugin 4.22.4 | OpenJDK 25.0.5, Maven 3.8.7 | `mvn gatling:test` with the plugin's default JVM options (G1 GC, `-Xmx1G`) |
| **Locust** | 2.48.0, `FastHttpUser` | Python 3.12.3 | `--processes -1`: 1 master and 4 workers, one per vCPU |
| **k6** | 2.4.0 | Go-based binary, scripts in JavaScript | `constant-vus` executor |

All versions were the latest releases on Maven Central, PyPI, NuGet and GitHub when we ran the tests.
NBomber prints at the end of each run that this version is free only for personal use; use in an organization
needs a license.

### Target API

[src/TargetApi](src/TargetApi) is a minimal ASP.NET Core API on **.NET 10** (runtime 10.0.15, self-contained
linux-x64), Kestrel, running as a systemd service. Gzip response compression is on (`GZIP=true`,
`CompressionLevel.Fastest`).

| Endpoint | What it does |
|---|---|
| `POST /api/users` | Takes a JSON array of users. Keeps the first array it gets in memory and returns `200 OK` with an empty body. |
| `GET /api/users` | Returns the stored array of 20 users as JSON, gzip-compressed if the client sends `Accept-Encoding: gzip`. |
| `GET /api/stats` | Returns the request counter, used before and after each run. |

### Scenario

Each virtual user runs this loop for 3 minutes on its own keep-alive connection, with no pause between
iterations:

1. **POST `/api/users`** with a JSON array of 20 users. Each user is `{id, name, email, data}`; `data` is a
   `byte[]` of random bytes, created once at startup, and the tool **base64-encodes it into the JSON on every
   request**. Check: status 200.
2. **GET `/api/users`**, sent with `Accept-Encoding: gzip`. The tool **decompresses the gzip body, parses the
   whole JSON and base64-decodes every `data` field back to bytes**. Check: status 200 and exactly 20 users.

So every tool does the same real client work on every iteration: serialize JSON, base64-encode, decompress
gzip, parse JSON and base64-decode. The test measures the tools' runtimes (JavaScript in k6, Python in
Locust, the JVM in Gatling, .NET in NBomber), not only their HTTP clients.

| Response size | `data` per user | `byte[]` per response | JSON body | On the wire with gzip |
|---|---|---|---|---|
| Small | 0 B | 0 | 1.3 KB (1,294 B) | 0.3 KB (289 B) |
| Medium | 256 B | 5 KB | 8.2 KB (8,174 B) | 7.2 KB (7,174 B) |
| Large | 1 KB | 20 KB | 28.7 KB (28,654 B) | 27.7 KB (27,673 B) |

The POST body is the same JSON array, so requests and responses are about the same size (the POST body is
not compressed). Gzip shrinks the small response by 78%, because the names and e-mail addresses repeat. The
random bytes barely compress, so gzip saves only 12% and 3% on the medium and large responses, but it still
costs CPU on both sides, as it would for already compressed data such as images.

Load model: **500 virtual users from the first second** (no warm-up, no ramp-up), for **180 seconds**.

## Limitations

- **The target API was the limit in the NBomber and Gatling runs** (91–97% API CPU). The difference between
  these two tools is probably larger than the numbers show.
- **The latency of k6 and Locust includes waiting on the client.** With the load generator at 99% CPU, part of
  each response time is the request waiting inside the tool, not time on the API.
- **Locust's percentiles are approximate.** Locust stores response times rounded (to 10 ms above 100 ms).
- **JIT and startup are part of the result.** There is no warm-up, so Gatling's JVM and NBomber's .NET runtime
  compile code during the first seconds of the run. This is a likely cause of Gatling's high max latency; we did
  not investigate it further.
- **One machine size.** All results are for 4 vCPU droplets. On a machine with many more cores, such as a
  developer laptop, the load generator's CPU is not the limit, and the ranking can change.
- **Each configuration ran twice** (see *Repeatability*). The results match within ±4.5%.

## Repository layout

| Path | What it is |
|---|---|
| [src/TargetApi](src/TargetApi) | The target API |
| [tests/NBomber](tests/NBomber), [tests/Gatling](tests/Gatling), [tests/Locust](tests/Locust), [tests/k6](tests/k6) | The same scenario for each tool |
| [deploy/deploy.sh](deploy/deploy.sh) | Publishes the API (self-contained linux-x64) and installs it on a droplet as a systemd service |
| [deploy/deploy-loadgen.sh](deploy/deploy-loadgen.sh) | Copies the tests to the load generator and installs JDK 25 + Maven, k6, Python + Locust and the .NET 10 SDK |
| [deploy/loadgen/run.sh](deploy/loadgen/run.sh) | Runs one benchmark and saves its logs, CPU and memory samples |
| [results/charts](results/charts) | The charts in this README, light and dark versions |

## How to reproduce

You need two Ubuntu 24.04 droplets in the same VPC and SSH access as root. Run the deploy scripts from Git
Bash or any Linux/macOS shell, with the .NET 10 SDK installed locally.

```bash
# 1. Target API: build, copy and start as a systemd service on port 5000
./deploy/deploy.sh <api-droplet-public-ip>

# 2. Turn on gzip on the API droplet
ssh root@<api-droplet-public-ip> 'sed -i "s/^GZIP=.*/GZIP=true/" /etc/default/targetapi && systemctl restart targetapi'

# 3. Load generator: copy the tests, install the tools and build
./deploy/deploy-loadgen.sh <loadgen-droplet-public-ip>

# 4. Run one tool. Restart the API before each run so every run starts from the same state
ssh root@<api-droplet-public-ip> 'systemctl restart targetapi'
ssh root@<loadgen-droplet-public-ip> \
  'BASE_URL=http://<api-droplet-private-ip>:5000 VUS=500 USER_DATA_SIZE=256 /opt/bench/run.sh nbomber'
```

`run.sh` takes `k6`, `locust`, `gatling` or `nbomber`, and these environment variables:

| Variable | Meaning | Default |
|---|---|---|
| `BASE_URL` | The target API URL; use the private VPC address | required |
| `VUS` | Virtual users | 300 |
| `DURATION_SEC` | Test duration in seconds | 180 |
| `USER_DATA_SIZE` | Random bytes in `data` per user; a response has 20 users | 0 |
| `LOCUST_PROCESSES` | Locust worker processes; `-1` = one per CPU (used in these results) | 1 |

Each run writes its results to `/opt/bench/results/<tool>-<timestamp>/` on the load generator: the tool's
console output and reports, CPU samples (`vmstat.log`) and the tool's memory samples (`mem.log`).

The deploy scripts use your SSH key. If the droplets only accept a password, set it in the `DEPLOY_PASSWORD`
environment variable for the command; do not commit it.
