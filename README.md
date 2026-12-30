# JLIS — Highly Available & Scalable PostgreSQL on Amazon RDS

**An infrastructure-as-code and database performance engineering lab on AWS.** This project builds a fictional Joint Logistics Information System (JLIS), loads one million synthetic PostgreSQL records, measures the impact of Multi-AZ and vertical scaling, and compares direct database connections, client-side pooling, and Amazon RDS Proxy.

> **Main finding:** Increasing the Multi-AZ RDS instance from **db.t4g.small (2 GiB RAM)** to **db.t4g.medium (4 GiB RAM)** did not improve throughput for the measured 50-client analytical workload. In a separate short-read experiment, reusing connections in a local pool was considerably faster than establishing a fresh TLS connection for every transaction. These are workload-specific observations, not general AWS product rankings.

[Performance findings](docs/findings.md) · [Recorded benchmark results](reports/summary.csv) · [Baseline evidence](reports/evidence/01_baseline_performance.md) · [Terraform infrastructure](infrastructure/)

## 1. The problem

A growing logistics information system needs to serve several different database access patterns:

- **Transactional reads:** find an asset and its current administrative status.
- **Mixed transactional traffic:** read assets while updating inventory and recording movements.
- **Reporting:** aggregate maintenance cost and duration across organizational units and categories.
- **Operational continuity:** tolerate an infrastructure failure without relying on a publicly exposed database.
- **Connection management:** serve concurrent clients without excessive connection establishment overhead.

More memory, synchronous standby replication, and managed connection proxies can all help in the right circumstances—but each introduces cost, trade-offs, or configuration complexity. This lab tests specific hypotheses instead of assuming a larger or more complex deployment is automatically faster.

All names, organizations, assets, and transactions are synthetic. JLIS is a demonstration scenario, not an actual military system or production application.

## 2. Objectives and experiment scope

| Question | Approach | Outcome |
|---|---|---|
| How does concurrency affect throughput and p95 latency? | Single-AZ baseline across read, mixed, and analytical workloads | Recorded 15 baseline configurations |
| What changes when synchronous Multi-AZ standby is enabled? | Repeat a smaller subset at 1, 10, and 50 clients | Measured results; no isolated causal estimate of replication overhead |
| Can the database recover after an initiated failover? | Initiate Multi-AZ failover and reconnect | Fresh client connection worked afterward; downtime not measured |
| Does more instance memory improve the reporting query? | Compare Multi-AZ db.t4g.small and db.t4g.medium at 50 clients | Similar throughput in the recorded short runs |
| How expensive is a new database connection per read? | Compare fresh direct TLS, local psycopg pool, and an available RDS Proxy | Local pool fastest in this particular benchmark |
| Can a separate read replica be used? | Attempt replica creation with existing master-password management | AWS rejected the request; experiment deliberately skipped |
| Is more expensive storage justified? | Inspect existing CPU, memory, I/O, and disk queue samples | No compelling evidence of sustained gp3 saturation; no io2 trial |

## 3. Architecture

The experiment runner and database infrastructure were deployed in **AWS eu-central-1 (Frankfurt)**, with PostgreSQL **16.16** and Terraform.

