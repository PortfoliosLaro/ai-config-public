#!/usr/bin/env bash
# Instala y actualiza de forma idempotente los plugins externos declarados en manifests/plugins.json.
set -euo pipefail

INSTALL_ONLY=0
DRY_RUN=0
NO_WORK=0

usage() {
  cat <<'EOF'
Uso: ./update-plugins.sh [--install-only] [--dry-run] [--no-work] [-h|--help]

  --install-only  Solo instala plugins y marketplaces faltantes sin actualizar los existentes.
  --dry-run       Muestra los comandos que se ejecutarian sin realizar cambios.
  --no-work       Omite work/manifests/.
  -h, --help      Muestra esta ayuda.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-only) INSTALL_ONLY=1; shift ;;
    --dry-run)      DRY_RUN=1; shift ;;
    --no-work)      NO_WORK=1; shift ;;
    -h|--help)      usage; exit 0 ;;
    *) echo "Opcion desconocida: $1" >&2; usage; exit 1 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MANIFEST="$SCRIPT_DIR/manifests/plugins.json"
WORK_MANIFEST="$SCRIPT_DIR/work/manifests/plugins.json"

# Evita ejecuciones concurrentes entre el timer semanal y llamadas manuales
if command -v flock >/dev/null 2>&1; then
  LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/ai-config-plugins.lock"
  exec 8>"$LOCK_FILE"
  if ! flock -w 15 8; then
    echo "[WARN] Otra actualizacion de plugins de ai-config esta en curso; se omite." >&2
    exit 0
  fi
fi

MANIFEST_ARGS=("$MANIFEST")
[[ "$NO_WORK" -eq 0 && -f "$WORK_MANIFEST" ]] && MANIFEST_ARGS+=("$WORK_MANIFEST")

if ! command -v python3 >/dev/null 2>&1; then
  echo "[WARN] Se requiere python3 para leer $MANIFEST; se omite gestion de plugins." >&2
  exit 0
fi

