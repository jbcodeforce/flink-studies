#!/usr/bin/env python3
"""Render ${NAME} placeholders from the environment: render.py <outdir> <name>... (reads <name>.sql)."""
import os
import re
import sys
from pathlib import Path

out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
for name in sys.argv[2:]:
    text = Path(f"{name}.sql").read_text()
    text = re.sub(r"\$\{(\w+)\}", lambda m: os.environ.get(m.group(1), m.group(0)), text)
    (out / f"{name}.sql").write_text(text)
