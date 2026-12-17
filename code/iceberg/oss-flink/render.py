#!/usr/bin/env python3
"""Fill ${NAME} placeholders of the SQL files into an output folder.

Usage: render.py <out-dir> <name> [<name> ...]   (reads <name>.sql from the current folder)
Values come, later wins: .env, <out-dir>/endpoints.env, <out-dir>/flink_svc.env, the process environment.
"""
import os
import re
import sys
from pathlib import Path


def read_env(path: Path) -> dict:
    values = {}
    if path.is_file():
        for line in path.read_text().splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                key, value = line.split("=", 1)
                values[key.strip()] = value.strip()
    return values


def main() -> int:
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    values = {}
    for source in (Path(".env"), out / "endpoints.env", out / "flink_svc.env"):
        values.update(read_env(source))
    values.update({k: v for k, v in os.environ.items() if k.isupper()})
    missing = set()

    def sub(match):
        name = match.group(1)
        if name not in values:
            missing.add(name)
            return match.group(0)
        return values[name]

    for name in sys.argv[2:]:
        text = Path(f"{name}.sql").read_text()
        (out / f"{name}.sql").parent.mkdir(parents=True, exist_ok=True)
        (out / f"{name}.sql").write_text(re.sub(r"\$\{([A-Z0-9_]+)\}", sub, text))
    if missing:
        print(f"unset placeholders: {', '.join(sorted(missing))}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
