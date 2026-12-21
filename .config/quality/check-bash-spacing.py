"""Check blank lines around Bash statements and layout of multiline options."""

import argparse
import json
import subprocess
import sys
from pathlib import Path


def heredoc_ends(node):
    if isinstance(node, list):
        for child in node:
            yield from heredoc_ends(child)
    elif isinstance(node, dict):
        for key, child in node.items():
            if key == "Hdoc" and child:
                yield child["End"]
            else:
                yield from heredoc_ends(child)


def statement_end(statement):
    # A pipeline's end position can precede a heredoc on its left side.
    return max(
        (statement["End"], *heredoc_ends(statement)), key=lambda pos: pos["Offset"]
    )


def line_spans(statements):
    start = end = None
    last_line = None
    for statement in statements:
        next_start = statement["Pos"]
        if end and last_line != next_start["Line"]:
            yield start, end
            start = end = None

        if start is None:
            start = next_start

        next_end = statement_end(statement)
        if end is None or end["Offset"] < next_end["Offset"]:
            end = next_end

        last_line = statement["End"]["Line"]

    if end:
        yield start, end


def statement_spans(node):
    if isinstance(node, list):
        for child in node:
            yield from statement_spans(child)
    elif isinstance(node, dict):
        for key, child in node.items():
            if key in {"Stmts", "Cond", "Then", "Do"} and isinstance(child, list):
                yield from line_spans(child)

            # A compact case arm is one command line, including its delimiters.
            if key == "Items" and node.get("Type") == "CaseClause":
                for arm in child:
                    if arm.get("Stmts") and arm["Pos"]["Line"] == arm["End"]["Line"]:
                        yield arm["Pos"], statement_end(arm)

            if key != "Hdoc":
                yield from statement_spans(child)


def missing_separators(tree, lines):
    missing = {}

    for start, end in statement_spans(tree):
        first = start["Line"] - 1
        last = end["Line"] - 1
        before = lines[first][: start["Col"] - 1].strip()
        after = lines[last][end["Col"] - 1 :].strip()
        if before or (after and not after.startswith(b"#")):
            continue

        # Keep comments and ShellCheck directives attached to their command.
        while first > 0:
            previous = lines[first - 1].lstrip()
            if not previous.startswith(b"#") or previous.startswith(b"#!"):
                break

            first -= 1

        location = f"{start['Line']}:{start['Col']}"
        if first > 0 and lines[first - 1].strip():
            missing.setdefault(
                first, f"{location}: expected a blank line before the command"
            )

        if last + 1 < len(lines) and lines[last + 1].strip():
            missing.setdefault(
                last + 1, f"{location}: expected a blank line after the command"
            )

    return missing


def command_calls(node):
    if isinstance(node, list):
        for child in node:
            yield from command_calls(child)
    elif isinstance(node, dict):
        if node.get("Type") == "CallExpr":
            yield node

        for key, child in node.items():
            if key != "Hdoc":
                yield from command_calls(child)


def crowded_options(tree, source):
    lines = source.splitlines(keepends=True)
    for call in command_calls(tree):
        args = call.get("Args", [])
        if not args or args[0]["Pos"]["Line"] == args[-1]["Pos"]["Line"]:
            continue

        header = lines[call["Pos"]["Line"] - 1]
        indent = header[: len(header) - len(header.lstrip(b" \t"))] + b"  "
        for previous, argument in zip(args, args[1:], strict=False):
            part = argument["Parts"][0]
            if part.get("Type") != "Lit" or not part["Value"].startswith("--"):
                continue

            if part["Value"] == "--" and len(argument["Parts"]) == 1:
                break

            start = argument["Pos"]
            end = previous["End"]
            gap = source[end["Offset"] : start["Offset"]]
            if start["Line"] == end["Line"] and gap and not gap.strip(b" \t"):
                yield end["Offset"], start, indent


def parse(path, source):
    parsed = subprocess.run(
        ["shfmt", "--to-json", "--filename", str(path)],
        input=source,
        stdout=subprocess.PIPE,
        check=False,
    )
    return json.loads(parsed.stdout) if parsed.returncode == 0 else None


def check(path, fix):
    source = path.read_bytes()
    tree = parse(path, source)
    if tree is None:
        return False

    options = list(crowded_options(tree, source))
    if fix and options:
        newline = (
            b"\r\n" if source.splitlines(keepends=True)[0].endswith(b"\r\n") else b"\n"
        )
        for offset, start, indent in sorted(
            options, key=lambda option: option[0], reverse=True
        ):
            source = (
                source[:offset]
                + b" "
                + bytes([92])
                + newline
                + indent
                + source[start["Offset"] :]
            )

        tree = parse(path, source)
        if tree is None:
            return False

    for _, start, _ in options if not fix else ():
        print(
            f"{path}:{start['Line']}:{start['Col']}: put the long option on its own continuation line",
            file=sys.stderr,
        )

    lines = source.splitlines(keepends=True)
    missing = missing_separators(tree, lines)
    if fix and (missing or options):
        newline = b"\r\n" if lines[0].endswith(b"\r\n") else b"\n"
        path.write_bytes(
            b"".join(
                (newline if index in missing else b"") + line
                for index, line in enumerate(lines)
            )
        )
    elif missing:
        for index in sorted(missing):
            print(f"{path}:{missing[index]}", file=sys.stderr)

        return False

    return fix or not options


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fix", action="store_true")
    parser.add_argument("files", nargs="+", type=Path)
    args = parser.parse_args()
    results = [check(path, args.fix) for path in args.files]
    return int(not all(results))


if __name__ == "__main__":
    sys.exit(main())
