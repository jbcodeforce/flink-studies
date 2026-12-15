---
name: check-layout
description: Check a Study, End-to-end demo or Group folder against the repository layout and fix what it reports. Use after creating or editing anything under code/flink-sql/, e2e-demos/ or other Study folders, and before calling that work done.
---

# Check layout

1. Run `uv run --project tools tools/demo_mgr_cli.py check <folder>` from the repository root.
2. Fix every `[ERROR]` line; judge each `[WARNING]`. The rules behind each message are in AGENTS.md ("Study and demo layout").
3. Rerun until the command exits 0, then report the final summary line.

Renaming a retired folder (`cc`, `cccloud`, `oss`): `git mv` it to the name in the message, then fix references to the old path with `grep -rn "<old>/" <folder>`.
