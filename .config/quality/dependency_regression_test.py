"""Regression tests for dependency vulnerability comparison."""

import unittest
from collections import Counter
from pathlib import Path

from dependency_regression import (
    base_sha,
    regression,
    relative_location,
    trivy_findings,
)


def trivy_report(version="11.2", severity="HIGH", path="uv.lock"):
    return {
        "SchemaVersion": 2,
        "Results": [
            {
                "Target": path,
                "Type": "uv",
                "Vulnerabilities": [
                    {
                        "VulnerabilityID": "CVE-example",
                        "PkgName": "wcmatch",
                        "InstalledVersion": version,
                        "Severity": severity,
                    }
                ],
            }
        ],
    }


class DependencyRegressionTest(unittest.TestCase):
    def test_trivy_threshold_and_version(self):
        root = Path("/repo")
        base = trivy_findings(trivy_report(), root)
        self.assertFalse(regression(base, trivy_findings(trivy_report(), root)))
        self.assertFalse(trivy_findings(trivy_report(severity="MEDIUM"), root))
        self.assertTrue(
            regression(base, trivy_findings(trivy_report(version="12.0"), root))
        )
        self.assertTrue(
            regression(base, trivy_findings(trivy_report(severity="CRITICAL"), root))
        )

    def test_duplicate_occurrence(self):
        finding = ("CVE-example", "package")
        self.assertEqual(
            regression(Counter({finding: 1}), Counter({finding: 2})),
            Counter({finding: 1}),
        )

    def test_invalid_reports_and_locations(self):
        root = Path("/repo")
        with self.assertRaises(ValueError):
            trivy_findings({"SchemaVersion": 2, "Results": None}, root)
        for location in ("../uv.lock", "/outside/uv.lock", "https://example.com"):
            with self.assertRaises(ValueError):
                relative_location(location, root)

    def test_base_sha(self):
        sha = "a" * 40
        self.assertEqual(
            base_sha("pull_request", {"pull_request": {"base": {"sha": sha}}}), sha
        )
        self.assertEqual(
            base_sha("merge_group", {"merge_group": {"base_sha": sha}}), sha
        )
        with self.assertRaises(ValueError):
            base_sha("pull_request", {"pull_request": {"base": {"sha": "next"}}})


if __name__ == "__main__":
    unittest.main()
