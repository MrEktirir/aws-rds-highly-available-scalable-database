import csv
import json

from pathlib import Path


def main():
    rows = []

    for path in sorted(
        Path("reports/raw").glob("*.json")
    ):
        data = json.loads(path.read_text())

        if "successful_transactions" not in data:
            continue

        if data["label"].startswith("warmup-"):
            continue

        config = data["configuration"]
        latency = data["transaction_latency"]

        rows.append({
            "label": data["label"],
            "started_at": data["started_at"],
            "target": config["target"],
            "workload": config["workload"],
            "mode": config["mode"],
            "concurrency": config["concurrency"],
            "duration_seconds": data["elapsed_seconds"],
            "tps": data["tps"],
            "mean_ms": latency["mean_ms"],
            "p50_ms": latency["p50_ms"],
            "p95_ms": latency["p95_ms"],
            "p99_ms": latency["p99_ms"],
            "successful": data["successful_transactions"],
            "failed": data["failed_transactions"],
            "error_rate_pct": data["error_rate_pct"],
            "runner_cpu_pct": data["runner"]["mean_cpu_pct"],
            "runner_memory_pct": data["runner"]["max_memory_pct"]
        })

    if not rows:
        print("NO_BENCHMARK_RESULTS")
        return

    output = Path("reports/raw/benchmark_summary.csv")

    with output.open("w", newline="") as file:
        writer = csv.DictWriter(
            file,
            fieldnames=list(rows[0])
        )

        writer.writeheader()
        writer.writerows(rows)

    print(
        f"{'LABEL':38} "
        f"{'TPS':>10} "
        f"{'P95 MS':>10} "
        f"{'ERROR %':>10}"
    )

    for row in rows:
        print(
            f"{row['label']:38} "
            f"{str(row['tps']):>10} "
            f"{str(row['p95_ms']):>10} "
            f"{str(row['error_rate_pct']):>10}"
        )

    print(f"TOTAL_EXPERIMENTS: {len(rows)}")
    print(f"SUMMARY_SAVED: {output}")


if __name__ == "__main__":
    main()
