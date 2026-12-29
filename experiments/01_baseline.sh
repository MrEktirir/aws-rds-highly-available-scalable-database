#!/bin/bash

set -Eeuo pipefail

cd "$(dirname "$0")/.."

PYTHON="${PYTHON:-/opt/jlis/.venv/bin/python}"

WORKERS="${WORKERS:-1 5 10 25 50}"
WORKLOADS="${WORKLOADS:-read mixed analytical}"
DURATION="${DURATION:-30}"
WARMUP="${WARMUP:-10}"

mkdir -p reports/raw

START=$(date -u +%Y-%m-%dT%H:%M:%S+00:00)

for workload in $WORKLOADS; do
    for concurrency in $WORKERS; do

        label="baseline-${workload}-c${concurrency}"

        echo "=================================="
        echo "EXPERIMENT: $label"
        echo "=================================="

        "$PYTHON" scripts/run_sql.py \
            sql/06_reset_benchmark.sql

        "$PYTHON" scripts/benchmark.py \
            --workload read \
            --mode persistent \
            --concurrency "$concurrency" \
            --duration "$WARMUP" \
            --label "warmup-${label}"

        "$PYTHON" scripts/benchmark.py \
            --workload "$workload" \
            --mode persistent \
            --concurrency "$concurrency" \
            --duration "$DURATION" \
            --label "$label"

    done
done

END=$(date -u +%Y-%m-%dT%H:%M:%S+00:00)

"$PYTHON" scripts/run_sql.py \
    sql/06_reset_benchmark.sql

"$PYTHON" scripts/collect_metrics.py \
    --target primary \
    --start "$START" \
    --end "$END" \
    --label baseline

echo "BASELINE_EXPERIMENTS_COMPLETE"
