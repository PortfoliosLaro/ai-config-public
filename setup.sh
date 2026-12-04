#!/usr/bin/env bash
# Configura este equipo Linux (CachyOS/Arch/etc.) o macOS para usar ai-config en un solo paso.
set -euo pipefail

NO_SCHEDULE=0
NO_PROFILE=0
DO_BACKUP=0
INSTALL_DEPS=0
INSTALL_PLUGINS=0
DO_CLEAN=0
NON_INTERACTIVE=0

for arg in "$@"; do
  case "$arg" in
    --no-schedule)     NO_SCHEDULE=1 ;;
    --no-profile)      NO_PROFILE=1 ;;
    --backup)          DO_BACKUP=1 ;;
    --install-deps)    INSTALL_DEPS=1 ;;
    --install-plugins) INSTALL_PLUGINS=1 ;;
    --clean)           DO_CLEAN=1 ;;
    --non-interactive) NON_INTERACTIVE=1 ;;
    -h|--help)
      echo "Uso: ./setup.sh [--no-schedule] [--no-profile] [--backup] [--install-deps] [--install-plugins] [--clean] [--non-interactive]"
      exit 0
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SYNC_SCRIPT="$SCRIPT_DIR/sync.sh"
UPDATE_PLUGINS_SCRIPT="$SCRIPT_DIR/update-plugins.sh"
LOCAL_CONFIG="$SCRIPT_DIR/.ai-config.local.json"
chmod +x "$SYNC_SCRIPT" "$SCRIPT_DIR/setup.sh" "$UPDATE_PLUGINS_SCRIPT"

# 0. Onboarding (primer setup o --clean)
GIT_MODE="pull-only"
if [[ "$DO_CLEAN" -eq 1 || ! -f "$LOCAL_CONFIG" ]]; then
  ENABLE_WORK=false
  [[ -d "$SCRIPT_DIR/work" ]] && ENABLE_WORK=true
  LOCAL_REMOTE_URL=""
  C7_STATUS="unset"
  [[ -n "${CONTEXT7_AUTHORIZATION:-}" ]] && C7_STATUS="configured-in-user-env"

  if [[ "$NON_INTERACTIVE" -eq 0 ]]; then
    echo ""
    echo "=== Configuracion inicial de ai-config ==="
    read -r -p "Modo Git: [1] pull-only (recomendado para equipo/consumo)  [2] pull-push (propietario/fork) [1]: " MODE_ANS
    [[ "$MODE_ANS" == "2" ]] && GIT_MODE="pull-push"

    if [[ -d "$SCRIPT_DIR/.git" ]]; then
      read -r -p "Git user.name local para ai-config (Enter para omitir): " GIT_NAME_ANS
      [[ -n "$GIT_NAME_ANS" ]] && git -C "$SCRIPT_DIR" config --local user.name "$GIT_NAME_ANS"
      read -r -p "Git user.email local para ai-config (Enter para omitir): " GIT_EMAIL_ANS
      [[ -n "$GIT_EMAIL_ANS" ]] && git -C "$SCRIPT_DIR" config --local user.email "$GIT_EMAIL_ANS"
    fi

    if [[ "$C7_STATUS" == "unset" ]]; then
      read -r -p "Token CONTEXT7_AUTHORIZATION opcional para Copilot MCP (Enter para omitir): " C7_ANS
      if [[ -n "$C7_ANS" ]]; then
        mkdir -p "$HOME/.config/ai-config"
        printf 'export CONTEXT7_AUTHORIZATION=%q\n' "$C7_ANS" > "$HOME/.config/ai-config/env.sh"
        chmod 600 "$HOME/.config/ai-config/env.sh"
        if command -v fish >/dev/null 2>&1 || [[ -d "$HOME/.config/fish" ]]; then
          mkdir -p "$HOME/.config/fish/conf.d"
          printf 'set -gx CONTEXT7_AUTHORIZATION %q\n' "$C7_ANS" > "$HOME/.config/fish/conf.d/ai-config-env.fish"
          chmod 600 "$HOME/.config/fish/conf.d/ai-config-env.fish"
        fi
        export CONTEXT7_AUTHORIZATION="$C7_ANS"
        C7_STATUS="configured-in-user-env"
        echo "[OK] CONTEXT7_AUTHORIZATION guardado en ~/.config/ai-config/env.sh (chmod 600)."
      fi
    fi

    read -r -p "Activar capa corporativa local 'work/' en este equipo? (s/N): " WORK_ANS
    if [[ "$WORK_ANS" =~ ^[sSyY] ]]; then
      ENABLE_WORK=true
      mkdir -p "$SCRIPT_DIR/work/rules" "$SCRIPT_DIR/work/skills" "$SCRIPT_DIR/work/plugins" "$SCRIPT_DIR/work/manifests" "$SCRIPT_DIR/work/knowledge"
    fi

    read -r -p "URL de repo privado opcional para sincronizar tu memoria 'local/' (Enter para omitir): " MEM_ANS
    if [[ -n "$MEM_ANS" ]]; then
      LOCAL_REMOTE_URL="$MEM_ANS"
      mkdir -p "$SCRIPT_DIR/local/knowledge"
    fi
  fi

  cat > "$LOCAL_CONFIG" <<EOF
{
  "gitMode": "$GIT_MODE",
  "autoWatch": true,
  "enableWork": $ENABLE_WORK,
  "localRemoteUrl": "$LOCAL_REMOTE_URL",
  "mcpEnv": {
    "CONTEXT7_AUTHORIZATION": "$C7_STATUS"
  }
}
EOF
  echo "[OK] Configuracion local guardada en .ai-config.local.json (gitMode=$GIT_MODE)."
