# SPDX-FileCopyrightText: 2026 Gabriel R. Antunes
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check repository metadata and format its editable text."""

import hashlib
import re
import subprocess
import sys
from pathlib import Path

GPL_DIGEST = "3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986"
LICENSE_DIGESTS = {
    "LICENSE": GPL_DIGEST,
    "LICENSES/GPL-3.0-or-later.txt": GPL_DIGEST,
    ".config/license/gpl-header.txt": "034ff61289fb78751739985457febfa133d9ce4347ba2223b3009a755e1ffb36",
}
METADATA = (".editorconfig", ".gitignore", ".github/CODEOWNERS")
IGNORE_CASES = {
    ".build/metadata-check": True,
    ".cache/metadata-check": True,
    ".local/metadata-check": True,
    ".env": True,
    ".env.local": True,
    ".env.example": False,
}
OWNER = re.compile(r"@[^/\s@]+(?:/[^/\s@]+)?|[^@\s]+@[^@\s]+")


def editorconfig_line(line):
    stripped = line.strip()
    if not stripped or stripped.startswith(("#", ";")):
        return line.rstrip()
    if stripped.startswith("[") and stripped.endswith("]") and len(stripped) > 2:
        return stripped
    key, separator, value = stripped.partition("=")
    if not separator or not re.fullmatch(r"[\w.-]+", key.strip()) or not value.strip():
        raise ValueError("expected a section or key = value")
    return f"{key.strip()} = {value.strip()}"


def codeowners_line(line):
    stripped = line.strip()
    if not stripped or stripped.startswith("#"):
        return line.rstrip()
    assignment, separator, comment = stripped.partition("#")
    fields = re.split(r"(?<!\\)[ \t]+", assignment.rstrip())
    if not fields[0] or fields[0].startswith("!") or "\\#" in stripped:
        raise ValueError("expected a supported CODEOWNERS pattern")
    if any(not OWNER.fullmatch(owner) for owner in fields[1:]):
        raise ValueError("expected a GitHub owner or email address")
    return " ".join(fields) + (f" # {comment.strip()}" if separator else "")


def normalized_metadata(path, text):
    formatter = {
        ".editorconfig": editorconfig_line,
        ".github/CODEOWNERS": codeowners_line,
        # Preserve pattern whitespace, including escaped trailing spaces.
        ".gitignore": lambda line: line.rstrip() if line.startswith("#") else line,
    }[path]
    lines = []
    for number, line in enumerate(text.split("\n"), 1):
        try:
            lines.append(formatter(line))
        except ValueError as error:
            raise ValueError(f"{path}:{number}: {error}") from error
    return "\n".join(lines)


def check_metadata():
    failed = False
    for name, expected in LICENSE_DIGESTS.items():
        path = Path(name)
        if (
            not path.is_file()
            or hashlib.sha256(path.read_bytes()).hexdigest() != expected
        ):
            print(f"{name}: license text differs from the approved copy")
            failed = True
    for name, ignored in IGNORE_CASES.items():
        result = subprocess.run(
            ["git", "check-ignore", "--no-index", "--quiet", "--", name], check=False
        )
        if result.returncode != (0 if ignored else 1):
            print(
                f".gitignore: expected {name} to be {'ignored' if ignored else 'included'}"
            )
            failed = True
    return failed


def main():
    mode = sys.argv[1]
    failed = False
    for name in METADATA:
        path = Path(name)
        if not path.is_file():
            if mode == "lint":
                print(f"{name}: missing metadata file")
                failed = True
            continue
        if path.is_symlink() or path.resolve() != Path.cwd() / path:
            print(f"{name}: metadata must be inside the checkout")
            failed = True
            continue
        text = path.read_text(encoding="utf-8")
        try:
            formatted = normalized_metadata(name, text)
        except ValueError as error:
            print(error)
            failed = True
            continue
        if mode == "fix" and formatted != text:
            path.write_text(formatted, encoding="utf-8")
        elif mode == "check" and formatted != text:
            print(f"{name}: run ./tatu tasks code format fix")
            failed = True
    if mode == "lint":
        failed = check_metadata() or failed
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
