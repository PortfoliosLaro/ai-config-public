#!/usr/bin/env bash
# Sincroniza la capa personal local/ (memoria y overrides personales) con su repositorio Git privado aparte.
set -euo pipefail

MSG="${1:-chore(memory): sync $(date '+%Y-%m-%d %H:%M')}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
LOCAL_ROOT="$REPO_ROOT/local"
CFG_PATH="$REPO_ROOT/.ai-config.local.json"

if [[ ! -s "$CFG_PATH" ]]; then
  echo "[SKIP] No existe .ai-config.local.json; sin remoto privado para local/."
  exit 0
fi

if command -v python3 >/dev/null 2>&1; then
  REMOTE_URL="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1])).get('localRemoteUrl','') or '')" "$CFG_PATH" 2>/dev/null || true)"
else
  REMOTE_URL="$(grep -E '"localRemoteUrl"[[:space:]]*:' "$CFG_PATH" | head -n1 | sed -E 's/.*"[^"]+"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/' || true)"
fi

if [[ -z "$REMOTE_URL" ]]; then
  echo "[SKIP] localRemoteUrl no configurado en .ai-config.local.json."
  exit 0
fi

mkdir -p "$LOCAL_ROOT/knowledge"

if [[ ! -d "$LOCAL_ROOT/.git" ]]; then
  echo "[Memory] Inicializando repo Git independiente en local/..."
  git -C "$LOCAL_ROOT" init >/dev/null
  git -C "$LOCAL_ROOT" remote add origin "$REMOTE_URL"
else
  EXISTING_REMOTE="$(git -C "$LOCAL_ROOT" remote get-url origin 2>/dev/null || true)"
  if [[ -z "$EXISTING_REMOTE" ]]; then
    git -C "$LOCAL_ROOT" remote add origin "$REMOTE_URL"
  elif [[ "$EXISTING_REMOTE" != "$REMOTE_URL" ]]; then
    git -C "$LOCAL_ROOT" remote set-url origin "$REMOTE_URL"
  fi
fi

UPSTREAM="$(git -C "$LOCAL_ROOT" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)"
if [[ -n "$UPSTREAM" ]]; then
  git -C "$LOCAL_ROOT" pull --rebase --autostash || {
    echo "[WARN] Fallo git pull --rebase en local/; revisa conflictos." >&2
    exit 1
  }
fi

if [[ -n "$(git -C "$LOCAL_ROOT" status --porcelain)" ]]; then
  git -C "$LOCAL_ROOT" add -A
  git -C "$LOCAL_ROOT" commit -m "$MSG"
  if [[ -z "$UPSTREAM" ]]; then
    git -C "$LOCAL_ROOT" push -u origin HEAD
  else
    git -C "$LOCAL_ROOT" push
  fi
else
  echo "[OK] Memoria local/ al dia."
fi