# --- 1. Gemini Antigravity (agy) ---
if command -v agy >/dev/null 2>&1 && agy --version >/dev/null 2>&1; then
  echo "[Plugins][agy] Comprobando plugins de Antigravity..."
  INSTALLED_AGY="$(agy plugin list --json 2>/dev/null || echo '[]')"
  while IFS= read -r target; do
    [[ -z "$target" ]] && continue
    pname="${target%%@*}"
    if printf '%s' "$INSTALLED_AGY" | python3 -c "import json,sys; data=json.load(sys.stdin); sys.exit(0 if any(p.get('name')==sys.argv[1] for p in data) else 1)" "$pname" 2>/dev/null; then
      continue
    fi
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[DryRun][agy] Instalaria: agy plugin install $target"
      continue
    fi
    echo "[Plugins][agy] Instalando $target..."
    agy plugin install "$target" || echo "[WARN] Error instalando $target en agy." >&2
  done < <(python3 -c "
import json, sys
items = []
for path in sys.argv[1:]:
    try:
        m = json.load(open(path, encoding='utf-8'))
        items.extend(m.get('gemini_marketplace_plugins', []))
    except Exception as e:
        print(f'[WARN] Error leyendo {path}: {e}', file=sys.stderr)
print('\n'.join(dict.fromkeys(items)))
" "${MANIFEST_ARGS[@]}")

  if [[ "$INSTALL_ONLY" -eq 0 ]]; then
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[DryRun][agy] Ejecutaria: agy plugin update"
    else
      echo "[Plugins][agy] Actualizando plugins instalados..."
      agy plugin update || echo "[WARN] Error actualizando plugins en agy." >&2
    fi
  fi
  echo "[OK] Plugins de Antigravity verificados."
else
  echo "[SKIP] CLI 'agy' no encontrado en PATH; se omite gestion de plugins de Antigravity."
fi

# --- 2. GitHub Copilot (copilot) ---
if command -v copilot >/dev/null 2>&1 && copilot --version >/dev/null 2>&1; then
  echo "[Plugins][copilot] Comprobando marketplaces y plugins de GitHub Copilot..."
  MP_LIST="$(copilot plugin marketplace list 2>/dev/null || true)"
  while IFS= read -r mp; do
    [[ -z "$mp" ]] && continue
    if printf '%s' "$MP_LIST" | grep -Fq "$mp"; then continue; fi
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[DryRun][copilot] Registraria marketplace: copilot plugin marketplace add $mp"
      continue
    fi
    echo "[Plugins][copilot] Registrando marketplace $mp..."
    copilot plugin marketplace add "$mp" || echo "[WARN] Error registrando marketplace $mp." >&2
  done < <(python3 -c "
import json, sys
items = []
for path in sys.argv[1:]:
    try:
        m = json.load(open(path, encoding='utf-8'))
        items.extend(m.get('copilot_marketplaces', []))
    except Exception as e:
        print(f'[WARN] Error leyendo {path}: {e}', file=sys.stderr)
print('\n'.join(dict.fromkeys(items)))
" "${MANIFEST_ARGS[@]}")

  if [[ "$INSTALL_ONLY" -eq 0 ]]; then
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[DryRun][copilot] Ejecutaria: copilot plugin marketplace update"
    else
      echo "[Plugins][copilot] Refrescando catalogos de marketplaces..."
      copilot plugin marketplace update || echo "[WARN] Error refrescando marketplaces en copilot." >&2
    fi
  fi

  COPILOT_LIST="$(copilot plugin list 2>/dev/null || true)"
  while IFS= read -r target; do
    [[ -z "$target" ]] && continue
    if [[ "$target" == *"@"* ]]; then
      check_key="$target"
    else
      check_key="${target##*/}"
    fi
    if printf '%s' "$COPILOT_LIST" | grep -Fq "$check_key"; then continue; fi
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[DryRun][copilot] Instalaria: copilot plugin install $target"
      continue
    fi
    echo "[Plugins][copilot] Instalando $target..."
    copilot plugin install "$target" || echo "[WARN] Error instalando $target en copilot." >&2
  done < <(python3 -c "
import json, sys
items = []
for path in sys.argv[1:]:
    try:
        m = json.load(open(path, encoding='utf-8'))
        cp = m.get('copilot_plugins', {})
        items += [f'{p}@awesome-copilot' for p in cp.get('awesome_copilot', [])]
        items += [f'{p}@awesome-copilot' for p in m.get('copilot_ui_plugins_optional', [])]
        items += [f'{p}@superpowers-marketplace' for p in cp.get('superpowers_marketplace', [])]
        items += cp.get('direct', [])
    except Exception as e:
        print(f'[WARN] Error leyendo {path}: {e}', file=sys.stderr)
print('\n'.join(dict.fromkeys(items)))
" "${MANIFEST_ARGS[@]}")

  if [[ "$INSTALL_ONLY" -eq 0 ]]; then
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[DryRun][copilot] Ejecutaria: copilot plugin update --all"
    else
      echo "[Plugins][copilot] Actualizando plugins instalados..."
      copilot plugin update --all || echo "[WARN] Error actualizando plugins en copilot." >&2
    fi
  fi
  echo "[OK] Plugins de GitHub Copilot verificados."
else
  echo "[SKIP] CLI 'copilot' no encontrado en PATH; se omite gestion de plugins de Copilot."
fi

# --- 3. Plugins vendoreados corporativos locales (work/manifests/vendored-plugins.json) ---
WORK_VENDORED_MANIFEST="$SCRIPT_DIR/work/manifests/vendored-plugins.json"
VENDORED_SCRIPT="$SCRIPT_DIR/scripts/sync-vendored-plugins.py"
if [[ "$NO_WORK" -eq 0 && -f "$WORK_VENDORED_MANIFEST" && -f "$VENDORED_SCRIPT" ]]; then
  echo "[Plugins][work] Sincronizando plugins vendoreados corporativos..."
  PY_ARGS=("$VENDORED_SCRIPT" "--repo-root" "$SCRIPT_DIR" "--manifest" "$WORK_VENDORED_MANIFEST" "--exit-code-on-change")
  [[ "$DRY_RUN" -eq 1 ]] && PY_ARGS+=("--dry-run")
  set +e
  python3 "${PY_ARGS[@]}"
  PY_CODE=$?
  set -e
  if [[ "$PY_CODE" -eq 2 && "$DRY_RUN" -eq 0 ]]; then
    echo "[Plugins][work] Cambios detectados en work/; desplegando localmente..."
    bash "$SCRIPT_DIR/sync.sh"
  elif [[ "$PY_CODE" -ne 0 && "$PY_CODE" -ne 2 ]]; then
    echo "[WARN] Actualizacion de plugins vendoreados locales finalizo con advertencias (codigo $PY_CODE)." >&2
  fi
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[DryRun] Simulacion completada sin ejecutar cambios."
fi