```mermaid
flowchart TB
    Operator["GitHub Codespaces / Operator"]
    subgraph AWS["AWS Cloud - eu-central-1"]
        subgraph VPC["VPC - 10.0.0.0/16"]
            direction TB
            IGW["Internet Gateway"]
            subgraph Public["Public Subnet - AZ A - 10.0.1.0/24"]
                EC2["EC2 t4g.small<br/>Python / psycopg / SSM Agent"]
                Pool["Local psycopg connection pool"]
            end
            subgraph DB["Private DB Subnet Group - Two AZs"]
                direction TB
                Proxy["Temporary RDS Proxy<br/>Private endpoint / TLS"]
                subgraph B["Private Subnet B - 10.0.3.0/24"]
                    Primary["RDS PostgreSQL 16.16<br/>Primary - Read / Write<br/>db.t4g.small to db.t4g.medium"]
                end
                subgraph A["Private Subnet A - 10.0.2.0/24"]
                    Standby["Multi-AZ Standby<br/>Failover only - No client reads"]
                end
            end
            EC2 -->|"Direct TLS TCP 5432"| Primary
            EC2 -->|"TLS TCP 5432"| Proxy
            EC2 --- Pool
            Pool -->|"Reused TLS connections"| Primary
            Proxy -->|"TLS TCP 5432"| Primary
            Primary -->|"Synchronous replication"| Standby
            EC2 -->|"Outbound HTTPS"| IGW
        end
        SSM["AWS Systems Manager"]
        Secrets["AWS Secrets Manager"]
        KMS["AWS KMS"]
        CW["Amazon CloudWatch<br/>Metrics / Logs / Alarms"]
        DI["Database Insights Standard"]
        IGW -->|"HTTPS 443"| SSM
        EC2 -.->|"Retrieve credentials"| Secrets
        Proxy -.->|"Application secret"| Secrets
        Primary -.->|"Managed master secret"| Secrets
        Primary -.->|"Encryption at rest"| KMS
        Primary -->|"Metrics and logs"| CW
        Primary -->|"Performance telemetry"| DI
    end
    Operator -->|"Session Manager - No inbound SSH"| SSM
```

*Illustrative Multi-AZ topology: primary and standby roles can switch between Availability Zones. The proxy spans both private subnets; it is shown as a shared endpoint rather than a separate database instance.*

**Important distinctions:**

- The **Multi-AZ standby** supports availability, not read scaling. Client queries were sent to the primary.
- The **RDS Proxy** is a temporary managed connection endpoint; the **psycopg pool** is local to the benchmark process. They are not interchangeable and were not tested under identical connection lifecycles.
- EC2 was a **single experiment runner**, not a highly available application tier.
- The runner was placed in a public subnet for outbound connectivity but its security group had **no inbound rules**. RDS and Proxy were private.
- The experiment initially used a **Single-AZ primary** and subsequently enabled Multi-AZ; it later changed instance class and temporarily enabled Proxy. The diagram depicts components used across phases, not a permanent concurrently active deployment.

### AWS building blocks

| Component | Configuration in the lab |
|---|---|
| Database | Amazon RDS for PostgreSQL 16.16 |
| Primary instance | db.t4g.small, then db.t4g.medium |
| Availability | Single-AZ baseline, then Multi-AZ DB instance with standby |
| Storage | Encrypted 20 GiB gp3; autoscaling disabled |
| Compute | Amazon EC2 t4g.small, Amazon Linux 2023 (ARM64) |
| Networking | Dedicated VPC, one runner subnet, two private DB subnets, security-group-restricted PostgreSQL access |
| Administration | AWS Systems Manager Session Manager; no SSH ingress |
| Credentials | RDS-managed master secret; separately provisioned application and read-only roles in Secrets Manager |
| Client | Python, psycopg 3, psycopg_pool, PostgreSQL client tools |
| Observability | CloudWatch metrics and alarms, PostgreSQL logs, Database Insights Standard |
| Infrastructure | Terraform with staged feature flags for Multi-AZ, read replica, and RDS Proxy |

## 4. Synthetic database and data model

The database uses eight related tables under the `jlis` schema. Seed data is generated on the database with SQL `generate_series`, avoiding the transfer of a large dataset from the development environment.

| Table | Records | Purpose |
|---|---:|---|
| `service_branches` | 3 | Fictional land, air, and naval branches |
| `organizational_units` | 300 | Administrative organizations |
| `asset_categories` | 30 | Equipment and supply categories |
| `assets` | 49,667 | Asset identity, status, cost, and ownership |
| `inventory` | 100,000 | Inventory quantities and reorder thresholds |
| `maintenance_records` | 200,000 | Maintenance history, cost, and duration |
| `asset_status_history` | 250,000 | Asset lifecycle changes |
| `logistics_transactions` | 400,000 | Receipts, issues, and adjustments |
| **Total** | **1,000,000** | **Synthetic rows** |

The design includes primary keys, foreign keys, checks, and distinct database roles. Data validation checked row totals and domain invariants before the experiments. The initial database size was approximately **130 MB**; this is a million-row relational test dataset, **not** a terabyte-scale storage benchmark.

