# JLIS performance findings

## Vertical scaling

Fifty persistent clients joined maintenance records, assets, units and categories to aggregate costs and durations for a randomly selected branch. Each run had a 30-second request window. End-to-end transaction latency includes first connection setup.

| Multi-AZ primary | TPS | p95 (ms) | Failures |
|---|---:|---:|---:|
| db.t4g.small | 19.499 | 3677.408 | 0 |
| db.t4g.medium | 19.145 | 3591.788 | 0 |

Throughput fell 1.8% and p95 fell 2.3%. Keep small for this workload on the available evidence. Each size has one recorded observation. The small run followed a read warm-up. Medium had no scheduled warm-up. Initial medium invocations under the SSM account could not save reports and may have warmed caches. Only the successful captures are analyzed. Cache state, burst credits and background activity were uncontrolled.

## Storage and bottlenecks

Existing CloudWatch samples cover the small instance across multiple workloads. Values are peaks of interval averages except where marked. Missing final intervals limit attribution to specific queries.

| Metric | Single-AZ baseline | Multi-AZ |
|---|---:|---:|
| CPU (%) | 73.86 | 55.48 |
| Minimum freeable memory (MiB) | 814.66 | 868.48 |
| Swap (MiB) | 0 | 0 |
| Read IOPS | 0.20 | 0.22 |
| Write IOPS | 264.87 | 175.17 |
| Disk queue depth | 0.251 | 0.158 |
| Write latency (ms) | 3.35 | 29.02 |

Low queue depth and sparse physical reads give little evidence of sustained gp3 saturation. Multi-AZ write latency deserves attention, but these windows cannot isolate replication overhead. Keep 20 GiB gp3. No io2 trial was performed.

The baseline CPU credit balance declined from 17.23 to 14.03 across two samples. Database CPU and aggregation cost are plausible analytical constraints. Runner CPU averaged up to 73.78% in baseline runs, so Python concurrency may also limit short transactions. Neither cause is established. No medium CloudWatch window was collected. The monitoring configuration covers CPU, freeable memory, free storage and read latency.

## Connection management

Ten clients issued reads for ten seconds per mode on the medium Multi-AZ primary. Transaction latency includes connection acquisition and SQL execution. Direct and proxy modes establish a new TLS client connection per transaction. The local pool opens before timing and grows from one to ten connections. Its acquisition metric measures checkout.

| Mode | TPS | Transaction p95 (ms) | Acquisition p95 (ms) | Failures |
|---|---:|---:|---:|---:|
| Direct | 45.074 | 372.549 | 345.003 | 0 |
| Local pool | 2310.674 | 6.096 | 0.040 | 0 |
| RDS Proxy, available | 84.700 | 197.531 | 117.040 | 0 |

For this long-lived client, reuse connections locally. The pool delivered roughly 51 times direct throughput. The proxy delivered 1.88 times direct throughput while still paying for client connection setup. The test did not measure backend connection counts, failover behavior through the proxy, or combined pooling and proxy use.

An earlier proxy attempt started while AWS reported PENDING_PROXY_CAPACITY because the readiness check matched UNAVAILABLE. All ten connections timed out. The summary retains that attempt as medium-read-proxy. Only medium-read-proxy-ready, gated on exact AVAILABLE status, appears in the comparison.

## Focused reproduction

Use the medium Multi-AZ primary for both steps. Enable the Terraform proxy flag and wait for an available target before the proxy run. Run from /opt/jlis with write access to reports/raw.

```bash
.venv/bin/python scripts/benchmark.py --workload analytical --mode persistent \
  --concurrency 50 --duration 30 --label medium-analytical-c50

for mode in direct pool proxy; do
  .venv/bin/python scripts/benchmark.py --workload read --mode "$mode" \
    --pool-size 10 --concurrency 10 --duration 10 --label "medium-read-$mode"
done
```

See the [original baseline report](../reports/evidence/01_baseline_performance.md), [combined results](../reports/summary.csv) and [timestamped evidence](../reports/evidence/raw/). The archived runner summary predates the medium measurements. The combined summary omits warm-ups.
