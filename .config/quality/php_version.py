"""Check that every PHP consumer uses the same exact runtime version."""

import json
import re
import sys
from pathlib import Path
from xml.etree import ElementTree

IMAGE = re.compile(
    r"dunglas/frankenphp:1-php(\d+\.\d+\.\d+)-bookworm@sha256:[a-f0-9]{64}"
)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def check(root):
    src = root / "src"
    manifest = json.loads((src / "composer.json").read_text())
    lock = json.loads((src / "composer.lock").read_text())
    renovate = json.loads((root / ".github/renovate.json").read_text())
    containerfile = (src / "container/Containerfile").read_text()
    rector = (src / "rector.php").read_text()
    psalm = ElementTree.parse(src / "psalm.xml").getroot()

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


if __name__ == "__main__":
    try:
        print(check(Path(__file__).resolve().parents[2]))
    except (OSError, ValueError, KeyError, TypeError, ElementTree.ParseError) as error:
        print(f"PHP alignment: {error}", file=sys.stderr)
        sys.exit(1)
