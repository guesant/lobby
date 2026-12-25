"""Compare dependency vulnerabilities without suppressing scanner failures."""

import json
import os
import re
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


# Official image: osv-reporter is not released as a standalone binary.
OSV_REPORTER_IMAGE = "ghcr.io/google/osv-scanner-action:v2.7.1@sha256:3fa25659351c9a5527b30d73b6f3c2ee0bcac106d6220948211d87379d08f243"


def scan_osv(root, output):
    result = run(
        [
            "osv-scanner",
            "scan",
            "source",
            "--recursive",
            "--format",
            "json",
            "--output-file",
            str(output),
            ".",
        ],
        root,
        check=False,
    )
    if result.returncode not in (0, 1):
        raise ValueError(f"OSV Scanner failed with exit code {result.returncode}")
    report = read_json(output)
    if not isinstance(report["results"], (list, type(None))):
        raise ValueError("Invalid OSV JSON results")
    for source in report["results"] or []:
        source["source"]["path"] = relative_location(source["source"]["path"], root)
        if not isinstance(source["packages"], list):
            raise ValueError("Invalid OSV package results")
    output.write_text(json.dumps(report), encoding="utf-8")
    output.chmod(0o644)
    return result.returncode


def osv_reporter(directory, *args):
    result = subprocess.run(
        [
            "sudo",
            "-n",
            os.environ["CONTAINER_RUNTIME"],
            "run",
            "--rm",
            "--pull=never",
            "--network=none",
            "--read-only",
            "--cap-drop=ALL",
            "--security-opt=no-new-privileges",
            "--mount",
            f"type=bind,src={directory / 'base.json'},dst=/base.json,readonly",
            "--mount",
            f"type=bind,src={directory / 'candidate.json'},dst=/candidate.json,readonly",
            "--entrypoint",
            "/root/osv-reporter",
            OSV_REPORTER_IMAGE,
            *args,
        ],
        capture_output=True,
        text=True,
    )
    # Reporter may return zero on unreadable reports; do not accept diagnostics.
    if result.stderr:
        print(result.stderr, file=sys.stderr, end="")
        raise ValueError("OSV Reporter emitted diagnostics")
    if result.returncode not in (0, 1):
        raise ValueError(f"OSV Reporter failed with exit code {result.returncode}")
    return result


def compare_osv(baseline, root, temporary, reports):
    scan_osv(baseline, temporary / "base.json")
    status = scan_osv(root, temporary / "candidate.json")
    run(
        ["sudo", "-n", os.environ["CONTAINER_RUNTIME"], "pull", OSV_REPORTER_IMAGE],
        root,
    )
    full = osv_reporter(
        temporary,
        "--new=/candidate.json",
        "--output-files=sarif:#stdout",
        "--fail-on-vuln=true",
    )
    if full.returncode != status or not json.loads(full.stdout)["runs"]:
        raise ValueError("OSV Scanner and Reporter disagree on full scan")
    (reports / "osv.sarif").write_text(full.stdout, encoding="utf-8")
    diff = osv_reporter(
        temporary,
        "--old=/base.json",
        "--new=/candidate.json",
        "--fail-on-vuln=true",
    )
    print(diff.stdout, end="", flush=True)
    return diff.returncode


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
                return compare_osv(baseline, root, temporary, reports)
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
