#!/usr/bin/env python3
"""Guardarraíl anti-fugas para evitar secretos, rutas personales o archivos de work/local en main."""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

FORBIDDEN_PATH_PREFIXES = ("work/", "local/", ".ai-config.local.json")

SECRET_PATTERNS: list[tuple[str, re.Pattern[str]]] = [
    ("private-key", re.compile(r"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----")),
    ("github-token", re.compile(r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b")),
    ("github-pat", re.compile(r"\bgithub_pat_[A-Za-z0-9_]{20,}\b")),
    ("gitlab-token", re.compile(r"\bglpat-[A-Za-z0-9_-]{16,}\b")),
    ("google-api-key", re.compile(r"\bAIza[0-9A-Za-z_-]{30,}\b")),
    ("openai-key", re.compile(r"\bsk-[A-Za-z0-9]{20,}\b")),
]

WIN_USER_PATH_RE = re.compile(r"(?i)\b[A-Z]:[/\\]+Users[/\\]+([^/\\`\s\"')>]+)")
UNIX_USER_PATH_RE = re.compile(r"(?:^|[\s\"'(=])(?:/home|/Users)/([^/\s\"')`]+)")

ALLOWED_PATH_PLACEHOLDERS = {
    "...",
    "<user>",
    "<usuario>",
    "<tu-usuario>",
    "user",
    "username",
    "usuario",
    "example",
    "ejemplo",
    "runner",
    "ubuntu",
}


def scan_path(rel_path: str) -> list[str]:
    norm = rel_path.replace("\\", "/")
    if norm.startswith("./"):
        norm = norm[2:]
    for prefix in FORBIDDEN_PATH_PREFIXES:
        if prefix.endswith("/"):
            if norm.startswith(prefix):
                return [f"{norm}: ruta prohibida bajo '{prefix}'"]
        elif norm == prefix:
            return [f"{norm}: archivo local prohibido '{prefix}'"]
    return []


def load_extra_terms(
    extra_terms_file: Path | None = None,
    local_config_path: Path | None = None,
) -> list[str]:
    terms: list[str] = []
    env_terms = os.environ.get("AI_CONFIG_FORBIDDEN_TERMS", "")
    for item in env_terms.split(","):
        cleaned = item.strip()
        if cleaned:
            terms.append(cleaned)

    if extra_terms_file and extra_terms_file.is_file():
        for line in extra_terms_file.read_text(encoding="utf-8", errors="ignore").splitlines():
            cleaned = line.strip()
            if cleaned and not cleaned.startswith("#"):
                terms.append(cleaned)

    if local_config_path and local_config_path.is_file():
        try:
            data = json.loads(local_config_path.read_text(encoding="utf-8"))
            for item in data.get("forbiddenTerms", []) or []:
                cleaned = str(item).strip()
                if cleaned:
                    terms.append(cleaned)
        except Exception:
            pass

    return list(dict.fromkeys(terms))


def scan_text(rel_path: str, text: str, extra_terms: list[str] | None = None) -> list[str]:
    findings = scan_path(rel_path)
    if "\x00" in text[:8192]:
        return findings

    lower_terms = [(t, t.lower()) for t in (extra_terms or []) if t]
    for lineno, line in enumerate(text.splitlines(), start=1):
        for label, pattern in SECRET_PATTERNS:
            if pattern.search(line):
                findings.append(f"{rel_path}:{lineno}: posible secreto ({label})")

        for match in WIN_USER_PATH_RE.finditer(line):
            user_seg = match.group(1).strip().lower()
            if user_seg not in ALLOWED_PATH_PLACEHOLDERS and not (
                user_seg.startswith("<") and user_seg.endswith(">")
            ):
                findings.append(f"{rel_path}:{lineno}: ruta personal Windows detectada ({match.group(0)})")

        for match in UNIX_USER_PATH_RE.finditer(line):
            user_seg = match.group(1).strip().lower()
            if user_seg not in ALLOWED_PATH_PLACEHOLDERS and not (
                user_seg.startswith("<") and user_seg.endswith(">")
            ):
                findings.append(f"{rel_path}:{lineno}: ruta personal Unix detectada ({match.group(0).strip()})")

        if lower_terms:
            line_lower = line.lower()
            for raw_term, term_lower in lower_terms:
                if term_lower in line_lower:
                    findings.append(f"{rel_path}:{lineno}: termino prohibido '{raw_term}'")

    return findings


def git_files(repo_root: Path, staged: bool) -> list[str]:
    args = ["diff", "--cached", "--name-only", "--diff-filter=ACM"] if staged else ["ls-files"]
    res = subprocess.run(
        ["git", "-C", str(repo_root), *args],
        capture_output=True,
        text=True,
        check=False,
    )
    if res.returncode != 0:
        raise RuntimeError(res.stderr.strip() or "Error ejecutando git")
    return [line.strip() for line in res.stdout.splitlines() if line.strip()]


def read_target_text(repo_root: Path, rel_path: str, staged: bool) -> str | None:
    if staged:
        res = subprocess.run(
            ["git", "-C", str(repo_root), "show", f":{rel_path}"],
            capture_output=True,
            check=False,
        )
        if res.returncode != 0:
            return None
        return res.stdout.decode("utf-8", errors="ignore")
    full = repo_root / rel_path
    if not full.is_file():
        return None
    return full.read_text(encoding="utf-8", errors="ignore")


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description="Escanea archivos rastreados/staged buscando fugas.")
    parser.add_argument("--staged", action="store_true", help="Escanea solo cambios staged en Git.")
    parser.add_argument("--extra-terms-file", type=Path, default=None, help="Archivo con terminos prohibidos.")
    args = parser.parse_args()

    extra_terms = load_extra_terms(
        extra_terms_file=args.extra_terms_file,
        local_config_path=repo_root / ".ai-config.local.json",
    )

    all_findings: list[str] = []
    for rel_path in git_files(repo_root, staged=args.staged):
        if rel_path == "scripts/check-leaks.py" or rel_path == "tests/test_check_leaks.py":
            continue
        text = read_target_text(repo_root, rel_path, staged=args.staged)
        if text is None:
            all_findings.extend(scan_path(rel_path))
        else:
            all_findings.extend(scan_text(rel_path, text, extra_terms=extra_terms))

    if all_findings:
        print("[FAIL] Se detectaron posibles fugas en el repositorio:", file=sys.stderr)
        for item in all_findings:
            print(f"  - {item}", file=sys.stderr)
        return 1

    print("[OK] Sin fugas detectadas.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
