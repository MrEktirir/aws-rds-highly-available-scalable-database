# JLIS | PostgreSQL on Amazon RDS

How much does a larger database help when 50 clients run the same reporting workload? In this lab, moving from db.t4g.small to db.t4g.medium left throughput near 19 transactions per second. The evidence supports testing query costs before paying for more memory.

## Results

| Experiment | TPS | Transaction p95 (ms) |
|---|---:|---:|
| Analytical, 50 clients, small | 19.499 | 3677.408 |
| Analytical, 50 clients, medium | 19.145 | 3591.788 |
| Reads, 10 clients, fresh direct connections | 45.074 | 372.549 |
| Reads, 10 clients, local pool | 2310.674 | 6.096 |
| Reads, 10 clients, available proxy | 84.700 | 197.531 |

Local connection reuse had the largest measured benefit for short reads. Each row represents one short run. See [methods and limitations](docs/findings.md) and [all recorded results excluding warm-ups](reports/summary.csv), including the early proxy timeout.

Terraform destroyed all 40 managed resources after evidence collection. An empty AWS-created proxy log group remains outside Terraform.

## Architecture

A simulated Joint Logistics Information System uses one million synthetic records across eight PostgreSQL 16.16 tables in eu-central-1.

```text
Session Manager → EC2 t4g.small → TLS → private RDS primary → Multi-AZ standby
                              ↘ TLS → RDS Proxy → primary
```

The runner uses a public subnet and an instance role. Database subnets span two Availability Zones. The Python client verifies server certificates and retrieves credentials from Secrets Manager. The local psycopg pool runs inside the client. The proxy was a temporary test endpoint.

## Availability and scope

A fresh connection succeeded after the Multi-AZ failover. The test did not time downtime or demonstrate automatic application recovery. The standby served no benchmark reads. AWS rejected the planned read replica with RDS-managed master credentials on this source. We kept credential management unchanged and skipped replica testing.

## Reproduction guide

1. Review [Terraform settings](infrastructure/terraform.tfvars.example) and [infrastructure](infrastructure/). Configure a private variables file and authenticated AWS profile. Review the plan before applying. Running this lab incurs charges.
2. Transfer scripts, SQL and experiments to /opt/jlis on the runner. Use the ec2-user account and the local virtual environment. Provision application credentials with scripts/provision_credentials.py and run the numbered schema, seed, validation and permission steps in [sql](sql/).
3. [Baseline automation](experiments/01_baseline.sh) documents the original matrix. For the focused follow-up, use the commands in [the findings](docs/findings.md). Collect summaries with scripts/summarize_results.py.
4. Save reports outside EC2 before teardown. Review the destroy plan carefully. This disposable lab skips the final snapshot and deletes automated backups.

Keep Terraform state, plans, credentials and private variables outside version control.
