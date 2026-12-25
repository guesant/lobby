"""Regression tests for dependency vulnerability comparison."""

import unittest
from collections import Counter
from pathlib import Path

from dependency_regression import (
    base_sha,
    osv_findings,
    regression,
    relative_location,
    trivy_findings,
)


def osv_report(root, version="11.2", path="uv.lock"):
    return {
        "version": "2.1.0",
        "runs": [
            {
                "tool": {"driver": {"name": "osv-scanner"}},
                "results": [
                    {
                        "ruleId": "CVE-example",
                        "level": "warning",
                        "message": {"text": f"Package 'wcmatch@{version}' is vulnerable"},
                        "locations": [
                            {
                                "physicalLocation": {
                                    "artifactLocation": {
                                        "uri": (root / path).as_uri()
                                    }
                                }
                            }
                        ],
                    }
                ],
            }
        ],
    }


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
    def test_osv_existing_and_fixed(self):
        base_root = Path("/base")
        head_root = Path("/head")
        base = osv_findings(osv_report(base_root), base_root)
        head = osv_findings(osv_report(head_root), head_root)
        self.assertFalse(regression(base, head))
        self.assertFalse(regression(base, Counter()))
        self.assertTrue(regression(Counter(), head))

    def test_osv_version_or_location_changes_are_new(self):
        root = Path("/repo")
        base = osv_findings(osv_report(root), root)
        for report in (
            osv_report(root, version="12.0"),
            osv_report(root, path="other/uv.lock"),
        ):
            self.assertTrue(regression(base, osv_findings(report, root)))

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
            osv_findings({"version": "2.1.0", "runs": []}, root)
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
