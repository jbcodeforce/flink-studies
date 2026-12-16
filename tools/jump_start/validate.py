"""Validate scaffolded demo structure."""

from __future__ import annotations

import sys
from dataclasses import dataclass, field
from pathlib import Path

# Layout rules live in flink_layout.py (see AGENTS.md).
_TOOLS_DIR = str(Path(__file__).resolve().parents[1])
if _TOOLS_DIR not in sys.path:
    sys.path.insert(0, _TOOLS_DIR)
import flink_layout  # noqa: E402


@dataclass
class ValidationIssue:
    level: str  # error | warning
    message: str


@dataclass
class ValidationResult:
    demo_dir: Path
    issues: list[ValidationIssue] = field(default_factory=list)

    @property
    def ok(self) -> bool:
        return not any(i.level == "error" for i in self.issues)

    def summary(self) -> str:
        lines = [f"Validation: {self.demo_dir}"]
        if self.ok and not self.issues:
            lines.append("PASS — no issues")
        else:
            for issue in self.issues:
                lines.append(f"  [{issue.level.upper()}] {issue.message}")
            lines.append("PASS" if self.ok else "FAIL")
        return "\n".join(lines)


def validate_demo(demo_dir: Path) -> ValidationResult:
    demo_dir = demo_dir.resolve()
    result = ValidationResult(demo_dir=demo_dir)

    if not demo_dir.is_dir():
        result.issues.append(ValidationIssue("error", f"Demo directory not found: {demo_dir}"))
        return result

    for issue in flink_layout.check(demo_dir):
        result.issues.append(ValidationIssue(issue.level, f"{issue.where}: {issue.message}"))

    if not (demo_dir / "README.md").is_file():
        result.issues.append(ValidationIssue("error", "Missing root README.md"))

    cc = demo_dir / "cc-flink"
    if cc.is_dir():
        _validate_cc_flink(cc, result)

    oss = demo_dir / "oss-flink"
    if oss.is_dir():
        _validate_oss_flink(oss, result)

    cp = demo_dir / "cp-flink"
    if cp.is_dir():
        if not (cp / "README.md").is_file():
            result.issues.append(ValidationIssue("warning", "cp-flink/ missing README.md"))

    if not any((demo_dir / t).is_dir() for t in ("cc-flink", "oss-flink", "cp-flink")):
        result.issues.append(
            ValidationIssue("error", "No deployment folder (cc-flink/, oss-flink/, or cp-flink/)")
        )

    return result


def _validate_cc_flink(cc: Path, result: ValidationResult) -> None:
    if not (cc / "README.md").is_file():
        result.issues.append(ValidationIssue("error", "cc-flink/ missing README.md"))

    ddl_files = list(cc.glob("ddl.*.sql"))
    if not ddl_files:
        result.issues.append(ValidationIssue("error", "cc-flink/ has no ddl.*.sql files"))

    for ddl in ddl_files:
        text = ddl.read_text(encoding="utf-8").lower()
        if "key.format" not in text:
            result.issues.append(
                ValidationIssue("warning", f"{ddl.name}: missing key.format (CC Flink requirement)")
            )
        if "distributed by" not in text and "primary key" not in text:
            result.issues.append(
                ValidationIssue(
                    "warning",
                    f"{ddl.name}: no DISTRIBUTED BY or PRIMARY KEY (CC Flink requirement)",
                )
            )

    manifest = cc / "deploy_manifest.json"
    if not manifest.is_file():
        result.issues.append(
            ValidationIssue(
                "warning",
                "cc-flink/ missing deploy_manifest.json — run: jump-start manifest --path .../cc-flink",
            )
        )


def _validate_oss_flink(oss: Path, result: ValidationResult) -> None:
    if not (oss / "README.md").is_file():
        result.issues.append(ValidationIssue("error", "oss-flink/ missing README.md"))
    if not (oss / "docker-compose.yml").is_file():
        result.issues.append(ValidationIssue("error", "oss-flink/ missing docker-compose.yml"))
    run_sh = oss / "scripts" / "run_demo.sh"
    if not run_sh.is_file():
        result.issues.append(ValidationIssue("warning", "oss-flink/scripts/run_demo.sh missing"))
