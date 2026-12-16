"""Wrap deploy manifest generation via flink-tools-for-agents."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

from tools.flink.manifest.manifest import (
    create_manifest_from_dbt_folder,
    create_manifest_from_folder,
)


def generate_manifest(
    sql_dir: Path,
    *,
    prefix: str | None = None,
    overwrite: bool = True,
    dry_run: bool = False,
    dbt: bool = False,
    user_agent: str | None = None,
) -> dict[str, Any]:
    """Generate deploy_manifest.json for a cc-flink SQL folder or dbt project."""
    sql_dir = sql_dir.resolve()
    if not sql_dir.is_dir():
        raise NotADirectoryError(f"Directory not found: {sql_dir}")

    if dbt:
        manifest = create_manifest_from_dbt_folder(
            sql_dir,
            user_agent=user_agent,
            write=not dry_run,
            overwrite=overwrite,
        )
    else:
        manifest = create_manifest_from_folder(
            sql_dir,
            prefix=prefix,
            user_agent=user_agent,
            write=not dry_run,
            overwrite=overwrite,
        )

    return manifest.model_dump(exclude_none=True)


def generate_manifest_json(
    sql_dir: Path,
    *,
    prefix: str | None = None,
    overwrite: bool = True,
    dry_run: bool = False,
    dbt: bool = False,
    user_agent: str | None = None,
) -> str:
    """Generate deploy_manifest.json payload as a formatted JSON string."""
    payload = generate_manifest(
        sql_dir,
        prefix=prefix,
        overwrite=overwrite,
        dry_run=dry_run,
        dbt=dbt,
        user_agent=user_agent,
    )
    return json.dumps(payload, indent=2)
