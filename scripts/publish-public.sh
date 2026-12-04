#!/usr/bin/env bash
# Publica una instantanea limpia (sin historial privado ni work/local) hacia el repositorio espejo publico.
set -euo pipefail

REMOTE_URL=""
MSG="chore(release): public snapshot $(date '+%Y-%m-%d %H:%M')"
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --remote-url) REMOTE_URL="$2"; shift 2 ;;
    --message)    MSG="$2"; shift 2 ;;
    --dry-run)    DRY_RUN=1; shift ;;
    -h|--help)
      echo "Uso: ./scripts/publish-public.sh [--remote-url URL] [--message MSG] [--dry-run]"
      exit 0
      ;;
    *) echo "Opcion desconocida: $1" >&2; exit 1 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
CFG_PATH="$REPO_ROOT/.ai-config.local.json"
PUB_GIT_NAME=""
PUB_GIT_EMAIL=""

if [[ -s "$CFG_PATH" ]] && command -v python3 >/dev/null 2>&1; then
  [[ -z "$REMOTE_URL" ]] && REMOTE_URL="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1])).get('publicRemoteUrl','') or '')" "$CFG_PATH" 2>/dev/null || true)"
  PUB_GIT_NAME="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1])).get('publicGitName','') or '')" "$CFG_PATH" 2>/dev/null || true)"
  PUB_GIT_EMAIL="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1])).get('publicGitEmail','') or '')" "$CFG_PATH" 2>/dev/null || true)"
fi
if [[ (-z "$PUB_GIT_NAME" || -z "$PUB_GIT_EMAIL") ]] && command -v gh >/dev/null 2>&1; then
  GH_LOGIN="$(gh api user --jq '.login' 2>/dev/null || true)"
  GH_ID="$(gh api user --jq '.id' 2>/dev/null || true)"
  [[ -z "$PUB_GIT_NAME" && -n "$GH_LOGIN" ]] && PUB_GIT_NAME="$GH_LOGIN"
  [[ -z "$PUB_GIT_EMAIL" && -n "$GH_ID" && -n "$GH_LOGIN" ]] && PUB_GIT_EMAIL="${GH_ID}+${GH_LOGIN}@users.noreply.github.com"
fi
[[ -z "$PUB_GIT_NAME" ]] && PUB_GIT_NAME="PortfoliosLaro"
[[ -z "$PUB_GIT_EMAIL" ]] && PUB_GIT_EMAIL="PortfoliosLaro@users.noreply.github.com"
[[ -z "$REMOTE_URL" ]] && REMOTE_URL="https://github.com/PortfoliosLaro/ai-config-public.git"

if [[ -f "$REPO_ROOT/scripts/check-leaks.py" ]] && command -v python3 >/dev/null 2>&1; then
  echo "[Publish] Ejecutando check-leaks.py..."
  python3 "$REPO_ROOT/scripts/check-leaks.py"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

CLONED=0
if [[ "$DRY_RUN" -eq 0 ]] && git clone --depth 1 --branch main "$REMOTE_URL" "$TMP_DIR" >/dev/null 2>&1; then
  CLONED=1
else
  rm -rf "$TMP_DIR"/* "$TMP_DIR"/.[!.]* 2>/dev/null || true
  git -C "$TMP_DIR" init -b main >/dev/null
  [[ "$DRY_RUN" -eq 0 ]] && git -C "$TMP_DIR" remote add origin "$REMOTE_URL"
fi

find "$TMP_DIR" -mindepth 1 -maxdepth 1 ! -name '.git' -exec rm -rf {} +

COPIED=0
while IFS= read -r rel; do
  [[ -z "$rel" ]] && continue
  case "$rel" in
    work/*|local/*|.ai-config.local.json|README.public.md) continue ;;
  esac
  [[ ! -f "$REPO_ROOT/$rel" ]] && continue
  mkdir -p "$TMP_DIR/$(dirname "$rel")"
  cp "$REPO_ROOT/$rel" "$TMP_DIR/$rel"
  COPIED=$((COPIED + 1))
done < <(git -C "$REPO_ROOT" ls-files)

if [[ -f "$REPO_ROOT/README.public.md" ]]; then
  cp "$REPO_ROOT/README.public.md" "$TMP_DIR/README.md"
fi

echo "[Publish] Instantanea limpia preparada ($COPIED archivos) -> $REMOTE_URL"
if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[DryRun] Sin push al remoto. Historial en snapshot: 0 commits privados."
  exit 0
fi

git -C "$TMP_DIR" config --local user.name "$PUB_GIT_NAME"
git -C "$TMP_DIR" config --local user.email "$PUB_GIT_EMAIL"
git -C "$TMP_DIR" add -A
if [[ -z "$(git -C "$TMP_DIR" status --porcelain)" ]]; then
  echo "[OK] El repo publico ya esta al dia sin cambios pendientes."
  exit 0
fi

git -C "$TMP_DIR" commit -m "$MSG"
if [[ "$CLONED" -eq 1 ]]; then
  git -C "$TMP_DIR" push origin main
else
  git -C "$TMP_DIR" push -u origin main
fi
echo "[OK] Instantanea limpia publicada en $REMOTE_URL"
