"""Check that every PHP consumer uses the same exact runtime version."""

import json
import os
import re
import subprocess
import sys
from datetime import UTC, datetime, timedelta
from pathlib import Path
from xml.etree import ElementTree

IMAGE = re.compile(
    r"dunglas/frankenphp:1-php(\d+\.\d+\.\d+)-bookworm@sha256:[a-f0-9]{64}"
)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def image_version(root):
    containerfile = (root / "src/container/Containerfile").read_text()

    stages = re.findall(
        r"^FROM[ \t]+(\S+)[ \t]+AS[ \t]+([\w-]+)[ \t]*$", containerfile, re.M
    )
    parents = {stage: parent for parent, stage in stages}
    require(
        len(stages) == 6 and len(parents) == 6,
        "Containerfile: unexpected or duplicate build stage",
    )
    require(
        len(re.findall(r"^\s*FROM\s", containerfile, re.M | re.I)) == len(stages),
        "Containerfile: unexpected FROM instruction",
    )
    image = IMAGE.fullmatch(parents.get("base", ""))
    require(image, "Containerfile: PHP base must pin an exact version and digest")
    version = image.group(1)
    require(
        parents.get("composer", "").startswith("composer/composer:")
        and parents.get("toolchain") == "base"
        and parents.get("dev") == "toolchain"
        and parents.get("prod-builder") == "toolchain"
        and parents.get("prod") == "base",
        "Containerfile: all PHP stages must derive from the shared base",
    )

    return version


def check(root):
    src = root / "src"
    version = image_version(root)
    manifest = json.loads((src / "composer.json").read_text())
    lock = json.loads((src / "composer.lock").read_text())
    renovate = json.loads((root / ".github/renovate.json").read_text())
    rector = (src / "rector.php").read_text()
    psalm = ElementTree.parse(src / "psalm.xml").getroot()

    require(manifest["require"]["php"] == version, "composer.json: PHP mismatch")
    require(
        manifest["config"]["bump-after-update"] is False
        and manifest["config"]["update-with-minimal-changes"] is True
        and manifest["config"]["policy"]["cooldown"]["period"]
        == renovate["minimumReleaseAge"],
        "Composer: preserve manifest constraints and release cooldown",
    )
    require(
        renovate["composer"]["composerIgnorePlatformReqs"] == ["ext-*", "lib-*"],
        "Renovate: only extension and system-library requirements may be ignored",
    )
    require(lock["platform"]["php"] == version, "composer.lock: PHP mismatch")
    require(
        "php" not in manifest.get("require-dev", {})
        and "php" not in lock.get("platform-dev", {}),
        "Composer: do not declare a separate development PHP version",
    )
    require(
        "php" not in manifest.get("config", {}).get("platform", {})
        and "php" not in lock.get("platform-overrides", {}),
        "Composer: separate simulated PHP version is forbidden",
    )
    require(
        "php" not in renovate.get("constraints", {})
        and "php" not in renovate.get("composer", {}).get("constraints", {})
        and not any(
            "php" in rule.get("constraints", {})
            for rule in renovate.get("packageRules", [])
        ),
        "Renovate: derive the PHP constraint from composer.json",
    )
    require(
        re.findall(r"->withPhpSets\(([^)]*)\)", rector) == [""]
        and "->withPhpVersion(" not in rector,
        "Rector: derive the PHP version from composer.json",
    )
    require(
        "phpVersion" not in psalm.attrib,
        "Psalm: do not override the Composer PHP version",
    )
    return version


def locked_packages(lock):
    return {
        package["name"]: package
        for group in ("packages", "packages-dev")
        for package in lock[group]
    }


def locked_versions(lock):
    return {
        name: package["version"] for name, package in locked_packages(lock).items()
    }


def numeric_version(version):
    match = re.fullmatch(r"v?(\d+(?:\.\d+){0,3})", version)
    require(match, f"Cannot determine major version of {version!r}")
    parts = tuple(map(int, match.group(1).split(".")))
    return parts + (0,) * (4 - len(parts))


def non_major_constraints(versions):
    constraints = []
    for name, version in sorted(versions.items()):
        major = numeric_version(version)[0]
        constraints.extend(["--with", f"{name}:>={version},<{major + 1}.0.0"])
    return constraints


def check_non_major(before, after):
    for name in sorted(before.keys() & after.keys()):
        if before[name] == after[name]:
            continue
        old = numeric_version(before[name])
        new = numeric_version(after[name])
        require(
            old[0] == new[0] and new >= old,
            f"Automatic PHP update cannot change {name} from "
            f"{before[name]} to {after[name]} (major upgrade or downgrade)",
        )


