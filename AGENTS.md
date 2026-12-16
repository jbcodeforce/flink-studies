# Flink Studies

A body of knowledge on Apache Flink and Confluent Cloud data streaming: a published **Book** backed by runnable **Studies**, **End-to-end demos** and **Deployment recipes**.

## Vocabulary

`DOMAIN_MAP.md` lists two contexts: Content (`GLOSSARY.md`) and Tooling (`skills/GLOSSARY.md`). Read the one for the area you touch before naming anything. Use its terms in code, docs, issues and commit messages, and never its `_Avoid_` synonyms. Decisions live in `docs/adr/`; read the ones touching the area you edit. Domain-doc rules: `docs/agents/domain.md`.

## Layout

| Path | Holds | Term |
| --- | --- | --- |
| `docs/` | MkDocs source for the published site; nav in `mkdocs.yml` | Book |
| `code/flink-sql/NN-topic/` | one topic per folder, numbered | Study |
| `code/{flink-java,table-api,dbt,iceberg,python,tools}` | Study code by API or tool | Study |
| `e2e-demos/` | customer-facing pipelines, indexed in `e2e-demos/README.md` | End-to-end demo |
| `deployment/` | Docker, K8s, Terraform, custom Flink image, CC CLI, monitoring, RBAC | Deployment recipe |
| `assistants/` | km-agent, Flink gateway MCP, streaming-discovery | Assistant |
| `skills/` | agent skills: `new-study`, `new-demo`, `check-layout`, `flink-doc-sync`; linked from `.claude/skills` and `.bob/skills` | Skill |
| `tools/` | `demo_mgr_cli.py` (`new study`, `check`; rules in `flink_layout.py`), `jump_start/` (scaffolder & agent), `flink_researcher.py` | Tool |
| `.context/` | scratch notes and agent-to-agent handoffs (gitignored) | - |

## Study and demo layout

```
NN-topic/                  Study (code/flink-sql/) or End-to-end demo (e2e-demos/)
├── README.md              concept or business goal, data, expected results; links to each Flavor folder
├── data/, producers/      assets shared by several Flavors (optional)
├── oss-flink/             open source Flink: Docker Compose, plain K8s, SQL client, job artifacts
├── cp-flink/              Confluent Platform: CMF/CFK/FKO, FlinkApplication CRDs, Table API/Java
├── cc-flink/              Confluent Cloud: Flink SQL, deploy_manifest.json, Makefile, IaC/ (Terraform)
└── cc-dbt/                optional dbt variant of Confluent Cloud, not a fourth Flavor
```

- Create only the Flavor folders the Study supports. The root README states which exist and links to them; an empty folder is not a Flavor.
- An asset used by one Flavor lives in that Flavor's folder; an asset used by several lives once at the root.
- A topic with several patterns is a group folder: an index README plus one sub-study per pattern, each following this layout (as `04-joins/` does).
- Each Flavor README holds: **Goal**, **Status** (Ready, WIP, Not maintained, Requires CC environment), **Implementation approach** (Terraform, K8s or Docker; where SQL, Table API and UDFs live), **How to run** (prerequisites, env vars, ordered steps), **How to validate**.
- IaC lives in one place per Flavor, `<flavor>/IaC/`. Two phases, both scripted and documented: apply IaC, then run the application steps (deploy statements, load data, validate).
- Confluent Cloud `Makefile`: include `tools.mk` and nothing else, unless the Study needs an extra target. `deploy_manifest.json` groups: `ddl`, `data` (only when SQL inserts exist), `pipeline`; statement names are unique across the repository (Confluent Cloud rejects a name already used in the environment), so start them with a short per-study prefix such as `e071-`; `check` reports duplicates.
- File names: `README.md` capitalized, `ddl.<table>.sql`, `dml.<name>.sql`, `tests/` for insert and validation SQL.
- New Studies come from `uv run --project tools tools/demo_mgr_cli.py new study <path> --flavor <flavor>` (skill `new-study`) and End-to-end demos from `uv run --project tools jump-start init` (skill `new-demo`), so the **Skeleton** stays uniform. The root `e2e-demos/README.md` indexes every demo. The layout decision and its rejected alternatives: `docs/adr/0001-study-layout-with-one-folder-per-flavor.md`.

## Conventions

- A **Study** teaches one topic and an **End-to-end demo** solves a business problem. When content straddles, it is a Study; promote it only when it needs its own infrastructure as code.
- Python: `uv` for packages and virtual environments.
- Deployment automation lives in Makefile targets, not loose shell scripts. Flink SQL deploy and undeploy go through `tools.mk`, which delegates to the sibling `flink-tools-for-agents` repo.
- Credentials stay in `.env` files (gitignored). Reference them, never copy values into code or docs.
- A Study's README holds implementation detail; the **Book** explains the concept and links to it.

## Done means

- `uv run --project tools tools/demo_mgr_cli.py check <folder>` exits 0 (skill `check-layout`).
- Code builds and runs on every **Flavor** its README claims.
- Each changed README and Book page matches the code beside it.
- New or moved Book pages appear in `mkdocs.yml`.
- A term you had to invent is added to `GLOSSARY.md` through `/domain-modeling`.

## Issues

GitHub Issues through `gh`: `docs/agents/issue-tracker.md`, labels in `docs/agents/triage-labels.md`.
