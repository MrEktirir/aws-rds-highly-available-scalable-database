# JLIS Baseline Performance Report

Date: 2026-12-29
Region: eu-central-1

## Environment

- PostgreSQL 16.16
- Single-AZ RDS db.t4g.small
- EC2 t4g.small benchmark runner
- Cross-AZ database connectivity
- gp3 storage: 20 GiB
- Dataset: 1,000,000 rows
- Initial database size: 130 MB

## Experiment Results

- Smoke tests: 1
- Baseline experiments: 15
- Failed transactions: 0
- Total baseline runtime: 10m57.178s

## Peak Observed Throughput

| Workload | Concurrency | TPS | P95 (ms) |
|---|---:|---:|---:|
| Read | 10 | 2748.513 | 4.792 |
| Mixed | 10 | 2512.609 | 6.555 |
| Analytical | 50 | 19.231 | 3761.179 |

## Resource Observations

- Maximum observed RDS CPU average: 73.86%
- Maximum runner CPU average: 73.78%
- Minimum observed freeable memory: 814.66 MiB
- Observed swap usage: 0
- Maximum observed write IOPS: 264.87
- Maximum observed disk queue depth: 0.251
- Last observed RDS CPU credit balance: 14.032

## Preliminary Findings

- Read and mixed throughput declined beyond 10 clients.
- Analytical latency increased substantially with concurrency.
- Database CPU is a candidate analytical bottleneck.
- Runner CPU and Python concurrency are candidate OLTP bottlenecks.
- No strong evidence of storage or memory saturation.

## Limitations

- Single run per configuration.
- Short measurement windows of 30 seconds.
- CloudWatch CPU resolution of 60 seconds.
- CPU credit resolution of 300 seconds.
- Incomplete final CloudWatch measurement intervals.
- Cross-AZ network latency.
- Client-side benchmark overhead.
- Root causes require additional controlled experiments.

Status: BASELINE_COMPLETE
