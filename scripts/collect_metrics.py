import argparse
import json
import os

from datetime import datetime, timedelta, timezone
from pathlib import Path

import boto3


REGION = os.getenv("AWS_REGION", "eu-central-1")
PROJECT = os.getenv("JLIS_PROJECT", "rds-ha-scalable")

METRICS = [
    "CPUUtilization",
    "CPUCreditBalance",
    "CPUCreditUsage",
    "CPUSurplusCreditBalance",
    "CPUSurplusCreditsCharged",
    "FreeableMemory",
    "SwapUsage",
    "DatabaseConnections",
    "ReadIOPS",
    "WriteIOPS",
    "ReadLatency",
    "WriteLatency",
    "ReadThroughput",
    "WriteThroughput",
    "DiskQueueDepth",
    "FreeStorageSpace",
    "NetworkReceiveThroughput",
    "NetworkTransmitThroughput",
    "ReplicaLag"
]


def main():
    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--target",
        choices=["primary", "replica"],
        default="primary"
    )

    parser.add_argument(
        "--minutes",
        type=int,
        default=15
    )

    parser.add_argument("--start")
    parser.add_argument("--end")

    parser.add_argument("--label", required=True)

    args = parser.parse_args()

    cw = boto3.client(
        "cloudwatch",
        region_name=REGION
    )

    end = (
        datetime.fromisoformat(args.end)
        if args.end
        else datetime.now(timezone.utc)
    )

    start = (
        datetime.fromisoformat(args.start)
        if args.start
        else end - timedelta(minutes=args.minutes)
    )

    if start.tzinfo is None or end.tzinfo is None:
        parser.error("Timestamps must include timezone")

    if start >= end:
        parser.error("Invalid time range")

    identifier = f"{PROJECT}-{args.target}"

    results = {}

    for metric in METRICS:

        if metric == "ReplicaLag" and args.target != "replica":
            continue

        period = (
            300 if "Credit" in metric
            else 60
        )

        response = cw.get_metric_statistics(
            Namespace="AWS/RDS",
            MetricName=metric,
            Dimensions=[
                {
                    "Name": "DBInstanceIdentifier",
                    "Value": identifier
                }
            ],
            StartTime=start,
            EndTime=end,
            Period=period,
            Statistics=[
                "Average",
                "Minimum",
                "Maximum"
            ]
        )

        points = sorted(
            response["Datapoints"],
            key=lambda p: p["Timestamp"]
        )

        results[metric] = points

        print(
            f"{metric:30} "
            f"{len(points):4} datapoints"
        )

    payload = {
        "target": args.target,
        "start": start.isoformat(),
        "end": end.isoformat(),
        "metrics": results
    }

    output = Path("reports/raw")
    output.mkdir(parents=True, exist_ok=True)

    label = "".join(
        c if c.isalnum() or c in "-_" else "_"
        for c in args.label
    )

    timestamp = datetime.now(
        timezone.utc
    ).strftime("%Y%m%dT%H%M%S%fZ")

    path = output / (
        f"{timestamp}_{label}_cloudwatch.json"
    )

    path.write_text(
        json.dumps(
            payload,
            indent=2,
            default=str
        )
    )

    print(f"METRICS_SAVED: {path}")


if __name__ == "__main__":
    main()
