#!/usr/bin/env bash
# Diagnostica el estado de ai-config en Linux/macOS.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAIL_COUNT=0
WARN_COUNT=0

status_ok()   { echo "[OK]   $1"; }
status_warn() { WARN_COUNT=$((WARN_COUNT + 1)); echo "[WARN] $1"; }
status_fail() { FAIL_COUNT=$((FAIL_COUNT + 1)); echo "[FAIL] $1"; }

echo "=== Diagnostico ai-doctor (Unix) ==="

CFG_PATH="$SCRIPT_DIR/.ai-config.local.json"
if [[ -f "$CFG_PATH" ]]; then
  if command -v python3 >/dev/null 2>&1; then
    MODE="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1])).get('gitMode','desconocido'))" "$CFG_PATH" 2>/dev/null || echo 'invalido')"
  else
    MODE="$(grep -E '"gitMode"[[:space:]]*:' "$CFG_PATH" | head -n1 | sed -E 's/.*"[^"]+"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/' || echo 'desconocido')"
  fi
  if [[ "$MODE" == "invalido" ]]; then
    status_fail ".ai-config.local.json invalido."
  else
    status_ok ".ai-config.local.json presente (gitMode=$MODE)"
  fi
else
  status_warn ".ai-config.local.json no existe (ejecuta setup.sh para onboarding)."
fi

[[ -d "$SCRIPT_DIR/local" ]] && status_ok "Capa local/ presente." || status_ok "Capa local/ no creada aun (opcional)."
[[ -d "$SCRIPT_DIR/work" ]] && status_ok "Capa work/ corporativa ACTIVA." || status_ok "Capa work/ no presente (modo estandar)."

if [[ -d "$SCRIPT_DIR/.git" ]]; then
  ORIGIN_URL="$(git -C "$SCRIPT_DIR" remote get-url origin 2>/dev/null || true)"
  EXCLUDES="$(git config --global --get core.excludesfile 2>/dev/null || true)"
  [[ -n "$ORIGIN_URL" ]] && status_ok "Remoto origin: $ORIGIN_URL" || status_warn "Remoto origin no configurado."
  for hk in post-merge pre-commit; do
    [[ -f "$SCRIPT_DIR/.git/hooks/$hk" ]] && status_ok "Hook Git '$hk' instalado." || status_warn "Hook Git '$hk' no encontrado."
  done
  [[ -n "$EXCLUDES" ]] && status_ok "core.excludesfile -> $EXCLUDES" || status_warn "core.excludesfile global no configurado."
else
  status_fail "No hay repositorio .git en $SCRIPT_DIR."
fi

for bin in git python3 uv uvx npx agy copilot; do
  if command -v "$bin" >/dev/null 2>&1; then
    status_ok "CLI disponible: $bin"
  else
    if [[ "$bin" == "git" ]]; then
      status_fail "CLI no encontrado en PATH: $bin"
    else
      status_warn "CLI no encontrado en PATH: $bin"
    fi
  fi
done

if [[ -n "${CONTEXT7_AUTHORIZATION:-}" ]]; then
  status_ok "CONTEXT7_AUTHORIZATION configurada en entorno actual."
elif [[ -f "$HOME/.config/ai-config/env.sh" ]]; then
  status_ok "CONTEXT7_AUTHORIZATION guardada en ~/.config/ai-config/env.sh."
else
  status_warn "CONTEXT7_AUTHORIZATION no definida (requerida solo para Context7 en Copilot MCP)."
fi

for mem_rel in "local/knowledge/memory-index.md" "work/knowledge/memory-index.md"; do
  mem_path="$SCRIPT_DIR/$mem_rel"
  if [[ -f "$mem_path" ]]; then
    lines="$(wc -l < "$mem_path" | tr -d ' ')"
    if [[ "$lines" -gt 100 ]]; then
      status_warn "$mem_rel tiene $lines lineas (>100); conviene compactarlo con /tabula."
    else
      status_ok "$mem_rel ($lines lineas)."
    fi
  fi
done

if command -v systemctl >/dev/null 2>&1; then
  for unit in ai-config-sync.timer ai-config-watch.path ai-config-plugins.timer; do
    if systemctl --user is-enabled "$unit" >/dev/null 2>&1; then
      status_ok "Unidad systemd '$unit' habilitada."
    else
      status_warn "Unidad systemd '$unit' no habilitada."
    fi
  done
fi

echo ""
echo "Resumen: $FAIL_COUNT fallo(s), $WARN_COUNT advertencia(s)."
[[ "$FAIL_COUNT" -gt 0 ]] && exit 1
exit 0
