# Study layout with one folder per Flavor

Every Study and End-to-end demo has a root README, assets shared by several Flavors at the root, and one folder per Flavor it supports (`oss-flink`, `cp-flink`, `cc-flink`), each with its own README. A `check` tool enforces the layout, so agents and humans read the same rules. About 16 Studies already followed their own layouts, and one shared layout lets a tool generate and verify them instead of each agent rediscovering the conventions.

## Considered Options

- **dbt as a fourth Flavor** (`cc-dbt`): dropped. dbt is a way to deploy to Confluent Cloud, not a Flink distribution, so `cc-dbt` is a Variant beside `cc-flink`.
- **One README per Study covering every Flavor** (as `00-basic-sql` did): dropped. It grows with each Flavor, and run and validate steps get mixed across Flavors.
- **IaC at the demo root**: dropped. Only `cc-flink` needs Terraform, so `IaC/` sits inside that Flavor folder.
- **Folder names `cc`, `cccloud`, `oss`**: dropped in favor of `cc-flink`, `cp-flink`, `oss-flink`, which match the glossary and the majority of existing Studies.

## Consequences

Existing Studies and demos with other names (`cc/`, `cccloud/`, `oss/`) must be renamed one at a time. The `demo_mgr_cli.py` scaffolder changes to match.
