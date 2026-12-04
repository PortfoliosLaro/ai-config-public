#!/usr/bin/env python3
"""Sincroniza skills de plugins vendoreados en ai-config/plugins/ desde sus repositorios origen."""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any


def parse_args() -> argparse.Namespace:
    repo_root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(
        description="Actualiza plugins vendoreados declarados en manifests/vendored-plugins.json."
    )
    parser.add_argument(
        "--manifest",
        type=Path,
        default=repo_root / "manifests" / "vendored-plugins.json",
        help="Ruta al manifiesto JSON de plugins vendoreados.",
    )
    parser.add_argument(
        "--repo-root",
        type=Path,
        default=repo_root,
        help="Raiz del repositorio ai-config para resolver target_dir.",
    )
    parser.add_argument(
        "--exit-code-on-change",
        action="store_true",
        help="Devuelve codigo 2 si hubo skills anadidas o actualizadas.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Simula la sincronizacion sin modificar archivos locales.",
    )
    parser.add_argument(
        "--summary-file",
        type=Path,
        default=None,
        help="Archivo Markdown opcional donde escribir el resumen para la PR.",
    )
    return parser.parse_args()


def dir_fingerprint(root: Path) -> dict[str, str]:
    """Calcula hashes SHA-256 por ruta relativa normalizando finales de linea LF en texto."""
    hashes: dict[str, str] = {}
    if not root.exists():
        return hashes
    for file_path in sorted(root.rglob("*")):
        if not file_path.is_file():
            continue
        rel = file_path.relative_to(root).as_posix()
        if rel == ".git" or rel.startswith(".git/"):
            continue
        raw = file_path.read_bytes()
        normalized = raw.replace(b"\r\n", b"\n") if b"\x00" not in raw else raw
        hashes[rel] = hashlib.sha256(normalized).hexdigest()
    return hashes


def resolve_skill_source(clone_dir: Path, entry: Any) -> tuple[str, Path | None]:
    """Resuelve la carpeta origen de una skill en el repositorio clonado."""
    if isinstance(entry, str):
        name = entry
        explicit_path = None
    elif isinstance(entry, dict):
        name = str(entry["name"])
        explicit_path = entry.get("source_path")
    else:
        raise ValueError(f"Entrada de skill invalida: {entry!r}")

    if explicit_path:
        candidate = clone_dir / explicit_path
        return name, candidate if candidate.is_dir() else None

    direct = clone_dir / "skills" / name
    if direct.is_dir():
        return name, direct

    nested_matches = sorted(clone_dir.glob(f"plugins/*/skills/{name}"))
    for match in nested_matches:
        if match.is_dir():
            return name, match

    return name, None


def clone_repo(repo: str, ref: str, dest: Path) -> None:
    cmd = ["git", "clone", "--depth", "1", "--branch", ref, repo, str(dest)]
    result = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if result.returncode != 0:
        raise RuntimeError(
            f"Fallo al clonar {repo} ({ref}): {result.stderr.strip() or result.stdout.strip()}"
        )


def sync_skill_dir(src: Path, dest: Path) -> None:
    if dest.exists():
        shutil.rmtree(dest)
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(src, dest, ignore=shutil.ignore_patterns(".git"))


def build_summary(results: list[dict[str, Any]], dry_run: bool) -> str:
    lines: list[str] = []
    title = "## Resumen de actualización de plugins vendoreados"
    if dry_run:
        title += " (Dry-Run)"
    lines.append(title)
    lines.append("")

    for plugin_res in results:
        lines.append(f"### `{plugin_res['name']}` (`{plugin_res['repo']}` @ `{plugin_res['ref']}`)")
        updated = plugin_res["updated"]
        added = plugin_res["added"]
        unchanged = plugin_res["unchanged"]
        missing = plugin_res["missing"]

        if added:
            lines.append(f"- **Añadidas ({len(added)}):** " + ", ".join(f"`{s}`" for s in added))
        if updated:
            lines.append(f"- **Actualizadas ({len(updated)}):** " + ", ".join(f"`{s}`" for s in updated))
        lines.append(f"- **Sin cambios:** {len(unchanged)}")
        if missing:
            lines.append(
                f"- **No encontradas en origen (conservadas localmente, {len(missing)}):** "
                + ", ".join(f"`{s}`" for s in missing)
            )
        lines.append("")

    return "\n".join(lines).rstrip() + "\n"


def main() -> int:
    args = parse_args()
    manifest_path = args.manifest.resolve()
    repo_root = args.repo_root.resolve()

    if not manifest_path.is_file():
        print(f"[ERROR] No se encontro el manifiesto: {manifest_path}", file=sys.stderr)
        return 1

    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    plugins = manifest.get("plugins", [])
    if not plugins:
        print("[SKIP] No hay plugins declarados en el manifiesto.")
        return 0

    results: list[dict[str, Any]] = []
    cloned_repos: dict[tuple[str, str], Path] = {}

    with tempfile.TemporaryDirectory(prefix="ai-config-vendored-") as tmp:
        tmp_root = Path(tmp)

        for idx, plugin in enumerate(plugins):
            plugin_name = plugin["name"]
            repo_url = plugin["repo"]
            ref = plugin.get("ref", "main")
            target_dir = repo_root / plugin["target_dir"]
            skills = plugin.get("skills", [])

            cache_key = (repo_url, ref)
            if cache_key not in cloned_repos:
                clone_dest = tmp_root / f"repo-{idx}"
                print(f"[Clone] {repo_url} (ref: {ref})...")
                clone_repo(repo_url, ref, clone_dest)
                cloned_repos[cache_key] = clone_dest

            clone_dir = cloned_repos[cache_key]
            added: list[str] = []
            updated: list[str] = []
            unchanged: list[str] = []
            missing: list[str] = []

            for entry in skills:
                skill_name, src_dir = resolve_skill_source(clone_dir, entry)
                if src_dir is None:
                    print(f"[WARN] [{plugin_name}] Skill no encontrada en origen: {skill_name}")
                    missing.append(skill_name)
                    continue

                dest_dir = target_dir / skill_name
                existed = dest_dir.exists()
                src_fp = dir_fingerprint(src_dir)
                dest_fp = dir_fingerprint(dest_dir)

                if src_fp == dest_fp:
                    unchanged.append(skill_name)
                    continue

                if args.dry_run:
                    action = "Anadiria" if not existed else "Actualizaria"
                    print(f"[DryRun] [{plugin_name}] {action}: {skill_name}")
                else:
                    sync_skill_dir(src_dir, dest_dir)
                    action = "Anadida" if not existed else "Actualizada"
                    print(f"[OK] [{plugin_name}] {action}: {skill_name}")

                if existed:
                    updated.append(skill_name)
                else:
                    added.append(skill_name)

            results.append(
                {
                    "name": plugin_name,
                    "repo": repo_url,
                    "ref": ref,
                    "added": added,
                    "updated": updated,
                    "unchanged": unchanged,
                    "missing": missing,
                }
            )

    summary_md = build_summary(results, args.dry_run)
    print()
    print(summary_md)

    if args.summary_file is not None:
        args.summary_file.parent.mkdir(parents=True, exist_ok=True)
        args.summary_file.write_text(summary_md, encoding="utf-8")

    has_changes = any(r["added"] or r["updated"] for r in results)
    if args.exit_code_on_change and has_changes:
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
