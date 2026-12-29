"""Check archived benchmark evidence offline with python -m unittest discover -s tests."""
import csv
import json
import unittest
from pathlib import Path

REPORTS = Path(__file__).resolve().parents[1] / "reports"


class ReportTests(unittest.TestCase):
    def test_evidence_matches_summary(self):
        with (REPORTS / "summary.csv").open() as source:
            rows = {row["started_at"]: row for row in csv.DictReader(source)}
        self.assertTrue(rows)
        for path in (REPORTS / "evidence/raw").glob("*.json"):
            data = json.loads(path.read_text())
            if "metrics" in data:
                continue
            with self.subTest(report=path.name):
                with path.with_name(path.stem + "_latency.csv").open() as source:
                    samples = csv.DictReader(source)
                    self.assertEqual(samples.fieldnames, ["transaction_latency_ms"])
                    self.assertEqual(sum(1 for _ in samples), data["successful_transactions"])
                if data["label"].startswith("warmup-"):
                    continue
                row = rows.pop(data["started_at"])
                self.assertEqual(row["label"], data["label"])
                self.assertEqual(float(row["tps"]), data["tps"])
                self.assertEqual(int(row["failed"]), data["failed_transactions"])
                p95 = data["transaction_latency"]["p95_ms"]
                self.assertEqual(row["p95_ms"], "" if p95 is None else str(p95))
        self.assertFalse(rows)
