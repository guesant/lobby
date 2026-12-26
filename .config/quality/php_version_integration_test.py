"""Exercise the actual Composer solver with local synthetic metapackages."""

import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from php_version import check, locked_versions, update_lock

ROOT = Path(__file__).resolve().parents[2]


class ComposerResolutionTest(unittest.TestCase):
    def test_progressive_resolution(self):
        runtime = check(ROOT)
        execute = subprocess.run

        def run(command, *, cwd, check):
            self.assertEqual(command[0], "composer")
            return execute(
                [
                    "bash",
                    "-c",
                    '. .config/container/php.sh; cd "$1" || exit; shift; run_composer "$@"',
                    "composer-fixture",
                    str(cwd),
                    *command[1:],
                ],
                cwd=ROOT,
                check=check,
            )

        def package(version, php):
            return {
                "name": "fixture/library",
                "version": version,
                "type": "metapackage",
                "require": {"php": php},
            }

        for compatible_minor in (True, False):
            with (
                self.subTest(compatible_minor=compatible_minor),
                tempfile.TemporaryDirectory(prefix="composer-resolution-") as temp,
            ):
                src = Path(temp)
                manifest = src / "composer.json"
                lock = src / "composer.lock"
                versions = [package("1.0.0", "7.4.0"), package("2.0.0", runtime)]
                if compatible_minor:
                    versions.append(package("1.1.0", runtime))
                data = {
                    "name": "fixture/project",
                    "require": {"php": "7.4.0", "fixture/library": "^1 || ^2"},
                    "config": {"platform": {"php": "7.4.0"}},
                    "repositories": [
                        {"type": "package", "package": versions},
                        {"packagist.org": False},
                    ],
                }
                manifest.write_text(json.dumps(data))
                run(
                    [
                        "composer",
                        "update",
                        "--no-install",
                        "--no-plugins",
                        "--no-scripts",
                        "--no-interaction",
                    ],
                    cwd=src,
                    check=True,
                )
                original = lock.read_bytes()
                self.assertEqual(
                    locked_versions(json.loads(original)), {"fixture/library": "1.0.0"}
                )
                data["require"]["php"] = runtime
                del data["config"]
                manifest.write_text(json.dumps(data))
                with patch("php_version.subprocess.run", side_effect=run):
                    if compatible_minor:
                        update_lock(src, original)
                        self.assertEqual(
                            locked_versions(json.loads(lock.read_text())),
                            {"fixture/library": "1.1.0"},
                        )
                    else:
                        with self.assertRaises(subprocess.CalledProcessError):
                            update_lock(src, original)


if __name__ == "__main__":
    unittest.main()