Relevant source files: [schema](sql/01_schema.sql), [seed generator](sql/02_seed_data.sql), [integrity checks](sql/03_validate_data.sql), [permissions](sql/04_permissions.sql), and [permission validation](sql/05_validate_permissions.sql).

### Workload definitions

| Workload | Operation | What it tests |
|---|---|---|
| **Read** | Primary-key lookup of a random asset | Short OLTP-style read latency |
| **Write** | Increment inventory quantity and insert a corresponding logistics transaction | Transactional update + insert |
| **Mixed** | Approximately 80% reads / 20% writes | Combined transactional traffic |
| **Analytical** | Join maintenance, assets, units, and categories; group cost and duration by category for one branch | Aggregation and join pressure |

The analytical workload was **not** tuned with new secondary indexes as part of the measured vertical scaling comparison. The experiment therefore tests the given schema and query plan—not the best possible PostgreSQL reporting implementation.

Source: [workload SQL implemented in Python](scripts/workloads.py).

## 5. Experimental method

Benchmarks ran from the EC2 runner against a private RDS endpoint. The Python harness used concurrent workers, recorded successful and failed transactions, and saved latency observations. The primary reported measures are:

- **TPS:** successful completed transactions divided by observed elapsed time.
- **p95 latency:** the measured 95th percentile of successful end-to-end transaction durations.
- **Connection acquisition:** time to obtain a connection; for direct and proxy modes this includes establishing a new connection.
- **Runner utilization:** sampled EC2 CPU and memory; database-side metrics came from CloudWatch.

The baseline used **30-second** measured windows and client concurrency of **1, 5, 10, 25, and 50**, for each of three workloads. Multi-AZ repeated a narrower set at **1, 10, and 50** clients. The focused connection comparison used **10 clients** over approximately **10 seconds** per successful mode.

The experiments were intentionally short to limit running cost. These figures represent **single observations** per configuration, not statistically replicated benchmarks. Cache warming, CPU credits, background activity, cross-AZ connectivity, and client-side overhead were not fully controlled.

Raw data and reproducibility references: [CSV summary](reports/summary.csv), [saved evidence](reports/evidence/), [benchmark harness](scripts/benchmark.py), [baseline automation](experiments/01_baseline.sh), and [detailed limitations](docs/findings.md).

## 6. Performance results

### 6.1 Baseline: where throughput begins to plateau

Single-AZ db.t4g.small, 30-second runs, persistent connections:

| Workload | Clients | TPS | p95 latency (ms) |
|---|---:|---:|---:|
| Read | 1 | 386.076 | 2.928 |
| Read | 10 | **2748.513** | 4.792 |
| Read | 50 | 2040.106 | 37.687 |
| Mixed | 1 | 337.328 | 4.553 |
| Mixed | 10 | **2512.609** | 6.555 |
| Mixed | 50 | 1972.023 | 40.240 |
| Analytical | 1 | 10.823 | 114.825 |
| Analytical | 10 | 14.460 | 994.747 |
| Analytical | 50 | 19.231 | 3761.179 |

The highest observed throughput for the read and mixed workloads occurred at **10 clients** among the tested concurrency levels. Raising concurrency to 50 did not raise throughput; p95 latency increased considerably.

Analytical throughput rose only modestly with concurrency while p95 latency grew into seconds. These patterns motivate examining query execution cost and system limits rather than simply adding clients.

### 6.2 Multi-AZ: availability is not a throughput shortcut

Measured on the **Multi-AZ db.t4g.small primary**, still using persistent connections:

| Workload | Clients | TPS | p95 latency (ms) |
|---|---:|---:|---:|
| Read | 10 | 2578.341 | 5.282 |
| Mixed | 10 | 2403.920 | 8.584 |
| Analytical | 50 | 19.499 | 3677.408 |

For example, mixed traffic at 10 clients changed from **2512.609 TPS / 6.555 ms p95** in the Single-AZ baseline to **2403.920 TPS / 8.584 ms p95** with Multi-AZ. These observations are compatible with additional synchronous replication overhead but **do not isolate its cause**; there were no repeated controlled trials.

### 6.3 Vertical scaling: doubling memory did not improve this report

The same 50-client analytical query was measured against the Multi-AZ primary before and after resizing:

