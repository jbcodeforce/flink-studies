#!/usr/bin/env python3
"""Compare the Iceberg aggregate (validate.sql output) with the producer ledger.

Usage: check_ledger.py <validate.out> <ledger.json>. Exit 0 when totals and per-partition
last offsets match exactly (no loss, no double count), 1 otherwise.
"""
import json
import sys

rows = []
for line in open(sys.argv[1]):
    cells = [c.strip() for c in line.strip().strip("|").split("|")]
    if line.startswith("|") and cells[0] in ("TOTAL", "OFFSET"):
        rows.append(cells)

ledger = json.load(open(sys.argv[2]))
table_total = next((int(r[1]) for r in rows if r[0] == "TOTAL" and r[1] != "<NULL>"), 0)
table_keys = next((int(r[2]) for r in rows if r[0] == "TOTAL"), 0)
table_offsets = {r[1]: int(r[2]) for r in rows if r[0] == "OFFSET"}
ledger_offsets = {str(p): o for p, o in ledger["last_offsets"].items()}

ok = table_total == ledger["total_usage"] and table_offsets == ledger_offsets
print(f"producer ledger : events={ledger['events']} total_usage={ledger['total_usage']} last_offsets={ledger_offsets}")
print(f"iceberg table   : keys={table_keys} total_usage={table_total} last_offsets={table_offsets}")
print("MATCH" if ok else "MISMATCH")
sys.exit(0 if ok else 1)
