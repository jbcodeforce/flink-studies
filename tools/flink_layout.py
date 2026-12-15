"""Layout rules for Studies and End-to-end demos: scaffold a Skeleton and check a finished folder.

The rules live here once. `demo_mgr_cli.py` exposes them, and the skills call that CLI.
See AGENTS.md ("Study and demo layout") and docs/adr/0001-study-layout-with-one-folder-per-flavor.md.
"""

from __future__ import annotations

import json
import os
import re
from dataclasses import dataclass
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]

FLAVORS = ("oss-flink", "cp-flink", "cc-flink")
VARIANTS = ("cc-dbt",)
RETIRED = {"cc": "cc-flink", "cccloud": "cc-flink", "oss": "oss-flink"}
README_SECTIONS = ("Goal", "Status", "Implementation approach", "How to run", "How to validate")
SCAN_ROOTS = (REPO_ROOT / "code", REPO_ROOT / "e2e-demos")  # where other manifests are looked up
SKIP_PARTS = {".venv", "node_modules", "target", "site"}
DBT_PLACEHOLDER = "_noop"  # file entry the dbt-confluent manifest uses for models it deploys itself


@dataclass(frozen=True)
class Issue:
    level: str  # "error" | "warning"
    where: str
    message: str

    def __str__(self) -> str:
        return f"[{self.level.upper()}] {self.where}: {self.message}"


def is_study(path: Path) -> bool:
    """A Study (or End-to-end demo) has at least one Flavor, Variant or retired-name folder."""
    names = FLAVORS + VARIANTS + tuple(RETIRED)
    return any((path / n).is_dir() for n in names)


def is_group(path: Path) -> bool:
    """A Group folder has no Flavor folder of its own and holds at least one sub-study."""
    if is_study(path):
        return False
    return any(c.is_dir() and is_study(c) for c in path.iterdir())


def check(path: Path, scan_roots: tuple[Path, ...] | None = None) -> list[Issue]:
    """Return every layout issue under `path`. An empty list means the layout is clean.

    Statement names must be unique: Confluent Cloud rejects a name already used in the environment.
    Names are compared across every manifest under `path` and every other manifest in `scan_roots`.
    """
    path = path.resolve()
    return _check_layout(path) + _check_statement_names(path, scan_roots if scan_roots is not None else SCAN_ROOTS)


def _check_layout(path: Path) -> list[Issue]:
    if not path.is_dir():
        return [Issue("error", str(path), "folder not found")]
    issues: list[Issue] = []
    if not (path / "README.md").is_file():
        issues.append(Issue("error", _rel(path), "missing root README.md"))
    if is_group(path):
        for child in sorted(path.iterdir()):
            if child.is_dir() and is_study(child):
                issues += _check_study(child)
        return issues
    if not is_study(path):
        issues.append(Issue("error", _rel(path), "no Flavor folder (oss-flink, cp-flink, cc-flink) and no sub-study"))
        return issues
    return issues + _check_study(path, root_readme_checked=True)


def _statement_names(manifest: Path) -> list[tuple[str, str]]:
    """(name, file) pairs. A group may re-list a statement of another group; that is one statement."""
    try:
        groups = json.loads(manifest.read_text(encoding="utf-8")).get("groups", {})
    except (json.JSONDecodeError, OSError, AttributeError):
        return []
    return [(st["name"], st.get("file", "")) for statements in groups.values() for st in statements if st.get("name")]


def _manifests(root: Path) -> list[Path]:
    if not root.is_dir():
        return []
    return [m for m in root.rglob("deploy_manifest.json") if not SKIP_PARTS & set(m.parts)]


def _check_statement_names(path: Path, scan_roots: tuple[Path, ...]) -> list[Issue]:
    issues: list[Issue] = []
    mine = _manifests(path)
    seen: dict[str, tuple[Path, str]] = {}
    for manifest in mine:
        for name, file in _statement_names(manifest):
            if name in seen and seen[name] != (manifest, file):
                issues.append(Issue("error", _rel(manifest), f"statement name '{name}' is also used in {_rel(seen[name][0])}"))
            else:
                seen[name] = (manifest, file)
    others: dict[str, Path] = {}
    mine_set = {m.resolve() for m in mine}
    for root in scan_roots:
        for manifest in _manifests(root):
            if manifest.resolve() in mine_set:
                continue
            for name, _file in _statement_names(manifest):
                others.setdefault(name, manifest)
    for name, (manifest, _file) in seen.items():
        if name in others:
            issues.append(Issue("error", _rel(manifest), f"statement name '{name}' is also used in {_rel(others[name])}"))
    return issues


def _check_study(study: Path, root_readme_checked: bool = False) -> list[Issue]:
    issues: list[Issue] = []
    if not root_readme_checked and not (study / "README.md").is_file():
        issues.append(Issue("error", _rel(study), "missing root README.md"))
    root_readme = _read(study / "README.md")
    for child in sorted(study.iterdir()):
        if not child.is_dir():
            continue
        name = child.name
        if name in RETIRED:
            issues.append(Issue("error", _rel(child), f"retired folder name; rename to {RETIRED[name]}/"))
            continue
        if name == "IaC":
            issues.append(Issue("error", _rel(child), "IaC/ belongs inside cc-flink/, not at the study root"))
            continue
        if name not in FLAVORS + VARIANTS:
            continue
        issues += _check_flavor(child)
        if root_readme and f"{name}/" not in root_readme and f"{name})" not in root_readme:
            issues.append(Issue("warning", _rel(study / "README.md"), f"does not link to {name}/"))
    return issues