| Primary instance | Memory | TPS | p95 latency (ms) | Failed |
|---|---:|---:|---:|---:|
| db.t4g.small | 2 GiB | **19.499** | 3677.408 | 0 |
| db.t4g.medium | 4 GiB | **19.145** | 3591.788 | 0 |

Measured throughput changed by approximately **−1.8%** and p95 latency by **−2.3%**. This does **not** demonstrate that extra memory is useless; it shows no meaningful throughput gain for this query in these two short runs.

The classes differ in characteristics beyond memory, and the runs had different warm-up conditions. No medium-instance CloudWatch window was captured. A controlled experiment with more repetitions, `EXPLAIN (ANALYZE, BUFFERS)`, and query/index optimization would be needed for a stronger causal conclusion.

### 6.4 Connections: local reuse mattered most for short reads

Multi-AZ db.t4g.medium, 10 clients issuing short reads:

| Mode | TPS | Transaction p95 (ms) | Acquisition p95 (ms) | Failures |
|---|---:|---:|---:|---:|
| Fresh direct TLS connection / transaction | 45.074 | 372.549 | 345.003 | 0 |
| **Local psycopg connection pool** | **2310.674** | **6.096** | **0.040** | 0 |
| Fresh RDS Proxy client connection / transaction, proxy available | 84.700 | 197.531 | 117.040 | 0 |

The local pool achieved approximately **51×** the throughput of fresh direct connections in this workload. But that contrast is primarily **connection reuse versus repeated setup**, not an apples-to-apples comparison of pooled database backends. The Proxy mode also established a new client connection per transaction.

An earlier proxy attempt happened before the endpoint was ready and recorded **10 connection timeouts, zero successful transactions**. The later Proxy measurement was taken after the target became available. The failed attempt remains in [the results](reports/summary.csv) for transparency.

**Practical takeaway:** consider client-side connection reuse before concluding that the database instance itself needs more resources. A rigorous Proxy assessment would also measure persistent clients, backend connection counts, session pinning, and failover behavior.

## 7. Availability and failure testing

A Multi-AZ **DB instance** maintains a synchronous standby in another Availability Zone. This standby is not available as a separate read-only reporting endpoint.

During the lab, a failover was requested and AWS event information indicated completion. A fresh PostgreSQL client connection later returned successfully.

**What was verified:** the client could reconnect to the database after the event, and subsequent data validation passed.

**What was not established:** precise interruption duration, end-to-end automatic client recovery, an independently verified AZ change, or a measured zero-data-loss guarantee. One benchmark session was interrupted while the failover sequence was under investigation, so the project does not claim a successful continuous-availability benchmark.

### Read Replica: intentionally not completed

The proposed asynchronous read replica was not deployed. AWS rejected the `CreateDBInstanceReadReplica` request with this configuration because the PostgreSQL source had **RDS-managed master password management** enabled:

```text
Creating read replicas for source instance with engine postgres
where ManageMasterUserPassword is enabled is not supported.
```

The project retained the existing credential-management approach rather than changing authentication and potentially exposing credentials in Terraform state merely to finish the replica experiment. **No replica-lag or read-scaling measurements were made.** The unsuccessful creation request is a documented experiment boundary, not a completed horizontal-scaling result.

## 8. Security and access decisions

The environment emphasized reducing database exposure:

1. **Private database:** the RDS primary was not publicly accessible. Two private subnets covered distinct Availability Zones.
2. **No inbound SSH:** operator access to the EC2 runner used Systems Manager Session Manager.
3. **Restrictive security groups:** the runner could reach PostgreSQL on TCP 5432; Proxy and RDS accepted that traffic only from approved security-group sources.
4. **TLS:** clients used certificate validation (`sslmode=verify-full`) for database connections; RDS configuration set `rds.force_ssl=1`.
5. **Secrets:** RDS managed the master secret. Separate `app_user` and `readonly_user` secrets were handled through Secrets Manager rather than placed in checked-in Terraform variables.
6. **Least-privilege database roles:** the application role could perform workload DML but not schema changes; the read-only role was restricted to SELECT.
7. **Encryption at rest:** RDS storage and the runner root volume were encrypted.

