"""Create and check Studies and End-to-end demos against the repository layout.

    uv run --project tools tools/demo_mgr_cli.py new study code/flink-sql/17-topic --flavor cc-flink --flavor oss-flink
    uv run --project tools tools/demo_mgr_cli.py new demo e2e-demos/my-demo --flavor cc-flink
    uv run --project tools tools/demo_mgr_cli.py check code/flink-sql/14-rehydration

The rules live in flink_layout.py; see AGENTS.md ("Study and demo layout").
"""

from pathlib import Path
from typing import Annotated, Optional

import typer

import flink_layout as layout

app = typer.Typer(name="fla", help=__doc__, no_args_is_help=True)
new = typer.Typer(help="Generate a Skeleton.", no_args_is_help=True)
app.add_typer(new, name="new")

FlavorOpt = Annotated[
    list[str],
    typer.Option(
        "--flavor",
        "-f",
        help=f"Repeat per Flavor or Variant to create: {', '.join(layout.FLAVORS + layout.VARIANTS)}.",
    ),
]


def _scaffold(path: Path, flavor: list[str], kind: str, title: Optional[str]) -> None:
    try:
        created = layout.scaffold(path, flavor, kind=kind, title=title)
    except (ValueError, FileExistsError) as exc:
        typer.echo(f"error: {exc}", err=True)
        raise typer.Exit(1)
    for file in created:
        typer.echo(f"created {file}")


@new.command("study")
def new_study(
    path: Annotated[Path, typer.Argument(help="Study folder, e.g. code/flink-sql/17-topic")],
    flavor: FlavorOpt,
    title: Annotated[Optional[str], typer.Option(help="README title; defaults to the folder name")] = None,
) -> None:
    """Skeleton for a Study: root README plus one folder per Flavor."""
    _scaffold(path, flavor, "study", title)


@new.command("demo")
def new_demo(
    path: Annotated[Path, typer.Argument(help="Demo folder, e.g. e2e-demos/my-demo")],
    flavor: FlavorOpt,
    title: Annotated[Optional[str], typer.Option(help="README title; defaults to the folder name")] = None,
) -> None:
    """Skeleton for an End-to-end demo: like a Study, plus IaC/ inside cc-flink."""
    _scaffold(path, flavor, "demo", title)


@app.command()
def check(path: Annotated[Path, typer.Argument(help="Study, End-to-end demo or Group folder")]) -> None:
    """Report every layout issue; exit 1 when there is an error."""
    issues = layout.check(path)
    for issue in issues:
        typer.echo(str(issue))
    errors = sum(1 for i in issues if i.level == "error")
    typer.echo(f"{errors} error(s), {len(issues) - errors} warning(s)")
    raise typer.Exit(1 if errors else 0)


if __name__ == "__main__":
    app()