def check_automated_update(base_manifest, base_lock, manifest, lock, now):
    before = locked_packages(base_lock)
    old_requirements = base_manifest["require"] | base_manifest.get("require-dev", {})
    new_requirements = manifest["require"] | manifest.get("require-dev", {})
    php_changed = old_requirements["php"] != new_requirements["php"]
    for name, package in sorted(locked_packages(lock).items()):
        previous = before.get(name)
        version = package["version"]
        if previous and previous["version"] == version:
            continue
        if previous:
            old = numeric_version(previous["version"])
            new = numeric_version(version)
            require(new >= old, f"Renovate: downgrade of {name}")
            explicit_major = (
                not php_changed
                and name in old_requirements
                and name in new_requirements
                and old_requirements[name] != new_requirements[name]
            )
            require(
                old[0] == new[0] or explicit_major,
                f"Renovate: incidental major upgrade of {name}; review manually",
            )
        published = package.get("published-time")
        require(published, f"Renovate: no verified publication time for {name}")
        released = datetime.fromisoformat(published.replace("Z", "+00:00"))
        require(
            released <= now - timedelta(days=7),
            f"Renovate: release cooldown has not elapsed for {name}",
        )


def check_ci_update(root):
    if (
        os.environ.get("GITHUB_ACTIONS") != "true"
        or os.environ.get("GITHUB_EVENT_NAME") != "pull_request"
    ):
        return
    payload = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())
    if not payload["pull_request"]["head"]["ref"].startswith("renovate/"):
        return
    sha = payload["pull_request"]["base"]["sha"]
    require(re.fullmatch(r"[0-9a-f]{40}", sha), "Invalid pull request base SHA")

    def baseline(path):
        return json.loads(
            subprocess.check_output(
                ["git", "show", "--no-ext-diff", "--no-textconv", f"{sha}:{path}"],
                cwd=root,
            )
        )

    check_automated_update(
        baseline("src/composer.json"),
        baseline("src/composer.lock"),
        json.loads((root / "src/composer.json").read_text()),
        json.loads((root / "src/composer.lock").read_text()),
        datetime.now(UTC),
    )


def update_lock(src, original_lock):
    lock = src / "composer.lock"
    versions = locked_versions(json.loads(original_lock))
    command = [
        "composer",
        "update",
        "--no-install",
        "--no-scripts",
        "--no-plugins",
        "--no-interaction",
        "--no-progress",
        "--ignore-platform-req=ext-*",
        "--ignore-platform-req=lib-*",
    ]
    try:
        subprocess.run([*command, "--lock"], cwd=src, check=True)
    except subprocess.CalledProcessError as error:
        # Composer exit code 2 denotes dependency resolution failure.
        # Do not retry unrelated tool, network or configuration errors.
        if error.returncode != 2:
            raise
        lock.write_bytes(original_lock)
        print(
            "PHP lock-only resolution failed; retrying with non-major changes",
            file=sys.stderr,
        )
        subprocess.run(
            [*command, "--minimal-changes", *non_major_constraints(versions)],
            cwd=src,
            check=True,
        )
        check_non_major(versions, locked_versions(json.loads(lock.read_bytes())))
    else:
        require(
            versions == locked_versions(json.loads(lock.read_bytes())),
            "Composer lock-only update unexpectedly changed package versions",
        )


def sync(root):
    """Run only in Renovate's isolated toolchain with the selected PHP version."""
    version = image_version(root)
    src = root / "src"
    manifest = src / "composer.json"
    lock = src / "composer.lock"
    original_manifest = manifest.read_text()
    original_lock = lock.read_bytes()
    data = json.loads(original_manifest)
    if data["require"]["php"] == version:
        check(root)
        return version

    # Containerbase installs and activates the exact runtime in this bot container.
    # Never run project scripts or Composer plugins with Renovate credentials.
    subprocess.run(["install-tool", "php", version], check=True)
    actual = subprocess.check_output(
        ["php", "-r", "echo PHP_VERSION;"], text=True
    ).strip()
    require(actual == version, "Renovate PHP runtime does not match the image")
    subprocess.run(["install-tool", "composer"], check=True)
    data["require"]["php"] = version
    try:
        expected = json.dumps(data, indent=4, ensure_ascii=False) + "\n"
        manifest.write_text(expected)
        update_lock(src, original_lock)
        require(
            manifest.read_text() == expected,
            "Composer unexpectedly modified manifest constraints",
        )
        check(root)
        subprocess.run(
            [
                "composer",
                "validate",
                "--strict",
                "--no-check-all",
                "--check-lock",
                "--no-check-publish",
                "--no-plugins",
                "--no-scripts",
            ],
            cwd=src,
            check=True,
        )
    except Exception:
        manifest.write_text(original_manifest)
        lock.write_bytes(original_lock)
        raise
    return version


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["--sync"]:
            print(sync(Path.cwd()))
        elif not sys.argv[1:]:
            root = Path(__file__).resolve().parents[2]
            print(check(root))
            check_ci_update(root)
        else:
            raise ValueError("Usage: php_version.py [--sync]")
    except (
        OSError,
        ValueError,
        KeyError,
        TypeError,
        ElementTree.ParseError,
        subprocess.CalledProcessError,
    ) as error:
        print(f"PHP alignment: {error}", file=sys.stderr)
        sys.exit(1)
