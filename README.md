# LoadTesting Tools Bench

A benchmark of four load testing tools: **NBomber, Gatling, Locust and k6**. Each tool runs the same HTTP
scenario against the same .NET API on the same cloud machines. We measure how many requests per second each
tool can generate, and how much CPU and RAM it needs to do it.

Each tool ran on its own, and we restarted the API before every run. All runs finished with
**0 failed requests**, and every response check passed.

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

- **NBomber had the highest throughput at every response size.** Gatling was close behind: 96%, 99% and 90%
  of NBomber's req/s for the small, medium and large responses. Locust reached 19–41% of NBomber, k6 18–23%.
- **NBomber and Gatling were limited by the API, not by themselves.** The API was at 91–97% CPU in their
  runs. NBomber still had some CPU left on the load generator (it used 90%, 71% and 57%), so it can go higher
  than shown here. To find its real limit, the API needs a bigger machine than the load generator.
- **k6 and Locust were limited by their own CPU.** They maxed out the load generator (99% CPU) while the API
  sat at 45–57%. Their numbers show how much JavaScript (k6) and Python (Locust) work fits on 4 vCPUs.
- **CPU per request:** Gatling is the cheapest for the small response (72 µs vs NBomber's 78 µs). As the
  payload grows, Gatling's cost grows faster: 161 µs vs 124 µs for medium, 398 µs vs 211 µs for large. k6 is
  the most expensive at every size.
- **Latency:** NBomber has the lowest p99 at every size, even though its timer also covers the client's JSON
  work and the others' timers don't. Gatling's median matches NBomber's, but its max latency was
  865–1,503 ms in every run. In a closed model, latency mostly follows throughput and doesn't tell you how
  fast the API is (see [Limitations](#limitations)).
- **Memory:** Locust uses the least (100–127 MB across 5 processes), then NBomber (171–181 MB), k6
  (533–551 MB) and Gatling (588–643 MB, of which ~175 MB is the Maven JVM that launches it).
- **The results are stable.** We ran everything twice, and each tool's throughput changed by 4.5% or less
  between rounds.

## Detailed results

All runs: closed workload model, 500 virtual users, 3 minutes, gzip on, one tool at a time. Latency is what
each tool reports for a single HTTP request.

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

¹ Gatling runs as two JVMs: the one that runs the simulation (423 / 412 / 469 MB) and the Maven JVM that
launches it (172 / 184 / 174 MB). If you start Gatling without Maven, only the first one counts.

**What the columns mean**

- **Req/s**: HTTP requests per second as reported by the tool, POST and GET combined.
- **RAM peak (PSS)**: peak memory of the tool's processes, sampled every 2 s. PSS splits shared memory between
  the processes that share it, so Locust's master and 4 workers aren't counted several times.
- **Load generator CPU**: average CPU of the whole load generator machine during the run.
- **CPU per request**: CPU time the load generator spent per request (average CPU × 4 vCPUs ÷ req/s). This is
  the tool's efficiency, no matter how fast the API is.
- **Target API CPU**: average CPU of the API machine during the run. Above 90%, the API was the bottleneck,
  not the tool.

#### Connections: long-lived HTTP/1.1 keep-alive

Every tool opened **one TCP connection per virtual user and kept it for the whole run**: 500 users,
500 connections. All traffic was **HTTP/1.1**; none of the tools used HTTP/2.

| Tool | New TCP connections to the API (small / medium / large) | Open connections during the run | HTTP version |
|---|---|---|---|
| NBomber | 502 / 502 / 502 | 500 | HTTP/1.1 |
| Gatling | 502 / 502 / 502 | 500 | HTTP/1.1 |
| Locust | 502 / 502 / 502 | 500 | HTTP/1.1 |
| k6 | 504 / 504 / 515 | 500 | HTTP/1.1 |

The two extra connections are the API status checks that `run.sh` makes before and after each run. k6 also
reconnected 2–13 times per run.

How we measured it on the API machine:

- **New connections**: an `iptables` rule counted SYN packets to port 5000.
- **Open connections**: `ss` counted established connections every 5 s.
- **HTTP version**: a 2-second `tcpdump` during each run captured the request lines
  (`POST /api/users HTTP/1.1`).

#### Repeatability

Req/s for each tool in round 1 and round 2:

| Tool | Small: round 1 → round 2 | Medium | Large |
|---|---|---|---|
| NBomber | 46,733 → 45,934 (-1.7%) | 23,555 → 22,908 (-2.7%) | 10,693 → 10,811 (+1.1%) |
| Gatling | 45,688 → 44,182 (-3.3%) | 21,692 → 22,658 (+4.5%) | 9,580 → 9,742 (+1.7%) |
| Locust | 8,363 → 8,529 (+2.0%) | 6,588 → 6,832 (+3.7%) | 4,438 → 4,474 (+0.8%) |
| k6 | 8,090 → 8,078 (-0.2%) | 4,584 → 4,760 (+3.8%) | 2,432 → 2,456 (+1.0%) |

The tables and charts above use round 2, because that's the round where we also measured RAM.

## Test setup

### Infrastructure

| | Load generator | Target API |
|---|---|---|
| Cloud | DigitalOcean, region LON1 | DigitalOcean, region LON1 |
| Size | 4 vCPU, 8 GB RAM | 4 vCPU, 8 GB RAM |
| CPU | Intel Xeon Platinum 8280 (1 thread per core) | Intel Xeon Platinum 8280 (1 thread per core) |
| OS | Ubuntu 24.04.5 LTS, kernel 6.8 | Ubuntu 24.04.5 LTS, kernel 6.8 |
| Network | private VPC between the droplets | private VPC between the droplets |

The network wasn't a bottleneck: the busiest run moved about 160 MB/s (1.3 Gbit/s) each way. Both machines
got the same network tuning (`somaxconn`, `ip_local_port_range`, `tcp_tw_reuse`, file limits). See
[deploy/install.sh](deploy/install.sh) and [deploy/loadgen/install-tools.sh](deploy/loadgen/install-tools.sh).

### Tools and runtimes

| Tool | Version | Runtime | How it ran |
|---|---|---|---|
| **NBomber** | NBomber 6.8.0-beta.6, NBomber.Http 7.1.0-beta.2 | .NET 10 (runtime 10.0.16) | Release build, Server GC with DATAS, one `HttpClient` per virtual user |
| **Gatling** | 3.16.1, gatling-maven-plugin 4.22.4 | OpenJDK 25.0.5, Maven 3.8.7 | `mvn gatling:test` with the plugin's default JVM options (G1 GC, `-Xmx1G`) |
| **Locust** | 2.48.0, `FastHttpUser` | Python 3.12.3 | `--processes -1`: 1 master and 4 workers, one per vCPU |
| **k6** | 2.4.0 | Go-based binary, scripts in JavaScript | `constant-vus` executor |

All versions were the latest available on Maven Central, PyPI, NuGet and GitHub when we ran the tests
(December 2026). NBomber prints a notice at the end of each run: this version is free for personal use only,
and organizations need a license.

### Target API

[src/TargetApi](src/TargetApi) is a minimal ASP.NET Core API on **.NET 10** (runtime 10.0.15, self-contained
linux-x64), running on Kestrel as a systemd service. Gzip response compression is on (`GZIP=true`,
`CompressionLevel.Fastest`).

| Endpoint | What it does |
|---|---|
| `POST /api/users` | Accepts a JSON array of users, keeps the first array it gets in memory and returns `200 OK` with an empty body. |
| `GET /api/users` | Returns the stored array of 20 users as JSON, gzip-compressed if the client sends `Accept-Encoding: gzip`. |
| `GET /api/stats` | Returns the request counter. `run.sh` calls it before and after each run. |

### Scenario

Each virtual user repeats this loop for 3 minutes, on its own keep-alive connection, with no pause between
iterations:

1. **POST `/api/users`** with a JSON array of 20 users. Each user is `{id, name, email, data}`, where `data` is
   a `byte[]` of random bytes generated once at startup. The tool **base64-encodes it into the JSON on every
   request**. Check: status 200.
2. **GET `/api/users`** with `Accept-Encoding: gzip`. The tool **decompresses the body, parses the full JSON
   and base64-decodes every `data` field**. Checks: status 200 and exactly 20 users.

So every tool does real client-side work on each iteration: JSON serialization, base64 encoding, gzip
decompression, JSON parsing and base64 decoding. The test measures the tool's runtime (JavaScript in k6,
Python in Locust, the JVM in Gatling, .NET in NBomber), not just its HTTP client.

| Response size | `data` per user | `byte[]` per response | JSON body | On the wire with gzip |
|---|---|---|---|---|
| Small | 0 B | 0 | 1.3 KB (1,294 B) | 0.3 KB (289 B) |
| Medium | 256 B | 5 KB | 8.2 KB (8,174 B) | 7.2 KB (7,174 B) |
| Large | 1 KB | 20 KB | 28.7 KB (28,654 B) | 27.7 KB (27,673 B) |

The POST body is the same JSON array (not compressed), so requests and responses are about the same size.
Gzip shrinks the small response by 78% because the names and emails repeat a lot. Random bytes hardly
compress, so gzip saves only 12% and 3% on the medium and large responses, but it still costs CPU on both
sides, just as it would with images or other already compressed data.

**Load model: closed, 500 virtual users from the first second** (no warm-up, no ramp-up), for
**180 seconds**. In a closed model the number of users is fixed, and each user sends its next request only
after the previous one completes. So the tool doesn't set the request rate: it's whatever the tool and the
API manage together. A slower response means fewer requests per second, and there are never more than 500
requests in flight.

## Limitations

- **NBomber and Gatling hit the API's limit** (91–97% API CPU), so their req/s shows what the API could
  handle, not the most each tool can generate. To compare these two, CPU per request is the better number.
- **Latency isn't the API's response time.** In a closed model with no pauses, each of the 500 users is
  always either sending a request or preparing the next one, and requests queue up in the API, in the tool,
  or both. The median comes out close to 500 ÷ req/s (NBomber, small: 500 ÷ 45,934 = 10.9 ms vs a p50 of
  10.0 ms), so higher throughput automatically means lower latency. All four tools add some of that wait
  themselves: NBomber used 57–90% of the load generator's CPU, Gatling 79–97%, k6 and Locust 99%.
- **The tools time different things.** NBomber times the whole step, so its latency includes the client's
  JSON and base64 work (serializing before the POST, parsing after the GET). Gatling, k6 and Locust time only
  the HTTP request: they build the body before the timer starts and parse the response after it stops. You
  can see this in Locust's numbers: its small-response p99 (50 ms) is below 500 ÷ req/s (58.6 ms).
- **Locust's percentiles are approximate.** Locust rounds the response times it stores (to 10 ms above
  100 ms).
- **JIT and startup are included.** There's no warm-up, so Gatling's JVM and NBomber's .NET runtime compile
  code during the first seconds of the run. That's a likely cause of Gatling's high max latency, but we
  didn't dig further.
- **Only one machine size.** All results are from 4 vCPU droplets. With more cores, CPU may stop being the
  limit for k6 and Locust, and the ranking can change.

## Repository layout

| Path | What it is |
|---|---|
| [src/TargetApi](src/TargetApi) | The target API |
| [tests/NBomber](tests/NBomber), [tests/Gatling](tests/Gatling), [tests/Locust](tests/Locust), [tests/k6](tests/k6) | The same scenario for each tool |
| [tests/JMeter](tests/JMeter) | The same scenario for Apache JMeter 5.6.3 (not in the results yet) |
| [deploy/deploy.sh](deploy/deploy.sh) | Publishes the API (self-contained linux-x64) and installs it on a droplet as a systemd service |
| [deploy/deploy-loadgen.sh](deploy/deploy-loadgen.sh) | Copies the tests to the load generator and installs JDK 25 + Maven, JDK 21 + JMeter, k6, Python + Locust and the .NET 10 SDK |
| [deploy/loadgen/run.sh](deploy/loadgen/run.sh) | Runs one benchmark and saves its logs, CPU and memory samples |
| [results/charts](results/charts) | The charts in this README, light and dark versions |

## How to reproduce

You need two Ubuntu 24.04 droplets in the same VPC, with root SSH access. Run the deploy scripts from Git
Bash or any Linux/macOS shell; you also need the .NET 10 SDK on your machine.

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

`run.sh` takes `k6`, `locust`, `gatling`, `jmeter` or `nbomber`, plus these environment variables:

| Variable | Meaning | Default |
|---|---|---|
| `BASE_URL` | The target API URL; use the private VPC address. For several API droplets, give a comma-separated list (see below) | required |
| `VUS` | Virtual users | 300 |
| `DURATION_SEC` | Test duration in seconds | 180 |
| `USER_DATA_SIZE` | Random bytes in `data` per user; a response has 20 users | 0 |
| `LOCUST_PROCESSES` | Locust worker processes; `-1` = one per CPU (used in these results) | 1 |

To spread the load over several API droplets, deploy the API to each of them (step 1) and put all their
private addresses in `BASE_URL`, separated by commas:

```bash
BASE_URL=http://10.0.0.2:5000,http://10.0.0.3:5000 VUS=500 /opt/bench/run.sh nbomber
```

Each virtual user picks one host when it starts and sends all its requests to it for the whole run: host
number = VU number modulo the number of hosts. So the VUs are spread evenly over the hosts, and each VU still
keeps one keep-alive connection. All tools do the same (Gatling with its `baseUrls`, which assigns the hosts
round-robin per VU). `run.sh` reads `/api/stats` from every host before and after the run.

Each run saves its results on the load generator in `/opt/bench/results/<tool>-<timestamp>/`: the console
output, the tool's own reports, CPU samples (`vmstat.log`) and memory samples (`mem.log`).

The deploy scripts use your SSH key. If your droplets only accept a password, put it in the
`DEPLOY_PASSWORD` environment variable for the command, and don't commit it.
