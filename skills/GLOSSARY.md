# Flink Studies Tooling

The skills and tools that create, check and maintain the repository's **Studies** and **End-to-end demos**. Study, End-to-end demo, Flavor and Variant are defined in the content glossary at the repository root.

## Language

### Agent instructions

**Skill**:
A packaged set of instructions that tells an agent when and how to do one repository task, and which **Tool** to call for the parts code can decide.
_Avoid_: Command, prompt, recipe

**Tool**:
A deterministic command that does the part of a task code can decide and reports the result to the agent or the human.
_Avoid_: Script, helper, utility

**Assistant**:
An LLM-based helper that maintains the repository content or answers questions over it.
_Avoid_: Bot, copilot

### Scaffolding

**Skeleton**:
The folder structure a **Tool** generates for a new Study or End-to-end demo (`demo_mgr_cli new study`, `jump-start init`), with one folder per requested Flavor and a README template in each.
_Avoid_: Boilerplate

## Relationships

- A **Skill** calls one or more **Tools**; a **Tool** never depends on a **Skill**.
- A **Tool** creates a **Skeleton** and later checks the finished Study or End-to-end demo against the same layout rules.
- An **Assistant** may use a **Skill**, but is not itself one.
