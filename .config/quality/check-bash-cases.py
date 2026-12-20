"""Require a single pattern and one function call in each shell case arm."""

import json
import subprocess
import sys
from pathlib import Path


def nodes(value):
    if isinstance(value, dict):
        yield value
        for child in value.values():
            yield from nodes(child)
    elif isinstance(value, list):
        for child in value:
            yield from nodes(child)


def calls_function(arm, functions):
    statements = arm.get("Stmts", [])
    if len(statements) != 1:
        return False
    statement = statements[0]
    if any(
        statement.get(key) for key in ("Negated", "Background", "Coprocess", "Redirs")
    ):
        return False
    command = statement.get("Cmd", {})
    if command.get("Type") != "CallExpr" or command.get("Assigns"):
        return False
    args = command.get("Args", [])
    if not args:
        return False
    name = args[0]["Parts"]
    return (
        len(name) == 1
        and name[0].get("Type") == "Lit"
        and name[0]["Value"] in functions
        and not any(
            node.get("Type") in {"CmdSubst", "ProcSubst", "ArithmExp"}
            for node in nodes(args[1:])
        )
    )


def check(path):
    with path.open("rb") as source:
        parsed = subprocess.run(
            ["shfmt", "--to-json", "--filename", str(path)],
            stdin=source,
            stdout=subprocess.PIPE,
            check=False,
        )
    if parsed.returncode != 0:
        return False

    tree = list(nodes(json.loads(parsed.stdout)))
    functions = {
        node["Name"]["Value"] for node in tree if node.get("Type") == "FuncDecl"
    }
    passed = True
    for clause in tree:
        if clause.get("Type") != "CaseClause":
            continue
        for arm in clause.get("Items", []):
            position = arm["Pos"]
            location = f"{path}:{position['Line']}:{position['Col']}"
            if len(arm["Patterns"]) != 1:
                print(
                    f"{location}: case arm must have exactly one pattern",
                    file=sys.stderr,
                )
                passed = False
            if not calls_function(arm, functions):
                print(
                    f"{location}: case arm must only call one function defined in this file",
                    file=sys.stderr,
                )
                passed = False
    return passed


if __name__ == "__main__":
    failures = sum(not check(Path(name)) for name in sys.argv[1:])
    sys.exit(int(failures > 0))