def _check_flavor(folder: Path) -> list[Issue]:
    issues: list[Issue] = []
    where = _rel(folder)
    files = [p for p in folder.rglob("*") if p.is_file() and p.name != ".gitkeep"]
    if not files:
        return [Issue("error", where, "empty folder; create only the Flavors the study supports")]
    readme = folder / "README.md"
    if not readme.is_file():
        issues.append(Issue("error", where, "missing README.md"))
    else:
        text = readme.read_text(encoding="utf-8")
        for section in README_SECTIONS:
            if not re.search(rf"^#+\s*{re.escape(section)}\b", text, re.IGNORECASE | re.MULTILINE):
                issues.append(Issue("error", _rel(readme), f"missing section '{section}'"))
    if folder.name in ("cc-flink", "cc-dbt"):
        issues += _check_cc(folder)
    return issues


def _check_cc(folder: Path) -> list[Issue]:
    issues: list[Issue] = []
    manifest_path = folder / "deploy_manifest.json"
    if folder.name == "cc-flink":
        makefile = folder / "Makefile"
        if not makefile.is_file():
            issues.append(Issue("error", _rel(folder), "missing Makefile"))
        elif "tools.mk" not in makefile.read_text(encoding="utf-8"):
            issues.append(Issue("error", _rel(makefile), "must include tools.mk"))
    if not manifest_path.is_file():
        issues.append(Issue("error", _rel(folder), "missing deploy_manifest.json"))
        return issues
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        return issues + [Issue("error", _rel(manifest_path), f"invalid JSON: {exc}")]
    groups = manifest.get("groups", {})
    for key in ("deploy_all", "undeploy_all"):
        for g in manifest.get(key, []):
            if g not in groups:
                issues.append(Issue("error", _rel(manifest_path), f"{key} names group '{g}', which is not defined"))
    for g, statements in groups.items():
        for st in statements:
            if st.get("file") != DBT_PLACEHOLDER and not (folder / st.get("file", "")).is_file():
                issues.append(Issue("error", _rel(manifest_path), f"group '{g}' references missing file {st.get('file')}"))
            if not str(st.get("name", "")).strip():
                issues.append(Issue("error", _rel(manifest_path), f"group '{g}' has a statement without a name"))
    return issues


def scaffold(path: Path, flavors: list[str], kind: str = "study", title: str | None = None) -> list[Path]:
    """Create the Skeleton for a Study or End-to-end demo; return the created files."""
    path = path.resolve()
    if path.exists() and any(path.iterdir()):
        raise FileExistsError(f"{path} already exists and is not empty")
    unknown = [f for f in flavors if f not in FLAVORS + VARIANTS]
    if unknown:
        raise ValueError(f"unknown flavor(s) {unknown}; choose from {list(FLAVORS + VARIANTS)}")
    if not flavors:
        raise ValueError("pass at least one --flavor")
    created: list[Path] = []
    title = title or path.name.replace("-", " ").replace("_", " ").title()
    links = "\n".join(f"- [{f}](./{f}/)" for f in flavors)
    created.append(_write(path / "README.md", _root_readme(title, kind, links)))
    for flavor in flavors:
        folder = path / flavor
        created.append(_write(folder / "README.md", _flavor_readme(title, flavor)))
        if flavor in ("cc-flink", "cc-dbt"):
            created.append(_write(folder / "deploy_manifest.json", _manifest()))
        if flavor == "cc-flink":
            created.append(_write(folder / "Makefile", _makefile(folder)))
            if kind == "demo":
                created.append(_write(folder / "IaC" / "README.md", "# IaC\n\nTerraform for this demo's Confluent Cloud environment.\n"))
    return created


def _root_readme(title: str, kind: str, links: str) -> str:
    what = "End-to-end demo" if kind == "demo" else "Study"
    goal = "business problem solved and the pipeline" if kind == "demo" else "topic taught"
    return f"""# {title}

{what}: describe the {goal}.

## Flavors

{links}

## Data and expected results

Describe the shared `data/` and `producers/`, and what the result looks like.
"""


def _flavor_readme(title: str, flavor: str) -> str:
    sections = "\n\n".join(f"## {s}\n\nTODO" for s in README_SECTIONS)
    return f"# {title} on {flavor}\n\n{sections}\n"


def _manifest() -> str:
    manifest = {
        "user_agent": "flink-studies/0.1",
        "deploy_all": ["ddl", "pipeline"],
        "undeploy_all": ["pipeline"],
        "drop_tables": [],
        "drop_statement_prefix": "cc-flink-drop",
        "groups": {"ddl": [], "pipeline": []},
    }
    return json.dumps(manifest, indent=2) + "\n"


def _makefile(folder: Path) -> str:
    rel = os.path.relpath(REPO_ROOT / "tools.mk", folder)
    return f"""TOOLS_MK := $(abspath {rel})
# SQL directory holding deploy_manifest.json
SQL_DIR := $(CURDIR)
include $(TOOLS_MK)
"""


def _write(path: Path, content: str) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    return path


def _read(path: Path) -> str:
    return path.read_text(encoding="utf-8") if path.is_file() else ""


def _rel(path: Path) -> str:
    try:
        return str(path.relative_to(REPO_ROOT))
    except ValueError:
        return str(path)