This is a learning environment. It is **not** a formal security audit, production compliance assessment, or comprehensive threat-model validation.

## 9. Monitoring and bottleneck investigation

Selected existing CloudWatch samples for db.t4g.small:

| Metric | Single-AZ | Multi-AZ |
|---|---:|---:|
| Peak sampled CPU average | 73.86% | 55.48% |
| Minimum freeable memory | 814.66 MiB | 868.48 MiB |
| Swap observed | 0 MiB | 0 MiB |
| Peak sampled read IOPS | 0.20 | 0.22 |
| Peak sampled write IOPS | 264.87 | 175.17 |
| Peak sampled disk queue depth | 0.251 | 0.158 |
| Peak sampled write latency | 3.35 ms | 29.02 ms |

These are peaks of sampled interval averages, **not** transaction-level measurements and not necessarily matching the same moment or workload.

**Interpretation:**

- There was little evidence of sustained storage queue pressure in the observed windows. An io2 migration was not justified by the measurements, so it was **not** performed.
- Analytical joins and grouping cost, database CPU, burstable CPU-credit behavior, and client-side concurrency remain plausible contributors. The evidence does not establish a unique bottleneck.
- Multi-AZ write latency warrants further investigation, but synchronous replication overhead cannot be quantified from these brief observational windows.
- CloudWatch metrics, alarms, database logs, and saved client metrics provided complementary perspectives; none alone established root cause.

Read the [full findings](docs/findings.md) before interpreting the tables as general performance guidance.

## 10. Reproducing the lab

> **Cost and destruction warning:** Deploying RDS, Multi-AZ, EC2, and especially a temporary RDS Proxy incurs AWS charges. The Terraform configuration uses **`skip_final_snapshot = true`** and **`delete_automated_backups = true`**. Do not treat the cleanup configuration as suitable for a database containing important data.

### Prerequisites

- An AWS account with appropriate permissions and an authenticated AWS CLI profile.
- Terraform compatible with [the checked-in provider lockfile](infrastructure/.terraform.lock.hcl).
- A working operator environment (the original setup used GitHub Codespaces).
- Access to Session Manager and its client plugin for interactive EC2 access.
- Awareness that AWS service availability, permission requirements, prices, and engine restrictions can change.

### Step A — Review and deploy the baseline

```bash
git clone https://github.com/MrEktirir/aws-rds-highly-available-scalable-database.git
cd aws-rds-highly-available-scalable-database

cp infrastructure/terraform.tfvars.example infrastructure/terraform.tfvars
# Edit your account profile, region, instance settings, and feature flags.

terraform -chdir=infrastructure init
terraform -chdir=infrastructure validate
terraform -chdir=infrastructure plan
```

Inspect the plan before applying. For the original experimental sequence, deploy with `enable_multi_az = false`, `enable_read_replica = false`, and `enable_rds_proxy = false`. The default example is a starting point, **not** an instruction to apply without checking resources and costs.

Deploy only after reviewing the plan:

```bash
terraform -chdir=infrastructure apply
```

### Step B — Prepare the runner and database

Use SSM to access the EC2 instance and copy the repository's [SQL](sql/), [scripts](scripts/), and [experiments](experiments/) directories into `/opt/jlis`. The EC2 user data initializes a Python virtual environment and PostgreSQL client tools.

Then run the provided workflow **from the runner**, using its configured IAM instance role and private database connectivity:

1. Apply [`sql/01_schema.sql`](sql/01_schema.sql).
2. Generate [synthetic data](sql/02_seed_data.sql) and execute [validation](sql/03_validate_data.sql).
3. Run [`scripts/provision_credentials.py`](scripts/provision_credentials.py) to create application/read-only PostgreSQL users and populate their Secrets Manager values.
4. Apply [database grants](sql/04_permissions.sql) and [verify](sql/05_validate_permissions.sql).
5. Confirm that client TLS validation and read-only restrictions work before benchmarking.

The repository's [`scripts/run_sql.py`](scripts/run_sql.py) invokes `psql` using the appropriate connection metadata; it does not embed passwords in command-line arguments. Follow the script and [findings](docs/findings.md) rather than assuming an arbitrary execution order.