else
  if command -v python3 >/dev/null 2>&1; then
    GIT_MODE="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1])).get('gitMode','pull-push'))" "$LOCAL_CONFIG" 2>/dev/null || echo 'pull-push')"
  else
    GIT_MODE="$(grep -E '"gitMode"[[:space:]]*:' "$LOCAL_CONFIG" | head -n1 | sed -E 's/.*"[^"]+"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/' || echo 'pull-push')"
  fi
fi

if [[ "$DO_CLEAN" -eq 1 ]]; then
  CLEAN_BACKUP="$HOME/ai-config-backups/clean-$(date +%Y%m%d-%H%M%S)"
  for base in "$HOME/.gemini/config/plugins/migrated-settings" "$HOME/.copilot" "$HOME/.agents" "$HOME/.android-studio"; do
    sf="$base/.ai-config-managed"
    [[ ! -f "$sf" ]] && continue
    while IFS= read -r rel; do
      [[ -z "$rel" ]] && continue
      if [[ -e "$base/$rel" ]]; then
        mkdir -p "$CLEAN_BACKUP/$(dirname "$rel")"
        cp -a "$base/$rel" "$CLEAN_BACKUP/$rel"
        rm -rf "$base/$rel"
      fi
    done < "$sf"
  done
  echo "[OK] Limpieza previa de --clean completada (respaldo en $CLEAN_BACKUP)."
fi

# 1. Hook Git post-merge
if [[ -d "$SCRIPT_DIR/.git" ]]; then
  mkdir -p "$SCRIPT_DIR/.git/hooks"
  cat > "$SCRIPT_DIR/.git/hooks/post-merge" <<EOF
#!/usr/bin/env bash
exec "$SYNC_SCRIPT"
EOF
  chmod +x "$SCRIPT_DIR/.git/hooks/post-merge"

  cat > "$SCRIPT_DIR/.git/hooks/pre-commit" <<EOF
#!/usr/bin/env bash
if command -v python3 >/dev/null 2>&1; then
  exec python3 "$SCRIPT_DIR/scripts/check-leaks.py" --staged
fi
exit 0
EOF
  chmod +x "$SCRIPT_DIR/.git/hooks/pre-commit"
  echo "[OK] Hooks Git post-merge y pre-commit instalados."
fi

# 2. systemd --user timer (cada 15 min) + path watcher (inmediato al guardar)
if [[ "$NO_SCHEDULE" -eq 0 ]] && command -v systemctl >/dev/null 2>&1; then
  USER_SYSTEMD="$HOME/.config/systemd/user"
  mkdir -p "$USER_SYSTEMD"

  SYNC_ARGS="--pull --push"
  [[ "$GIT_MODE" == "pull-only" ]] && SYNC_ARGS="--pull"

  cat > "$USER_SYSTEMD/ai-config-sync.service" <<EOF
[Unit]
Description=Sincroniza ai-config desde GitHub y despliega a Gemini/Copilot
After=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/bin/env bash "$SYNC_SCRIPT" $SYNC_ARGS
EOF

  cat > "$USER_SYSTEMD/ai-config-watch.service" <<EOF
[Unit]
Description=Despliega cambios locales de ai-config a Gemini/Copilot

[Service]
Type=oneshot
ExecStart=/usr/bin/env bash "$SYNC_SCRIPT"
EOF

  cat > "$USER_SYSTEMD/ai-config-sync.timer" <<EOF
[Unit]
Description=Sincronizacion automatica de ai-config al iniciar sesion y cada 15 min

[Timer]
OnStartupSec=15s
OnUnitActiveSec=15min
Persistent=true

[Install]
WantedBy=timers.target
EOF

  cat > "$USER_SYSTEMD/ai-config-watch.path" <<EOF
[Unit]
Description=Observa cambios locales en ai-config para sincronizar al instante

[Path]
PathChanged=$SCRIPT_DIR/rules
PathChanged=$SCRIPT_DIR/skills
PathChanged=$SCRIPT_DIR/agents
PathChanged=$SCRIPT_DIR/hooks
PathChanged=$SCRIPT_DIR/mcps
PathChanged=$SCRIPT_DIR/plugins
PathChanged=$SCRIPT_DIR/android-studio
PathChanged=$SCRIPT_DIR/manifests
PathChanged=$SCRIPT_DIR/git
Unit=ai-config-watch.service

[Install]
WantedBy=default.target
EOF

  cat > "$USER_SYSTEMD/ai-config-plugins.service" <<EOF
[Unit]
Description=Actualiza semanalmente los plugins externos declarados en manifests/plugins.json
After=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/bin/env bash "$UPDATE_PLUGINS_SCRIPT"
EOF

  cat > "$USER_SYSTEMD/ai-config-plugins.timer" <<EOF
[Unit]
Description=Actualizacion semanal de plugins de marketplace (agy y copilot)

[Timer]
OnCalendar=Mon *-*-* 09:00:00
Persistent=true

[Install]
WantedBy=timers.target
EOF

  systemctl --user daemon-reload
  systemctl --user enable --now ai-config-sync.timer ai-config-watch.path ai-config-plugins.timer
  echo "[OK] Timers (sync 15 min + plugins semanal) y observador en vivo (systemd .path) activados."
fi

# 3. Funciones sync-ai, push-ai y update-ai-plugins en Fish, Zsh y Bash
upsert_block() {
  local file="$1"
  local block="$2"
  mkdir -p "$(dirname "$file")"
  touch "$file"
  awk '
    /# >>> ai-config >>>/ { skip=1; next }
    /# <<< ai-config <<</ { skip=0; next }
    !skip { print }
  ' "$file" > "$file.tmp"
  printf '\n%s\n' "$block" >> "$file.tmp"
  mv "$file.tmp" "$file"
}

if [[ "$NO_PROFILE" -eq 0 ]]; then
  # Fish (por defecto en CachyOS)
  if command -v fish >/dev/null 2>&1 || [[ -d "$HOME/.config/fish" ]]; then
    FISH_BLOCK=$(cat <<'EOF'
# >>> ai-config >>>
function sync-ai
    bash "$HOME/ai-config/sync.sh" $argv
end
function push-ai
    set -l cfg "$HOME/ai-config/.ai-config.local.json"
    if test -f "$cfg"; and string match -q '*"gitMode"*"pull-only"*' (cat "$cfg" | string collect)
        echo "[WARN] Modo 'pull-only' activo en .ai-config.local.json; push-ai cancelado."
        return 1
    end
    set -l msg (test (count $argv) -gt 0; and echo "$argv"; or echo "chore: actualiza ai-config")
    bash "$HOME/ai-config/sync.sh"
    set -l dirty (git -C "$HOME/ai-config" status --porcelain | string collect)
    if test -n "$dirty"
        git -C "$HOME/ai-config" add .
        git -C "$HOME/ai-config" status -s
        git -C "$HOME/ai-config" commit -m "$msg"; and git -C "$HOME/ai-config" push
    else
        echo "[OK] Sin cambios pendientes para subir."
    end
end
function update-ai-plugins
    bash "$HOME/ai-config/update-plugins.sh" $argv
end
function ai-doctor
    bash "$HOME/ai-config/doctor.sh" $argv
end
function sync-memory
    bash "$HOME/ai-config/scripts/sync-memory.sh" $argv
end
# <<< ai-config <<<
EOF
)
    upsert_block "$HOME/.config/fish/config.fish" "$FISH_BLOCK"
    echo "[OK] Funciones 'sync-ai', 'push-ai' y 'update-ai-plugins' anadidas a Fish."
  fi

  # Bash / Zsh
  POSIX_BLOCK=$(cat <<'EOF'
# >>> ai-config >>>
sync-ai() { bash "$HOME/ai-config/sync.sh" "$@"; }
push-ai() {
  local cfg="$HOME/ai-config/.ai-config.local.json"
  if [[ -f "$cfg" ]] && grep -Eq '"gitMode"[[:space:]]*:[[:space:]]*"pull-only"' "$cfg"; then
    echo "[WARN] Modo 'pull-only' activo en .ai-config.local.json; push-ai cancelado." >&2
    return 1
  fi
  local msg="${1:-chore: actualiza ai-config}"
  bash "$HOME/ai-config/sync.sh"
  if [[ -n "$(git -C "$HOME/ai-config" status --porcelain)" ]]; then
    git -C "$HOME/ai-config" add .
    git -C "$HOME/ai-config" status -s
    git -C "$HOME/ai-config" commit -m "$msg" && git -C "$HOME/ai-config" push
  else
    echo "[OK] Sin cambios pendientes para subir."
  fi
}
update-ai-plugins() { bash "$HOME/ai-config/update-plugins.sh" "$@"; }
ai-doctor() { bash "$HOME/ai-config/doctor.sh" "$@"; }
sync-memory() { bash "$HOME/ai-config/scripts/sync-memory.sh" "$@"; }
[ -f "$HOME/.config/ai-config/env.sh" ] && . "$HOME/.config/ai-config/env.sh"
# <<< ai-config <<<
EOF
)
  [[ -f "$HOME/.bashrc" ]] && upsert_block "$HOME/.bashrc" "$POSIX_BLOCK" && echo "[OK] Funciones anadidas a ~/.bashrc."
  [[ -f "$HOME/.zshrc" ]] && upsert_block "$HOME/.zshrc" "$POSIX_BLOCK" && echo "[OK] Funciones anadidas a ~/.zshrc."
fi

# 3b. Gitignore global (core.excludesfile)
if command -v git >/dev/null 2>&1; then
  EXISTING_EXCLUDES="$(git config --global --get core.excludesfile 2>/dev/null || true)"
  if [[ -z "$EXISTING_EXCLUDES" ]]; then
    DEFAULT_GITIGNORE="$HOME/.gitignore_global"
    git config --global core.excludesfile "$DEFAULT_GITIGNORE"
    echo "[OK] Git config --global core.excludesfile configurado -> $DEFAULT_GITIGNORE"
  else
    echo "[OK] core.excludesfile ya configurado -> $EXISTING_EXCLUDES"
  fi
fi

# 4. Primera sincronizacion
if [[ "$DO_BACKUP" -eq 1 ]]; then
  "$SYNC_SCRIPT" --backup
else
  "$SYNC_SCRIPT"
fi

# 5. Dependencias de runtime para MCPs (opcional: --install-deps)
if [[ "$INSTALL_DEPS" -eq 1 ]]; then
  echo "[Deps] Comprobando dependencias de runtime para MCPs..."
  if ! command -v uvx >/dev/null 2>&1; then
    echo "[Deps] Instalando uv/uvx mediante el instalador oficial de Astral..."
    curl -LsSf https://astral.sh/uv/install.sh | sh
    export PATH="$HOME/.local/bin:$PATH"
  else
    echo "[OK] uv/uvx ya disponible."
  fi

  if ! command -v npx >/dev/null 2>&1; then
    echo "[WARN] No se encontro node/npx. Instalalo para MCPs basados en npx (p. ej. Arch/CachyOS: 'sudo pacman -S --needed nodejs npm' | macOS: 'brew install node')."
  else
    echo "[OK] node/npx ya disponible."
  fi
fi

# 6. Instalacion idempotente de plugins de Marketplace (opcional: --install-plugins)
if [[ "$INSTALL_PLUGINS" -eq 1 ]]; then
  if [[ -x "$UPDATE_PLUGINS_SCRIPT" ]]; then
    "$UPDATE_PLUGINS_SCRIPT" --install-only
  elif [[ -f "$UPDATE_PLUGINS_SCRIPT" ]]; then
    bash "$UPDATE_PLUGINS_SCRIPT" --install-only
  else
    echo "[WARN] No se encontro $UPDATE_PLUGINS_SCRIPT." >&2
  fi
fi

if [[ "$INSTALL_DEPS" -eq 0 || "$INSTALL_PLUGINS" -eq 0 ]]; then
  echo ""
  echo "[Info] Opciones adicionales de arranque en setup.sh:"
  [[ "$INSTALL_DEPS" -eq 0 ]]    && echo "  --install-deps     Comprueba e instala uv/uvx y verifica node/npx para MCPs."
  [[ "$INSTALL_PLUGINS" -eq 0 ]] && echo "  --install-plugins  Instala todos los plugins de manifests/plugins.json (agy y copilot)."
  echo "  --backup           Guarda copia previa en ~/ai-config-backups/ antes de sobrescribir."
  echo "  --no-schedule      Omite timer de 15 min y observador en vivo (systemd)."
  echo "  --no-profile       Omite anadir sync-ai y push-ai al perfil de shell."
fi
