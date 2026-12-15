# Flink Studies

A body of knowledge about Apache Flink and Confluent Cloud data streaming, published as a book and backed by runnable study code, demonstrations and deployment recipes. The vocabulary below separates the kinds of content the repository holds and the Flink flavors they target.

## Language

### Content

**Book**:
The published documentation site that presents the repository's body of knowledge on Flink and its ecosystem.
_Avoid_: Docs site

**Study**:
A small, self-contained example that explains one Flink topic, kept beside its own README and runnable on one or more **Flavors**.
_Avoid_: Tutorial, sample, how-to, lab

**End-to-end demo**:
A customer-facing, multi-component demonstration that solves a business problem across a whole pipeline and ships its own infrastructure as code.
_Avoid_: Showcase, POC

**Skeleton**:
The folder structure generated for a new **Study** or **End-to-end demo**, with one subfolder per targeted **Flavor**.
_Avoid_: Boilerplate

**Assistant**:
An LLM-based helper that maintains the repository content or answers questions over it.
_Avoid_: Bot, copilot

### Targets

**Flavor**:
One of the Flink distributions a **Study** or **End-to-end demo** can target: open source Flink, Confluent Platform for Flink, or Confluent Cloud for Apache Flink.
_Avoid_: Platform, edition, runtime

**Deployment recipe**:
Infrastructure as code or configuration that stands up a **Flavor**, locally or in a cloud.
_Avoid_: Install script, setup

### Architecture

**Streamhouse**:
A real-time data architecture that keeps the current state of a business continuously available to applications, analytics and agents, working alongside a warehouse and a lakehouse.
_Avoid_: Real-time lakehouse

**Data product**:
A curated, governed stream or table published for others to consume, owned by the team that produces it.
_Avoid_: Dataset, feed

## Relationships

- A **Study** or **End-to-end demo** targets one or more **Flavors**, and each **Flavor** has one or more **Deployment recipes**.
- A **Skeleton** is created per **Study** or **End-to-end demo**; an **End-to-end demo** skeleton also includes infrastructure as code.
- The **Book** explains concepts and links to **Studies** and **End-to-end demos**, while implementation detail stays in the README beside the code.
- A **Streamhouse** is realized by publishing **Data products** built from Kafka and Flink.

## Flagged ambiguities

- "Platform" was used for the **Flavor** (the demo CLI option), which clashed with "Confluent Platform", a product name. Resolved: **Flavor** is the only term for the distribution target, and the CLI option is now `--flavor`.
- "Demo", "tutorial", "sample" and "how-to" were used for code under the code folder. Resolved: that content is a **Study**; **End-to-end demo** is reserved for the customer-facing kind.
