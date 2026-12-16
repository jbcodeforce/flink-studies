"""Jump-start demo scaffolding for flink-studies e2e demos."""

from jump_start.manifest import generate_manifest, generate_manifest_json
from jump_start.scaffold import DemoSpec, scaffold_demo
from jump_start.validate import ValidationIssue, ValidationResult, validate_demo

__all__ = [
    "DemoSpec",
    "scaffold_demo",
    "validate_demo",
    "ValidationIssue",
    "ValidationResult",
    "generate_manifest",
    "generate_manifest_json",
]
