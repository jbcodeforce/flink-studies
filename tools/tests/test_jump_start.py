"""Tests for jump_start scaffolding, manifest generation, and validation."""

import json
from pathlib import Path
import pytest

from jump_start.manifest import generate_manifest, generate_manifest_json
from jump_start.scaffold import DemoSpec, scaffold_demo
from jump_start.templates import list_template_files, render_template
from jump_start.validate import validate_demo
import flink_layout as fl


def test_list_templates_returns_expected_files():
    templates = list_template_files()
    assert "cc-flink/Makefile.tmpl" in templates
    assert "cc-flink/ddl.source.sql.tmpl" in templates
    assert "oss-flink/docker-compose.yml.tmpl" in templates
    assert "demo-root/README.md.tmpl" in templates


def test_scaffold_demo_creates_tree_and_passes_layout_check(tmp_path: Path):
    demo_dir = tmp_path / "order-tracking"
    spec = DemoSpec(
        name="order-tracking",
        domain="retail",
        targets=["cc-flink", "oss-flink"],
        topics=["orders", "inventory-updates"],
        entities=["order", "inventory_update"],
        description="Retail order tracking demo",
        output_dir=demo_dir,
    )
    created_dir = scaffold_demo(spec)
    assert created_dir == demo_dir
    assert (demo_dir / "README.md").is_file()
    assert (demo_dir / "cc-flink" / "README.md").is_file()
    assert (demo_dir / "cc-flink" / "ddl.order.sql").is_file()
    assert (demo_dir / "cc-flink" / "dml.pipeline.sql").is_file()
    assert (demo_dir / "cc-flink" / "deploy_manifest.json").is_file()
    assert (demo_dir / "cc-flink" / "Makefile").is_file()
    assert (demo_dir / "cc-flink" / "IaC" / "README.md").is_file()
    assert (demo_dir / "oss-flink" / "docker-compose.yml").is_file()
    assert (demo_dir / "oss-flink" / "scripts" / "run_demo.sh").is_file()
    assert (demo_dir / "python" / "producers" / "produce_messages.py").is_file()

    # Verify template values replaced
    ddl_content = (demo_dir / "cc-flink" / "ddl.order.sql").read_text()
    assert "CREATE TABLE IF NOT EXISTS order" in ddl_content
    assert "'key.format' = 'json-registry'" in ddl_content

    # flink_layout check (used by demo_mgr_cli.py) must pass without errors
    issues = fl.check(demo_dir, scan_roots=())
    errors = [i for i in issues if i.level == "error"]
    assert errors == [], f"Layout errors: {errors}"

    # jump_start.validate_demo must pass
    val_res = validate_demo(demo_dir)
    assert val_res.ok


def test_generate_manifest_via_flink_tools_for_agents(tmp_path: Path):
    cc_dir = tmp_path / "cc-flink"
    cc_dir.mkdir()
    (cc_dir / "ddl.sensors.sql").write_text(
        "CREATE TABLE sensors (id STRING, temp INT) WITH ('key.format' = 'json-registry');"
    )
    (cc_dir / "dml.pipeline.sql").write_text(
        "INSERT INTO alerts SELECT id FROM sensors WHERE temp > 100;"
    )

    # Generate manifest dictionary
    manifest_data = generate_manifest(cc_dir, prefix="iot-demo", overwrite=True)
    assert "groups" in manifest_data
    assert "ddl" in manifest_data["groups"]
    assert "pipeline" in manifest_data["groups"]
    assert manifest_data["groups"]["ddl"][0]["file"] == "ddl.sensors.sql"
    assert manifest_data["groups"]["pipeline"][0]["file"] == "dml.pipeline.sql"
    assert (cc_dir / "deploy_manifest.json").is_file()

    # Dry run test
    json_str = generate_manifest_json(cc_dir, prefix="iot-demo", dry_run=True)
    parsed = json.loads(json_str)
    assert parsed["groups"]["ddl"][0]["name"] == "iot-demo-ddl-sensors"


def test_scaffold_demo_rejects_existing_dir_without_overwrite(tmp_path: Path):
    demo_dir = tmp_path / "existing-demo"
    demo_dir.mkdir()
    (demo_dir / "file.txt").write_text("hello")

    spec = DemoSpec(
        name="existing-demo",
        domain="finance",
        targets=["cc-flink"],
        topics=["transactions"],
        output_dir=demo_dir,
    )
    with pytest.raises(FileExistsError):
        scaffold_demo(spec, overwrite=False)

    # Overwrite works
    scaffold_demo(spec, overwrite=True)
    assert (demo_dir / "README.md").is_file()
