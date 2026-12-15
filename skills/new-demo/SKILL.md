---
name: new-demo
description: Create a new End-to-end demo under e2e-demos/ with the standard layout. Use when adding a customer-facing, multi-component demonstration that solves a business problem.
---

# New End-to-end demo

1. Ask the user for the business problem, the Flavors to support (`oss-flink`, `cp-flink`, `cc-flink`) and the demo name.
2. Generate the Skeleton: `uv run --project tools tools/demo_mgr_cli.py new demo e2e-demos/<name> --flavor <flavor> [--flavor ...]`. `cc-flink` gets `IaC/` for Terraform.
3. Add the demo to the index in `e2e-demos/README.md`.
4. For generated pipeline content (producers, SQL, agent code), follow `skills/jump-start-demo`.
5. Replace every `TODO` in the generated READMEs, then run `check-layout`. Done when it exits 0 and no `TODO` remains.
