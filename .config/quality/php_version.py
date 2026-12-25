"""Check that every PHP consumer uses the same exact runtime version."""

import json
import re
import subprocess
import sys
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


def locked_versions(lock):
    return {
        package["name"]: package["version"]
        for group in ("packages", "packages-dev")
        for package in lock[group]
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
        manifest.write_text(json.dumps(data, indent=4, ensure_ascii=False) + "\n")
        update_lock(src, original_lock)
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
            print(check(Path(__file__).resolve().parents[2]))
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
