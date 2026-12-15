import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import flink_layout as fl  # noqa: E402


def errors(path):
    return [i for i in fl.check(path, scan_roots=()) if i.level == "error"]


def test_scaffolded_study_passes_check_after_readmes_filled(tmp_path):
    study = tmp_path / "99-demo"
    fl.scaffold(study, ["cc-flink", "oss-flink"])
    assert errors(study) == []


def test_scaffold_demo_adds_iac_inside_cc_flink_only(tmp_path):
    demo = tmp_path / "my-demo"
    fl.scaffold(demo, ["cc-flink", "oss-flink"], kind="demo")
    assert (demo / "cc-flink" / "IaC" / "README.md").is_file()
    assert not (demo / "IaC").exists()
    assert not (demo / "oss-flink" / "IaC").exists()


def test_scaffold_refuses_unknown_flavor_and_non_empty_folder(tmp_path):
    with pytest.raises(ValueError):
        fl.scaffold(tmp_path / "a", ["cccloud"])
    (tmp_path / "b").mkdir()
    (tmp_path / "b" / "x").write_text("x")
    with pytest.raises(FileExistsError):
        fl.scaffold(tmp_path / "b", ["cc-flink"])


def test_retired_folder_name_is_an_error(tmp_path):
    study = tmp_path / "s"
    fl.scaffold(study, ["cc-flink"])
    (study / "cc-flink").rename(study / "cc")
    msgs = [str(i) for i in errors(study)]
    assert any("rename to cc-flink/" in m for m in msgs)


def test_empty_flavor_folder_is_an_error(tmp_path):
    study = tmp_path / "s"
    fl.scaffold(study, ["cc-flink"])
    (study / "cp-flink").mkdir()
    (study / "cp-flink" / ".gitkeep").write_text("")
    assert any("empty folder" in str(i) for i in errors(study))


def test_missing_readme_section_is_an_error(tmp_path):
    study = tmp_path / "s"
    fl.scaffold(study, ["oss-flink"])
    readme = study / "oss-flink" / "README.md"
    readme.write_text(readme.read_text().replace("## How to validate", "## Other"))
    assert any("How to validate" in str(i) for i in errors(study))


def test_root_iac_is_an_error(tmp_path):
    study = tmp_path / "s"
    fl.scaffold(study, ["cc-flink"], kind="demo")
    (study / "IaC").mkdir()
    assert any("IaC/ belongs inside cc-flink" in str(i) for i in errors(study))


def test_manifest_missing_file_and_group(tmp_path):
    study = tmp_path / "s"
    fl.scaffold(study, ["cc-flink"])
    manifest = study / "cc-flink" / "deploy_manifest.json"
    data = json.loads(manifest.read_text())
    data["groups"]["ddl"] = [{"name": "any-short-prefix-ddl", "file": "ddl.nope.sql"}]
    data["deploy_all"].append("data")
    manifest.write_text(json.dumps(data))
    msgs = " ".join(str(i) for i in errors(study))
    assert "missing file ddl.nope.sql" in msgs
    assert "group 'data'" in msgs


def test_makefile_must_include_tools_mk(tmp_path):
    study = tmp_path / "s"
    fl.scaffold(study, ["cc-flink"])
    (study / "cc-flink" / "Makefile").write_text("all:\n\techo hi\n")
    assert any("must include tools.mk" in str(i) for i in errors(study))


def test_group_folder_checks_each_sub_study(tmp_path):
    group = tmp_path / "14-topic"
    fl.scaffold(group / "pattern-a", ["cc-flink"])
    fl.scaffold(group / "pattern-b", ["cc-flink"])
    (group / "README.md").write_text("# Topic\n")
    assert errors(group) == []
    (group / "pattern-b" / "cc-flink" / "README.md").unlink()
    assert any("pattern-b" in str(i) and "README" in str(i) for i in errors(group))


def test_folder_without_flavor_or_sub_study_is_an_error(tmp_path):
    (tmp_path / "x").mkdir()
    (tmp_path / "x" / "README.md").write_text("# x")
    assert any("no Flavor folder" in str(i) for i in errors(tmp_path / "x"))


def test_dbt_placeholder_file_entry_is_accepted(tmp_path):
    study = tmp_path / "s"
    fl.scaffold(study, ["cc-dbt"])
    manifest = study / "cc-dbt" / "deploy_manifest.json"
    data = json.loads(manifest.read_text())
    data["groups"]["pipeline"] = [{"name": "dbt-employee-employees", "file": "_noop"}]
    manifest.write_text(json.dumps(data))
    assert errors(study) == []


def _with_statement(study, name):
    manifest = study / "cc-flink" / "deploy_manifest.json"
    data = json.loads(manifest.read_text())
    data["groups"]["ddl"] = [{"name": name, "file": "ddl.x.sql"}]
    manifest.write_text(json.dumps(data))
    (study / "cc-flink" / "ddl.x.sql").write_text("CREATE TABLE x (a INT);")


def test_any_unique_statement_name_is_accepted(tmp_path):
    study = tmp_path / "s"
    fl.scaffold(study, ["cc-flink"])
    _with_statement(study, "e071-ddl-x")
    assert errors(study) == []


def test_statement_name_reused_in_another_study_is_an_error(tmp_path):
    a, b = tmp_path / "a", tmp_path / "b"
    fl.scaffold(a, ["cc-flink"])
    fl.scaffold(b, ["cc-flink"])
    _with_statement(a, "shared-ddl-x")
    _with_statement(b, "shared-ddl-x")
    msgs = [str(i) for i in fl.check(a, scan_roots=(tmp_path,)) if i.level == "error"]
    assert any("'shared-ddl-x' is also used in" in m for m in msgs)
    assert errors(a) == []  # without scan roots only the study itself is compared


def test_statement_name_reused_inside_a_group_is_an_error(tmp_path):
    group = tmp_path / "g"
    fl.scaffold(group / "a", ["cc-flink"])
    fl.scaffold(group / "b", ["cc-flink"])
    (group / "README.md").write_text("# g\n")
    _with_statement(group / "a", "dup-ddl-x")
    _with_statement(group / "b", "dup-ddl-x")
    assert any("'dup-ddl-x' is also used in" in str(i) for i in errors(group))


def test_group_may_relist_the_same_statement(tmp_path):
    study = tmp_path / "s"
    fl.scaffold(study, ["cc-flink"])
    _with_statement(study, "alias-ddl-x")
    manifest = study / "cc-flink" / "deploy_manifest.json"
    data = json.loads(manifest.read_text())
    data["groups"]["all"] = list(data["groups"]["ddl"])
    manifest.write_text(json.dumps(data))
    assert errors(study) == []
