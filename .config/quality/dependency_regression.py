"""Compare dependency vulnerabilities without suppressing scanner failures."""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from collections import Counter
from pathlib import Path
from urllib.parse import unquote, urlsplit

Finding = tuple[str, ...]


def read_json(path):
    with path.open(encoding="utf-8") as stream:
        return json.load(stream)


def required_string(value):
    if not isinstance(value, str) or not value:
        raise ValueError("Missing vulnerability identity field")
    return value


def relative_location(value, root):
    value = required_string(value)
    uri = urlsplit(value)
    if uri.scheme:
        if uri.scheme != "file" or uri.netloc not in ("", "localhost"):
            raise ValueError(f"Unsupported report URI: {value}")
        value = unquote(uri.path)
    path = Path(value)
    if path.is_absolute():
        path = path.relative_to(root)
    if ".." in path.parts or not path.parts:
        raise ValueError(f"Invalid report location: {value}")
    return path.as_posix()


def osv_findings(report, root):
    if report["version"] != "2.1.0" or not report["runs"]:
        raise ValueError("Invalid OSV SARIF report")
    findings = Counter()
    for run in report["runs"]:
        if run["tool"]["driver"]["name"] != "osv-scanner":
            raise ValueError("Unexpected SARIF producer")
        for result in run["results"]:
            locations = result["locations"]
            if not locations:
                raise ValueError("OSV result has no location")
            for location in locations:
                uri = location["physicalLocation"]["artifactLocation"]["uri"]
                key = (
                    required_string(result["ruleId"]),
                    required_string(result["message"]["text"]),
                    required_string(result["level"]),
                    relative_location(uri, root),
                )
                findings[key] += 1
    return findings


def trivy_findings(report, root):
    if report["SchemaVersion"] != 2 or not isinstance(report["Results"], list):
        raise ValueError("Invalid Trivy inventory")
    findings = Counter()
    for result in report["Results"]:
        for vulnerability in result.get("Vulnerabilities") or []:
            severity = required_string(vulnerability["Severity"])
            if severity not in ("HIGH", "CRITICAL"):
                continue
            key = (
                required_string(vulnerability["VulnerabilityID"]),
                required_string(result["Type"]),
                required_string(vulnerability["PkgName"]),
                required_string(vulnerability["InstalledVersion"]),
                severity,
                relative_location(result["Target"], root),
            )
            findings[key] += 1
    return findings


def regression(base, candidate):
    return candidate - base


def report_delta(scanner, base, candidate):
    introduced = regression(base, candidate)
    groups = (
        ("Existing", base & candidate),
        ("Resolved", base - candidate),
        ("Introduced", introduced),
    )
    for label, findings in groups:
        print(f"{scanner}: {label}: {findings.total()}", flush=True)
        for identity, count in sorted(findings.items()):
            print(f"  {count} x {' | '.join(identity)}", flush=True)
    return bool(introduced)


def run(args, root, *, check=True):
    return subprocess.run(args, cwd=root, check=check)


def scan_osv(root, output):
    result = run(
        [
            "osv-scanner",
            "scan",
            "source",
            "--recursive",
            "--format",
            "sarif",
            "--output-file",
            str(output),
            ".",
        ],
        root,
        check=False,
    )
    if result.returncode not in (0, 1):
        raise ValueError(f"OSV Scanner failed with exit code {result.returncode}")
    findings = osv_findings(read_json(output), root)
    if bool(findings) != (result.returncode == 1):
        raise ValueError("OSV exit code and SARIF findings disagree")
    return findings


def scan_trivy(root, output, cache, *, baseline):
    args = [
        "trivy",
        "fs",
        "--cache-dir",
        str(cache),
        "--no-progress",
        "--scanners",
        "vuln",
        "--list-all-pkgs",
        "--skip-dirs",
        ".git",
        "--skip-dirs",
        ".build",
        "--skip-dirs",
        ".cache",
        "--skip-dirs",
        ".local",
        "--skip-dirs",
        "src/vendor",
        "--format",
        "json",
        "--output",
        str(output),
    ]
    if not baseline:
        args.append("--skip-db-update")
    run([*args, "."], root)
    return trivy_findings(read_json(output), root)


def publish_trivy(root, inventory, reports):
    for fmt, filename in (
        ("sarif", "trivy.sarif"),
        ("cyclonedx", "dependencies.cdx.json"),
        ("spdx-json", "dependencies.spdx.json"),
    ):
        args = ["trivy", "convert", "--format", fmt]
        if fmt == "sarif":
            args.extend(["--severity", "HIGH,CRITICAL"])
        run([*args, "--output", str(reports / filename), str(inventory)], root)


def base_sha(event, payload):
    if event == "pull_request":
        sha = payload["pull_request"]["base"]["sha"]
    elif event == "merge_group":
        sha = payload["merge_group"]["base_sha"]
    else:
        raise ValueError(f"Unsupported differential scan event: {event}")
    if not isinstance(sha, str) or not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise ValueError("Missing or invalid target commit SHA")
    return sha


def compare(scanner):
    root = Path.cwd().resolve()
    reports = root / ".build/reports/ci"
    sha = base_sha(
        os.environ["GITHUB_EVENT_NAME"],
        read_json(Path(os.environ["GITHUB_EVENT_PATH"])),
    )
    run(["git", "merge-base", "--is-ancestor", sha, "HEAD"], root)
    with tempfile.TemporaryDirectory(prefix="dependency-regression-") as directory:
        temporary = Path(directory).resolve()
        baseline = temporary / "base"
        git = ["git", "-c", "core.hooksPath=/dev/null"]
        run([*git, "worktree", "add", "--detach", str(baseline), sha], root)
        try:
            if scanner == "osv":
                base = scan_osv(baseline, temporary / "base.sarif")
                candidate_report = temporary / "candidate.sarif"
                candidate = scan_osv(root, candidate_report)
                shutil.copyfile(candidate_report, reports / "osv.sarif")
            elif scanner == "trivy":
                cache = temporary / "trivy-cache"
                base = scan_trivy(
                    baseline, temporary / "base.json", cache, baseline=True
                )
                inventory = temporary / "candidate.json"
                candidate = scan_trivy(root, inventory, cache, baseline=False)
                publish_trivy(root, inventory, reports)
            else:
                raise ValueError(f"Unsupported scanner: {scanner}")
            return int(report_delta(scanner, base, candidate))
        finally:
            run([*git, "worktree", "remove", "--force", str(baseline)], root)


def main():
    try:
        return compare(sys.argv[1])
    except (
        OSError,
        ValueError,
        KeyError,
        IndexError,
        TypeError,
        subprocess.CalledProcessError,
    ) as error:
        print(f"Dependency regression scan failed: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
