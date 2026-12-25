"""Regression tests for strict PHP version alignment."""

import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from php_version import check, sync


class PhpVersionTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        source = Path(__file__).resolve().parents[2]
        for relative in (
            "src/composer.json",
            "src/composer.lock",
            "src/container/Containerfile",
            "src/rector.php",
            "src/psalm.xml",
            ".github/renovate.json",
        ):
            target = self.root / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source / relative, target)

    def change_json(self, relative, mutate):
        path = self.root / relative
        content = json.loads(path.read_text())
        mutate(content)
        path.write_text(json.dumps(content))

    def test_aligned(self):
        self.assertRegex(check(self.root), r"^\d+\.\d+\.\d+$")

    def test_different_patch(self):
        self.change_json(
            "src/composer.json", lambda data: data["require"].update(php="0.0.0")
        )
        with self.assertRaisesRegex(ValueError, "composer.json: PHP mismatch"):
            check(self.root)

    def test_range(self):
        version = check(self.root)
        self.change_json(
            "src/composer.json",
            lambda data: data["require"].update(php=f"^{version}"),
        )
        with self.assertRaisesRegex(ValueError, "composer.json: PHP mismatch"):
            check(self.root)

    def test_stale_lock(self):
        self.change_json(
            "src/composer.lock", lambda data: data["platform"].update(php="0.0.0")
        )
        with self.assertRaisesRegex(ValueError, "composer.lock: PHP mismatch"):
            check(self.root)

    def test_simulated_platform(self):
        self.change_json(
            "src/composer.json",
            lambda data: data.setdefault("config", {}).update(
                platform={"php": "0.0.0"}
            ),
        )
        with self.assertRaisesRegex(ValueError, "simulated PHP"):
            check(self.root)

    def test_independent_renovate_constraint(self):
        self.change_json(
            ".github/renovate.json",
            lambda data: data["composer"].update(constraints={"php": "0.0.0"}),
        )
        with self.assertRaisesRegex(ValueError, "Renovate:"):
            check(self.root)

    def test_independent_runtime_stage(self):
        path = self.root / "src/container/Containerfile"
        path.write_text(
            path.read_text().replace("FROM base AS prod", "FROM php:8 AS prod")
        )
        with self.assertRaisesRegex(ValueError, "shared base"):
            check(self.root)


    def change_image_version(self):
        version = check(self.root)
        path = self.root / "src/container/Containerfile"
        replacement = "99.0.0"
        path.write_text(
            path.read_text().replace(f"1-php{version}-", f"1-php{replacement}-")
        )
        return replacement

    def test_sync_updates_manifest_and_lock(self):
        version = self.change_image_version()

        def run(command, **kwargs):
            if command[:2] == ["composer", "update"]:
                self.change_json(
                    "src/composer.lock",
                    lambda data: data["platform"].update(php=version),
                )

        with (
            patch("php_version.subprocess.run", side_effect=run) as execute,
            patch("php_version.subprocess.check_output", return_value=version),
        ):
            self.assertEqual(sync(self.root), version)
        execute.assert_any_call(["install-tool", "php", version], check=True)
        self.assertEqual(check(self.root), version)

    def test_sync_rolls_back_on_composer_failure(self):
        version = self.change_image_version()
        manifest = self.root / "src/composer.json"
        lock = self.root / "src/composer.lock"
        before = (manifest.read_bytes(), lock.read_bytes())

        def run(command, **kwargs):
            if command[:2] == ["composer", "update"]:
                lock.write_text("invalid")
                raise subprocess.CalledProcessError(2, command)

        with (
            patch("php_version.subprocess.run", side_effect=run),
            patch("php_version.subprocess.check_output", return_value=version),
            self.assertRaises(subprocess.CalledProcessError),
        ):
            sync(self.root)
        self.assertEqual((manifest.read_bytes(), lock.read_bytes()), before)

    def test_sync_rejects_wrong_runtime(self):
        self.change_image_version()
        with (
            patch("php_version.subprocess.run"),
            patch("php_version.subprocess.check_output", return_value="0.0.0"),
            self.assertRaisesRegex(ValueError, "runtime does not match"),
        ):
            sync(self.root)


if __name__ == "__main__":
    unittest.main()
