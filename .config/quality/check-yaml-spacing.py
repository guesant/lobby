# /// script
# requires-python = ">=3.13"
# dependencies = ["PyYAML==6.0.5"]
# ///
"""Require blank lines around properties in YAML block mappings."""

import argparse
import difflib
import subprocess
import sys
from pathlib import Path

import yaml
from yaml.tokens import (
    BlockEndToken,
    BlockMappingStartToken,
    BlockSequenceStartToken,
    FlowMappingEndToken,
    FlowMappingStartToken,
    FlowSequenceEndToken,
    FlowSequenceStartToken,
    KeyToken,
    ScalarToken,
)


def missing_separators(source, lines):
    mappings = []
    missing = {}
    preserved_scalar_ends = set()

    def require_separator(mark):
        index = mark.line
        while index > 0 and lines[index - 1].lstrip().startswith("#"):
            index -= 1

        if (
            index > 0
            and lines[index - 1].strip()
            and index not in preserved_scalar_ends
        ):
            missing[index] = mark

    for token in yaml.scan(source):
        match token:
            case BlockMappingStartToken():
                mappings.append(True)
            case (
                BlockSequenceStartToken()
                | FlowMappingStartToken()
                | FlowSequenceStartToken()
            ):
                mappings.append(False)
            case BlockEndToken() | FlowMappingEndToken() | FlowSequenceEndToken():
                if mappings and mappings.pop() and token.start_mark.index < len(source):
                    require_separator(token.start_mark)
            case ScalarToken(style="|" | ">"):
                # An extra blank line at the end of a keep-chomp scalar changes its value.
                header = lines[token.start_mark.line][token.start_mark.column :]
                if "+" in header.partition("#")[0]:
                    preserved_scalar_ends.add(token.end_mark.line)
            case KeyToken() if mappings and mappings[-1]:
                require_separator(token.start_mark)

    return missing


def add_separators(lines, missing):
    newline = "\r\n" if lines and lines[0].endswith("\r\n") else "\n"
    return "".join(
        (newline if index in missing else "") + line for index, line in enumerate(lines)
    )


def check(path, args):
    with path.open(encoding="utf-8", newline="") as file:
        original = file.read()

    source = original
    if args.format:
        prettier = subprocess.run(
            ["prettier", "--stdin-filepath", str(path)],
            input=source,
            text=True,
            encoding="utf-8",
            stdout=subprocess.PIPE,
            check=False,
        )
        if prettier.returncode:
            return False

        source = prettier.stdout

    lines = source.splitlines(keepends=True)
    try:
        missing = missing_separators(source, lines)
    except yaml.YAMLError as error:
        print(f"{path}: {error}", file=sys.stderr)
        return False

    if args.fix or args.format:
        formatted = add_separators(lines, missing)
        if formatted == original:
            return True

        if args.fix:
            with path.open("w", encoding="utf-8", newline="") as file:
                file.write(formatted)

            return True

        sys.stdout.writelines(
            difflib.unified_diff(
                original.splitlines(keepends=True),
                formatted.splitlines(keepends=True),
                fromfile=str(path),
                tofile=f"{path} (formatted)",
            )
        )
        return False

    for mark in missing.values():
        print(
            f"{path}:{mark.line + 1}:{mark.column + 1}: "
            "expected a blank line between YAML properties",
            file=sys.stderr,
        )

    return not missing


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fix", action="store_true")
    parser.add_argument(
        "--format",
        action="store_true",
        help="Run Prettier before applying YAML spacing.",
    )
    parser.add_argument("files", nargs="+", type=Path)
    args = parser.parse_args()
    results = [check(path, args) for path in args.files]
    return int(not all(results))


if __name__ == "__main__":
    sys.exit(main())
