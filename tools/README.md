# A set of tools for managing content in this project

## Project manager CLI (`demo_mgr_cli.py`)

Create and check Studies and End-to-end demos against the repository layout rules (`flink_layout.py`).

```sh
# Create a new Study skeleton
uv run demo_mgr_cli.py new study code/flink-sql/17-topic --flavor cc-flink --flavor oss-flink

# Create a new End-to-end demo skeleton
uv run demo_mgr_cli.py new demo e2e-demos/my-demo --flavor cc-flink

# Check layout compliance
uv run demo_mgr_cli.py check code/flink-sql/14-rehydration
```

## Jump Start Demo CLI and Agent (`jump_start/`)

Scaffold foundational code for new Flink e2e demos with domain-specific DDL SQL, DML pipelines, deploy manifests, local Docker Compose stacks, and Python producers.

```sh
# Initialize a new e2e demo
uv run jump-start init \
  --name order-tracking \
  --domain retail \
  --targets cc-flink,oss-flink \
  --topics orders,inventory-updates \
  --output ../e2e-demos/order-tracking

# Validate demo structure
uv run jump-start validate --path ../e2e-demos/order-tracking

# Generate deploy_manifest.json for cc-flink
uv run jump-start manifest --path ../e2e-demos/order-tracking/cc-flink

# Interactive Agno Agent
uv run jump-start-agent
```

## A Flink Researcher Agent

```sh
uv run flink_researcher.py
```

## Documentation Sync

Audit `docs/` for broken GitHub URL references, stale `mkdocs.yml` nav entries, and version string drift. Optionally auto-fix deterministic issues or delegate ambiguous ones to a local/remote LLM via Agno.

```sh
# Report only
uv run doc_sync.py audit

# Auto-fix deterministic issues (missing code/ prefix, version mismatches)
uv run doc_sync.py audit --fix

# LLM suggestions for issues that cannot be auto-fixed (local Ollama by default)
uv run doc_sync.py audit --agent

# Both
uv run doc_sync.py audit --fix --agent

# Use a remote model
uv run doc_sync.py audit --agent --model gpt-4o --base-url https://api.openai.com/v1

# Show canonical versions extracted from the repo
uv run doc_sync.py versions
```

See [`doc_sync.py`](doc_sync.py) for implementation details.
