"""Regression tests for strict PHP version alignment."""

import json
import shutil
import subprocess
import tempfile
import unittest
from datetime import UTC, datetime
from pathlib import Path
from unittest.mock import patch

from php_version import (
    check,
    check_automated_update,
    check_non_major,
    non_major_constraints,
    sync,
)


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
        updates = [
            call.args[0]
            for call in execute.call_args_list
            if call.args[0][:2] == ["composer", "update"]
        ]
        self.assertEqual(len(updates), 1)
        self.assertIn("--lock", updates[0])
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

    def test_sync_retries_with_non_major_constraints(self):
        version = self.change_image_version()
        lock = self.root / "src/composer.lock"
        original = json.loads(lock.read_text())
        package = original["packages"][0]
        name = package["name"]
        old = package["version"]
        major = int(old.lstrip("v").split(".")[0])
        new = f"{major}.999.999"
        updates = []

        def run(command, **kwargs):
            if command[:2] != ["composer", "update"]:
                return
            updates.append(command)
            if "--lock" in command:
                lock.write_text("invalid")
                raise subprocess.CalledProcessError(2, command)
            self.assertEqual(json.loads(lock.read_text()), original)
            self.assertIn("--minimal-changes", command)
            self.assertIn(f"{name}:>={old},<{major + 1}.0.0", command)
            self.assertNotIn("--ignore-platform-req=php", command)
            self.assertNotIn("--ignore-platform-reqs", command)

            def mutate(data):
                data["platform"]["php"] = version
                data["packages"][0]["version"] = new

            self.change_json("src/composer.lock", mutate)

        with (
            patch("php_version.subprocess.run", side_effect=run),
            patch("php_version.subprocess.check_output", return_value=version),
        ):
            self.assertEqual(sync(self.root), version)
        self.assertEqual(len(updates), 2)
        self.assertEqual(json.loads(lock.read_text())["packages"][0]["version"], new)

    def test_sync_does_not_retry_unrelated_failure(self):
        version = self.change_image_version()

        def run(command, **kwargs):
            if command[:2] == ["composer", "update"]:
                raise subprocess.CalledProcessError(1, command)

        with (
            patch("php_version.subprocess.run", side_effect=run) as execute,
            patch("php_version.subprocess.check_output", return_value=version),
            self.assertRaises(subprocess.CalledProcessError),
        ):
            sync(self.root)
        updates = [
            call.args[0]
            for call in execute.call_args_list
            if call.args[0][:2] == ["composer", "update"]
        ]
        self.assertEqual(len(updates), 1)

    def test_non_major_constraints(self):
        self.assertEqual(
            non_major_constraints({"vendor/a": "v1.2.3", "vendor/b": "0.9.1"}),
            [
                "--with",
                "vendor/a:>=v1.2.3,<2.0.0",
                "--with",
                "vendor/b:>=0.9.1,<1.0.0",
            ],
        )

    def test_non_major_rejects_major_and_downgrade(self):
        before = {"vendor/a": "v1.2.3"}
        check_non_major(before, {"vendor/a": "v1.3.0"})
        check_non_major(before, {"vendor/a": "v1.2.4"})
        for version in ("2.0.0", "1.2.2"):
            with self.subTest(version=version):
                with self.assertRaisesRegex(ValueError, "major upgrade or downgrade"):
                    check_non_major(before, {"vendor/a": version})

    def test_non_major_rejects_unknown_versions(self):
        with self.assertRaisesRegex(ValueError, "Cannot determine major"):
            non_major_constraints({"vendor/a": "dev-main"})

    def test_automated_update_policy(self):
        now = datetime(2026, 12, 25, tzinfo=UTC)
        manifest = {"require": {"php": "8.4.29", "vendor/a": "^1.0"}}

        def lock(version, published="2026-12-01T00:00:00+00:00"):
            return {
                "packages": [
                    {
                        "name": "vendor/a",
                        "version": version,
                        "published-time": published,
                    }
                ],
                "packages-dev": [],
            }

        before = lock("1.0.0")
        check_automated_update(manifest, before, manifest, lock("1.1.0"), now)
        for version, published, message in (
            ("2.0.0", "2026-12-01T00:00:00+00:00", "incidental major"),
            ("0.9.0", "2026-12-01T00:00:00+00:00", "downgrade"),
            ("1.1.0", None, "no verified publication"),
            ("1.1.0", "2026-12-24T00:00:00+00:00", "cooldown"),
        ):
            with self.subTest(version=version, published=published):
                with self.assertRaisesRegex(ValueError, message):
                    check_automated_update(
                        manifest, before, manifest, lock(version, published), now
                    )
        updated = {"require": {"php": "8.4.29", "vendor/a": "^2.0"}}
        check_automated_update(manifest, before, updated, lock("2.0.0"), now)
        updated["require"]["php"] = "8.5.0"
        with self.assertRaisesRegex(ValueError, "incidental major"):
            check_automated_update(manifest, before, updated, lock("2.0.0"), now)

    def test_platform_ignore_policy(self):
        self.change_json(
            ".github/renovate.json",
            lambda data: data["composer"].update(composerIgnorePlatformReqs=["php"]),
        )
        with self.assertRaisesRegex(ValueError, "only extension"):
            check(self.root)


if __name__ == "__main__":
    unittest.main()
