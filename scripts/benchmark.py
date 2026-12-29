import argparse
import csv
import json
import math
import random
import statistics
import threading
import time

from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from pathlib import Path

import psutil

from psycopg_pool import ConnectionPool

from db_common import connect, connection_config
from workloads import execute_workload


def percentile(values, p):
    if not values:
        return None

    ordered = sorted(values)

    index = max(
        0,
        math.ceil(len(ordered) * p / 100) - 1
    )

    return round(ordered[index], 3)


def summarize(values):
    return {
        "count": len(values),
        "mean_ms": (
            round(statistics.mean(values), 3)
            if values else None
        ),
        "p50_ms": percentile(values, 50),
        "p95_ms": percentile(values, 95),
        "p99_ms": percentile(values, 99),
        "max_ms": (
            round(max(values), 3)
            if values else None
        )
    }


def worker(
    worker_id,
    args,
    config,
    pool,
    start_event,
    timing
):
    rng = random.Random(42 + worker_id)

    latencies = []
    connection_times = []
    errors = Counter()

    persistent_conn = None

    start_event.wait()

    try:
        while time.monotonic() < timing["deadline"]:
            started = time.perf_counter()

            conn = None

            try:
                if args.mode == "pool":
                    acquired = time.perf_counter()

                    with pool.connection() as conn:
                        connection_times.append(
                            (time.perf_counter() - acquired)
                            * 1000
                        )

                        with conn.transaction():
                            execute_workload(
                                conn, args.workload, rng
                            )

                elif args.mode == "persistent":
                    if (
                        persistent_conn is None
                        or persistent_conn.closed
                    ):
                        acquired = time.perf_counter()

                        persistent_conn = connect(config)

                        connection_times.append(
                            (time.perf_counter() - acquired)
                            * 1000
                        )

                    with persistent_conn.transaction():
                        execute_workload(
                            persistent_conn,
                            args.workload,
                            rng
                        )

                else:
                    acquired = time.perf_counter()

                    conn = connect(config)

                    connection_times.append(
                        (time.perf_counter() - acquired)
                        * 1000
                    )

                    with conn.transaction():
                        execute_workload(
                            conn, args.workload, rng
                        )

                latencies.append(
                    (time.perf_counter() - started)
                    * 1000
                )

            except Exception as exc:
                error_code = (
                    getattr(exc, "sqlstate", None)
                    or type(exc).__name__
                )

                errors[error_code] += 1

                if persistent_conn is not None:
                    persistent_conn.close()
                    persistent_conn = None

                time.sleep(0.05)

            finally:
                if conn is not None and args.mode != "pool":
                    conn.close()

    finally:
        if persistent_conn is not None:
            persistent_conn.close()

    return latencies, connection_times, errors


def monitor_runner(stop_event, samples):
    psutil.cpu_percent(interval=None)

    while not stop_event.wait(1):
        samples.append({
            "cpu_percent": psutil.cpu_percent(
                interval=None
            ),
            "memory_percent": (
                psutil.virtual_memory().percent
            )
        })


def main():
    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--workload",
        choices=["read", "write", "mixed", "analytical"],
        default="mixed"
    )

    parser.add_argument(
        "--mode",
        choices=["direct", "persistent", "pool", "proxy"],
        default="persistent"
    )

    parser.add_argument(
        "--target",
        choices=["primary", "replica"],
        default="primary"
    )

    parser.add_argument(
        "--concurrency",
        type=int,
        default=10
    )

    parser.add_argument(
        "--duration",
        type=int,
        default=30
    )

    parser.add_argument(
        "--pool-size",
        type=int,
        default=10
    )

    parser.add_argument(
        "--label",
        required=True
    )

    args = parser.parse_args()

    if not 1 <= args.concurrency <= 200:
        parser.error("Concurrency must be between 1 and 200")

    if not 1 <= args.duration <= 300:
        parser.error("Duration must be between 1 and 300")

    if not 1 <= args.pool_size <= 200:
        parser.error("Invalid pool size")

    if args.target == "replica":
        if args.workload in ("write", "mixed"):
            parser.error("Replica requires read-only workload")

        if args.mode == "proxy":
            parser.error("Proxy targets primary only")

    target = (
        "proxy" if args.mode == "proxy"
        else args.target
    )

    role = (
        "readonly"
        if args.target == "replica"
        else "app"
    )

    config = connection_config(target, role)

    pool = None

    if args.mode == "pool":
        pool = ConnectionPool(
            kwargs=config,
            min_size=1,
            max_size=args.pool_size,
            timeout=10,
            open=False
        )

        pool.open(wait=True)

    latencies = []
    connection_times = []
    errors = Counter()
    runner_samples = []

    start_event = threading.Event()
    stop_event = threading.Event()
    timing = {}

    monitor = threading.Thread(
        target=monitor_runner,
        args=(stop_event, runner_samples),
        daemon=True
    )

    started_at = datetime.now(timezone.utc)

    try:
        with ThreadPoolExecutor(
            max_workers=args.concurrency
        ) as executor:

            futures = [
                executor.submit(
                    worker,
                    i,
                    args,
                    config,
                    pool,
                    start_event,
                    timing
                )
                for i in range(args.concurrency)
            ]

            monitor.start()

            started = time.monotonic()
            timing["deadline"] = started + args.duration

            start_event.set()

            for future in futures:
                latency, connections, failures = future.result()

                latencies.extend(latency)
                connection_times.extend(connections)
                errors.update(failures)

            elapsed = time.monotonic() - started

    finally:
        stop_event.set()

        if monitor.is_alive():
            monitor.join()

        if pool is not None:
            pool.close()

    successful = len(latencies)
    failed = sum(errors.values())
    total = successful + failed

    result = {
        "label": args.label,
        "started_at": started_at.isoformat(),
        "configuration": vars(args),
        "elapsed_seconds": round(elapsed, 3),
        "successful_transactions": successful,
        "failed_transactions": failed,
        "tps": round(successful / elapsed, 3),
        "error_rate_pct": (
            round(failed / total * 100, 3)
            if total else None
        ),
        "transaction_latency": summarize(latencies),
        "connection_acquisition": summarize(
            connection_times
        ),
        "errors": dict(errors),
        "runner": {
            "mean_cpu_pct": (
                round(statistics.mean(
                    s["cpu_percent"] for s in runner_samples
                ), 2)
                if runner_samples else None
            ),
            "max_memory_pct": (
                max(
                    s["memory_percent"]
                    for s in runner_samples
                )
                if runner_samples else None
            )
        }
    }

    output = Path("reports/raw")
    output.mkdir(parents=True, exist_ok=True)

    safe_label = "".join(
        c if c.isalnum() or c in "-_" else "_"
        for c in args.label
    )

    timestamp = started_at.strftime(
        "%Y%m%dT%H%M%S%fZ"
    )

    stem = f"{timestamp}_{safe_label}"

    (output / f"{stem}.json").write_text(
        json.dumps(result, indent=2)
    )

    with (output / f"{stem}_latency.csv").open(
        "w", newline=""
    ) as file:
        writer = csv.writer(file)
        writer.writerow(["transaction_latency_ms"])

        writer.writerows(
            [round(value, 3)]
            for value in latencies
        )

    print(json.dumps(result, indent=2))

    if successful == 0:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