### Step C — Benchmark in controlled stages

```bash
cd /opt/jlis

# Single-AZ baseline matrix. Runs multiple tests and creates raw reports.
bash experiments/01_baseline.sh

# A focused analytical comparison after enabling Multi-AZ and resizing:
.venv/bin/python scripts/benchmark.py \
  --workload analytical --mode persistent \
  --concurrency 50 --duration 30 \
  --label medium-analytical-c50

# After provisioning an AVAILABLE RDS Proxy and verifying its target:
for mode in direct pool proxy; do
  .venv/bin/python scripts/benchmark.py \
    --workload read --mode "$mode" \
    --pool-size 10 --concurrency 10 \
    --duration 10 --label "medium-read-$mode"
done
```

For each phase, record **instance class, Multi-AZ state, client count, connection mode, elapsed time, and failure count**. Do not compare the resulting numbers without also reading [methodology and caveats](docs/findings.md). The proxy requires valid application credentials and may not be ready immediately after Terraform finishes creating its control-plane resource.

### Step D — Preserve evidence and teardown

Before destroying EC2, copy the benchmark output, validation results, and relevant CloudWatch extracts to safe storage. Check the evidence for credentials or private metadata **before** committing anything publicly.

```bash
terraform -chdir=infrastructure plan -destroy
# Inspect the deletion plan and obtain any needed approval.
terraform -chdir=infrastructure destroy
```

Verify all project-specific RDS instances, proxies, EC2 instances, alarms, security groups, storage, Secrets Manager secrets, and logs that matter to your account. Terraform's resource count alone does not establish that the account has zero residual cost.

## 11. Repository map

```text
.
├── infrastructure/         # Terraform VPC, IAM, EC2, RDS, Proxy, alarms
├── sql/                    # Schema, synthetic data, integrity, privileges
├── scripts/                # Credentials, SQL runner, benchmark, metrics
├── experiments/            # Baseline experiment runner
├── docs/
│   └── findings.md         # Analysis, constraints, focused reproduction
├── reports/
│   ├── summary.csv         # All saved non-warmup benchmark summaries
│   └── evidence/           # Baseline report and archived raw evidence
├── .gitignore              # Excludes local credentials, Terraform state
└── README.md
```

The published summary deliberately retains the **failed early proxy attempt** rather than presenting only successful results. See [`reports/summary.csv`](reports/summary.csv) for all saved runs.

## 12. Cleanup outcome and remaining caveat

The final project report states that **Terraform destroyed all 40 managed resources** after evidence collection. An **empty AWS-created Proxy log group** remained outside Terraform management at the end of that cleanup. Accordingly, the project does **not** claim that every project-related log resource was removed or that AWS charges were independently reconciled to zero.

Neither an exact total project bill nor replicated confidence intervals are reported. Costs and test outcomes depend on region, timing, account settings, and current AWS pricing.

## 13. Lessons learned

1. **Workload before hardware.** Increasing RAM without examining the SQL execution profile may leave reporting throughput essentially unchanged.
2. **Connections are part of latency.** Fresh TLS setup can dominate a simple primary-key lookup; connection reuse changes the measurement dramatically.
3. **High availability and read scaling solve different problems.** A Multi-AZ standby is for recovery, whereas a read replica, if supported and deployed, would have a separate query endpoint.
4. **Control-plane readiness matters.** A created Proxy is not necessarily an available Proxy; gate testing on actual target availability.
5. **A failed experiment is still evidence.** The rejected read-replica request and interrupted failover benchmark are recorded rather than described as completed successes.
6. **Make cleanup an experiment phase.** Preserve reports, inspect Terraform destruction plans, confirm project resources are gone, and record any residual artifacts.

---

**Project type:** AWS Data Engineering / Database Reliability / Performance Engineering learning portfolio  
**Environment:** Amazon RDS PostgreSQL 16.16 · Terraform · Amazon EC2 · Python · AWS Systems Manager · Secrets Manager · CloudWatch  
**Data:** 100% synthetic; no real logistics or personnel records

**Further reading:** [Detailed findings](docs/findings.md) · [Measured results](reports/summary.csv) · [Infrastructure source](infrastructure/) · [Schema and seed data](sql/)
