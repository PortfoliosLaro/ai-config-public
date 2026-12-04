#!/usr/bin/env bash
# Sincroniza rules, skills, agents, hooks, mcps y plugins desde ai-config hacia Gemini Antigravity y GitHub Copilot en Linux/macOS.
set -euo pipefail

NO_WORK=0
DO_PULL=0
DRY_RUN=0
DO_BACKUP=0
DO_PUSH=0
FORCE_PUSH=0
COMMIT_MSG="chore(ai-config): auto-sync $(date '+%Y-%m-%d %H:%M')"

usage() {
  cat <<'EOF'
Uso: ./sync.sh [--pull] [--push] [--message MSG] [--no-work] [--dry-run] [--backup] [-h|--help]

  --pull         Ejecuta 'git pull' antes de desplegar.
  --push         Si hay cambios comunes (fuera de work/), hace commit y push automatico.
  --message MSG  Mensaje de commit opcional al usar --push.
  --no-work      Excluye la carpeta work/ aunque exista localmente.
  --dry-run      Simula la sincronizacion sin escribir archivos.
  --backup       Guarda copia de seguridad en ~/ai-config-backups/<fecha> antes de sobrescribir.
  -h, --help     Muestra esta ayuda.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-work) NO_WORK=1; shift ;;
    --pull)       DO_PULL=1; shift ;;
    --push)       DO_PUSH=1; shift ;;
    --force-push) FORCE_PUSH=1; shift ;;
    --message) COMMIT_MSG="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --backup)  DO_BACKUP=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Opcion desconocida: $1" >&2; usage; exit 1 ;;
  esac
done

BACKUP_ROOT="$HOME/ai-config-backups/$(date +%Y%m%d-%H%M%S)"
backup_existing() {
  local target="$1"
  local area="$2"
  local rel="$3"
  [[ "$DO_BACKUP" -eq 0 || ! -e "$target" ]] && return 0
  local dest="$BACKUP_ROOT/$area/$rel"
  if [[ -n "$MEMORY_INDEX_TMP" ]]; then
  rm -f "$MEMORY_INDEX_TMP"
fi

if [[ "$DRY_RUN" -eq 0 && -n "$LOCAL_REMOTE_URL" && -f "$REPO_ROOT/scripts/sync-memory.sh" ]]; then
  bash "$REPO_ROOT/scripts/sync-memory.sh"
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[DryRun][Backup] Respaldaria: $target -> $dest"
    return 0
  fi
  mkdir -p "$(dirname "$dest")"
  cp -a "$target" "$dest"
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$SCRIPT_DIR"

# Evita ejecuciones concurrentes entre systemd path/timer y llamadas manuales
if command -v flock >/dev/null 2>&1; then
  LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/ai-config-sync.lock"
  exec 9>"$LOCK_FILE"
  if ! flock -w 15 9; then
    echo "[WARN] Otra sincronizacion de ai-config esta en curso; se omite." >&2
    exit 0
  fi
fi

LOCAL_ROOT="$REPO_ROOT/local"
USE_LOCAL=0
[[ -d "$LOCAL_ROOT" ]] && USE_LOCAL=1

WORK_ROOT="$REPO_ROOT/work"
USE_WORK=0
if [[ "$NO_WORK" -eq 0 && -d "$WORK_ROOT" ]]; then
  USE_WORK=1
fi

read_local_cfg_prop() {
  local key="$1"
  local def="$2"
  local cfg="$REPO_ROOT/.ai-config.local.json"
  [[ ! -s "$cfg" ]] && { echo "$def"; return 0; }
  if command -v python3 >/dev/null 2>&1; then
    python3 -c "import json,sys; d=json.load(open(sys.argv[1], encoding='utf-8')); print(d.get(sys.argv[2], sys.argv[3]) or sys.argv[3])" "$cfg" "$key" "$def" 2>/dev/null || echo "$def"
  else
    local val
    val="$(grep -E "\"$key\"[[:space:]]*:" "$cfg" | head -n1 | sed -E 's/.*"[^"]+"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/' || true)"
    echo "${val:-$def}"
  fi
}

GIT_MODE="$(read_local_cfg_prop "gitMode" "pull-push")"
LOCAL_REMOTE_URL="$(read_local_cfg_prop "localRemoteUrl" "")"

if [[ "$DO_PUSH" -eq 1 && "$GIT_MODE" == "pull-only" && "$FORCE_PUSH" -eq 0 ]]; then
  echo "[WARN] Modo 'pull-only' activo en .ai-config.local.json; se omite --push (usa --force-push para forzar)." >&2
  DO_PUSH=0
fi

HAS_GIT=0
[[ -d "$REPO_ROOT/.git" ]] && HAS_GIT=1
DID_COMMIT=0

if [[ "$DO_PUSH" -eq 1 && "$DRY_RUN" -eq 0 ]]; then
  if [[ "$HAS_GIT" -eq 1 ]]; then
    if [[ -n "$(git -C "$REPO_ROOT" status --porcelain)" ]]; then
      echo "[git] Guardando cambios locales de ai-config..."
      git -C "$REPO_ROOT" add -A
      git -C "$REPO_ROOT" commit -m "$COMMIT_MSG"
      DID_COMMIT=1
    fi
  else
    echo "[WARN] No existe repositorio Git en $REPO_ROOT; se omite --push." >&2
  fi
fi

if [[ "$DO_PULL" -eq 1 ]]; then
  if [[ "$HAS_GIT" -eq 1 ]]; then
    echo "[git] Ejecutando pull en $REPO_ROOT..."
    if [[ "$DO_PUSH" -eq 1 ]]; then
      git -C "$REPO_ROOT" pull --rebase --autostash
    else
      git -C "$REPO_ROOT" pull --ff-only
    fi
  else
    echo "[WARN] No existe repositorio Git en $REPO_ROOT; se omite --pull." >&2
  fi
fi

declare -A RULES=()
declare -A SKILLS=()
declare -A AGENTS=()
declare -A PLUGINS=()
declare -A ANDROID_STUDIO_SKILLS=()
declare -A GEMINI_HOOKS=()
declare -A COPILOT_HOOKS=()

collect_sources() {
  local root="$1"
  shopt -s nullglob
  if [[ -d "$root/rules" ]]; then
    for f in "$root/rules"/*.md; do
      [[ -f "$f" ]] && RULES["$(basename "$f")"]="$f"
    done
  fi
  if [[ -d "$root/skills" ]]; then
    for d in "$root/skills"/*; do
      [[ -d "$d" ]] && SKILLS["$(basename "$d")"]="$d"
    done
  fi
  if [[ -d "$root/agents" ]]; then
    for f in "$root/agents"/*.md; do
      [[ -f "$f" ]] && AGENTS["$(basename "$f")"]="$f"
    done
  fi
  if [[ -d "$root/plugins" ]]; then
    for d in "$root/plugins"/*; do
      [[ -d "$d" ]] && PLUGINS["$(basename "$d")"]="$d"
    done
  fi
  if [[ -d "$root/android-studio/skills" ]]; then
    for d in "$root/android-studio/skills"/*; do
      [[ -d "$d" ]] && ANDROID_STUDIO_SKILLS["$(basename "$d")"]="$d"
    done
  fi
  if [[ -d "$root/hooks/gemini" ]]; then
    for f in "$root/hooks/gemini"/*; do
      local bn="$(basename "$f")"
      [[ -f "$f" && "$bn" != ".gitkeep" ]] && GEMINI_HOOKS["$bn"]="$f"
    done
  fi
  if [[ -d "$root/hooks/copilot" ]]; then
    for f in "$root/hooks/copilot"/*; do
      local bn="$(basename "$f")"
      [[ -f "$f" && "$bn" != ".gitkeep" ]] && COPILOT_HOOKS["$bn"]="$f"
    done
  fi
  shopt -u nullglob
}

collect_sources "$REPO_ROOT"
if [[ "$USE_LOCAL" -eq 1 ]]; then
  collect_sources "$LOCAL_ROOT"
fi
if [[ "$USE_WORK" -eq 1 ]]; then
  collect_sources "$WORK_ROOT"
fi

target_allowed() {
  local src="$1"
  local target="$2"
  awk -v tgt="$target" '
    BEGIN { in_fm = 0; found = 0; allowed = 1 }
    { sub(/\r$/, "") }
    NR == 1 && $0 == "---" { in_fm = 1; next }
    in_fm && $0 == "---" { exit (allowed ? 0 : 1) }
    in_fm && $0 ~ /^[[:space:]]*targets:[[:space:]]*\[/ {
      found = 1
      line = tolower($0)
      sub(/^.*\[/, "", line)
      sub(/\].*$/, "", line)
      allowed = (index("," line ",", "," tgt ",") > 0 || line ~ ("(^|[[:space:],\"'\''])" tgt "([[:space:],\"'\'']|$)"))
      exit (allowed ? 0 : 1)
    }
    END { exit (allowed ? 0 : 1) }
  ' "$src"
}

format_markdown_for_target() {
  local src="$1"
  local item_name="$2"
  local target="$3"
  local is_rule="$4"
  local dest="$5"
  local other="copilot"
  [[ "$target" == "copilot" ]] && other="gemini"

  awk -v item_name="$item_name" -v tgt="$target" -v other="$other" -v is_rule="$is_rule" '
    BEGIN { in_fm = 0; always_on = 0; has_desc = 0; fm_count = 0; skip_other = 0; skip_blank = 0 }
    { sub(/\r$/, "") }
    NR == 1 && $0 == "---" { in_fm = 1; next }
    in_fm && $0 == "---" {
      in_fm = 0
      print "---"
      if (tgt == "copilot" && is_rule == 1 && always_on && !has_desc) {
        printf "description: \"Apply personal rule %s across all tasks.\"\n", item_name
      }
      for (i = 1; i <= fm_count; i++) {
        print fm_lines[i]
      }
      if (tgt == "copilot" && is_rule == 1 && always_on) {
        print "applyTo: \"**\""
      }
      print "---"
      print ""
      skip_blank = 1
      next
    }
    in_fm {
      if ($0 ~ /^[[:space:]]*targets:[[:space:]]*/) { next }
      if (tgt == "copilot" && is_rule == 1) {
        if ($0 ~ /^[[:space:]]*trigger:[[:space:]]*always_on[[:space:]]*$/) { always_on = 1; next }
        if ($0 ~ /^[[:space:]]*trigger:[[:space:]]*/) { next }
      }
      if ($0 ~ /^[[:space:]]*description:[[:space:]]*/) { has_desc = 1 }
      if ($0 !~ /^[[:space:]]*$/) {
        fm_count++
        fm_lines[fm_count] = $0
      }
      next
    }
    tgt == "agents" && $0 ~ /<!--[[:space:]]*target:(gemini|copilot)[[:space:]]*-->/ { skip_other = 1; next }
    tgt == "agents" && $0 ~ /<!--[[:space:]]*\/target:(gemini|copilot)[[:space:]]*-->/ { skip_other = 0; next }
    tgt != "agents" && $0 ~ ("<!--[[:space:]]*target:" other "[[:space:]]*-->") { skip_other = 1; next }
    tgt != "agents" && $0 ~ ("<!--[[:space:]]*/target:" other "[[:space:]]*-->") { skip_other = 0; next }
    skip_other { next }
    $0 ~ ("<!--[[:space:]]*/?target:" tgt "[[:space:]]*-->") { next }
    {
      if (skip_blank && $0 == "") { next }
      skip_blank = 0
      print
    }
  ' "$src" > "$dest"
}

mirror_dir() {
  local src="$1"
  local dest="$2"
  [[ "$DRY_RUN" -eq 1 ]] && return 0

  mkdir -p "$dest"
  if command -v rsync >/dev/null 2>&1; then
    rsync -a --delete "$src/" "$dest/"
  else
    rm -rf "$dest"
    mkdir -p "$(dirname "$dest")"
    cp -a "$src" "$dest"
  fi
}

prune_and_save_state() {
  local state_file="$1"
  local base_dir="$2"
  shift 2
  local current_items=("$@")

  declare -A current_map=()
  for item in "${current_items[@]}"; do
    [[ -n "$item" ]] && current_map["$item"]=1
  done

  if [[ -f "$state_file" ]]; then
    while IFS= read -r old_rel || [[ -n "$old_rel" ]]; do
      [[ -z "$old_rel" ]] && continue
      if [[ -z "${current_map[$old_rel]+x}" ]]; then
        local target="$base_dir/$old_rel"
        if [[ -e "$target" ]]; then
          if [[ -n "$MEMORY_INDEX_TMP" ]]; then
  rm -f "$MEMORY_INDEX_TMP"
fi

if [[ "$DRY_RUN" -eq 0 && -n "$LOCAL_REMOTE_URL" && -f "$REPO_ROOT/scripts/sync-memory.sh" ]]; then
  bash "$REPO_ROOT/scripts/sync-memory.sh"
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
            echo "[DryRun][Prune] Eliminaria: $target"
          else
            rm -rf "$target"
            echo "[Prune] Eliminado obsoleto: $old_rel"
          fi
        fi
      fi
    done < "$state_file"
  fi

  if [[ "$DRY_RUN" -eq 0 ]]; then
    if [[ ${#current_items[@]} -gt 0 ]]; then
      printf '%s\n' "${current_items[@]}" | LC_ALL=C sort -u > "$state_file"
    else
      : > "$state_file"
    fi
  fi
}

sync_global_gitignore() {
  local template_path="$REPO_ROOT/git/gitignore_global"
  [[ ! -f "$template_path" ]] && return 0

  local configured=""
  if command -v git >/dev/null 2>&1; then
    configured="$(git config --global --get core.excludesfile 2>/dev/null || true)"
  fi

  local target_path=""
  if [[ -n "$configured" ]]; then
    if [[ "$configured" == "~/"* ]]; then
      target_path="$HOME/${configured#\~/}"
    elif [[ "$configured" == "~" ]]; then
      target_path="$HOME"
    else
      target_path="$configured"
    fi
  else
    target_path="$HOME/.gitignore_global"
    echo "[WARN] core.excludesfile global no configurado. Ejecuta setup.sh o 'git config --global core.excludesfile $target_path'." >&2
  fi

  if [[ ! -f "$target_path" ]]; then
    if [[ -n "$MEMORY_INDEX_TMP" ]]; then
  rm -f "$MEMORY_INDEX_TMP"
fi

if [[ "$DRY_RUN" -eq 0 && -n "$LOCAL_REMOTE_URL" && -f "$REPO_ROOT/scripts/sync-memory.sh" ]]; then
  bash "$REPO_ROOT/scripts/sync-memory.sh"
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "[DryRun][Git] Crearia $target_path desde git/gitignore_global"
      return 0
    fi
    mkdir -p "$(dirname "$target_path")"
    cp "$template_path" "$target_path"
    echo "[OK] Gitignore global creado -> $target_path"
    return 0
  fi

  local missing=()
  while IFS= read -r raw_line || [[ -n "$raw_line" ]]; do
    local line
    line="$(printf '%s' "$raw_line" | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    [[ -z "$line" || "$line" == \#* ]] && continue
    if ! awk -v pat="$line" '
      { sub(/\r$/, ""); gsub(/^[[:space:]]+|[[:space:]]+$/, "") }
      $0 != "" && substr($0, 1, 1) != "#" && $0 == pat { found=1; exit }
      END { exit(found ? 0 : 1) }
    ' "$target_path"; then
      missing+=("$line")
    fi
  done < "$template_path"

  if [[ ${#missing[@]} -eq 0 ]]; then
    echo "[OK] Gitignore global actualizado -> $target_path"
    return 0
  fi

  if [[ -n "$MEMORY_INDEX_TMP" ]]; then
  rm -f "$MEMORY_INDEX_TMP"
fi

if [[ "$DRY_RUN" -eq 0 && -n "$LOCAL_REMOTE_URL" && -f "$REPO_ROOT/scripts/sync-memory.sh" ]]; then
  bash "$REPO_ROOT/scripts/sync-memory.sh"
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[DryRun][Git] Anadiria a $target_path: ${missing[*]}"
    return 0
  fi

  backup_existing "$target_path" "git" "$(basename "$target_path")"
  if [[ -s "$target_path" ]] && [[ -n "$(tail -c1 "$target_path" 2>/dev/null || true)" ]]; then
    printf '\n' >> "$target_path"
  fi
  if ! grep -Eq '^[[:space:]]*#[[:space:]]*ai-config[[:space:]]*$' "$target_path"; then
    printf '# ai-config\n' >> "$target_path"
  fi
  printf '%s\n' "${missing[@]}" >> "$target_path"
  echo "[OK] Gitignore global actualizado (+${#missing[@]} patrones) -> $target_path"
}

build_memory_index() {
  local tmp_file="$1"
  local has_content=0
  : > "$tmp_file"
  {
    printf '%s\n' "---"
    printf '%s\n' "trigger: always_on"
    printf '%s\n' "description: \"Indice compacto de aprendizajes previos de Tabula (auto-generado por ai-config).\""
    printf '%s\n\n' "---"
    printf '%s\n\n' "# Memoria tecnica activa"
    if [[ -s "$LOCAL_ROOT/knowledge/memory-index.md" ]]; then
      has_content=1
      printf '%s\n\n' "## Memoria personal (local)"
      cat "$LOCAL_ROOT/knowledge/memory-index.md"
      printf '\n\n'
    fi
    if [[ "$USE_WORK" -eq 1 && -s "$WORK_ROOT/knowledge/memory-index.md" ]]; then
      has_content=1
      printf '%s\n\n' "## Memoria corporativa (work)"
      cat "$WORK_ROOT/knowledge/memory-index.md"
      printf '\n'
    fi
  } > "$tmp_file"
  [[ "$has_content" -eq 1 ]]
}

MEMORY_INDEX_TMP=""
if build_memory_index "/tmp/ai-config-memory-index-$$.md"; then
  MEMORY_INDEX_TMP="/tmp/ai-config-memory-index-$$.md"
else
  rm -f "/tmp/ai-config-memory-index-$$.md"
fi

LOCAL_LABEL="no presente"
[[ "$USE_LOCAL" -eq 1 ]] && LOCAL_LABEL="ACTIVA"
WORK_LABEL="no presente/excluida"
[[ "$USE_WORK" -eq 1 ]] && WORK_LABEL="ACTIVA"

echo "Fuente: $REPO_ROOT (capa local/: $LOCAL_LABEL, capa work/: $WORK_LABEL)"
echo "Detectado: ${#RULES[@]} reglas, ${#SKILLS[@]} skills, ${#AGENTS[@]} agents, ${#PLUGINS[@]} plugins propios, ${#ANDROID_STUDIO_SKILLS[@]} skills Android Studio."

# --- Destino 1: Gemini Antigravity ---
GEMINI_ROOT="$HOME/.gemini"
if [[ -d "$GEMINI_ROOT" ]]; then
  PLUGIN_DIR="$GEMINI_ROOT/config/plugins/migrated-settings"
  GEMINI_RULES_DIR="$PLUGIN_DIR/rules"
  GEMINI_SKILLS_DIR="$PLUGIN_DIR/skills"
  GEMINI_AGENTS_DIR="$PLUGIN_DIR/agents"
  GEMINI_HOOKS_DIR="$PLUGIN_DIR/hooks"
  GEMINI_MANAGED=()

  if [[ "$DRY_RUN" -eq 0 ]]; then
    mkdir -p "$GEMINI_RULES_DIR" "$GEMINI_SKILLS_DIR"
    if [[ ! -f "$PLUGIN_DIR/plugin.json" ]]; then
      cat > "$PLUGIN_DIR/plugin.json" <<'EOF'
{
  "name": "migrated-settings",
  "displayName": "Personal AI Config",
  "version": "2.0.0",
  "description": "Reglas globales, skills, agentes y MCPs sincronizados desde ai-config."
}
EOF
    fi
  fi

  for name in "${!RULES[@]}"; do
    target_allowed "${RULES[$name]}" "gemini" || continue
    GEMINI_MANAGED+=("rules/$name")
    backup_existing "$GEMINI_RULES_DIR/$name" "gemini" "rules/$name"
    [[ "$DRY_RUN" -eq 0 ]] && format_markdown_for_target "${RULES[$name]}" "${name%.md}" "gemini" 1 "$GEMINI_RULES_DIR/$name"
  done

  for name in "${!SKILLS[@]}"; do
    skill_md="${SKILLS[$name]}/SKILL.md"
    if [[ -f "$skill_md" ]]; then
      target_allowed "$skill_md" "gemini" || continue
    fi
    GEMINI_MANAGED+=("skills/$name")
    backup_existing "$GEMINI_SKILLS_DIR/$name" "gemini" "skills/$name"
    mirror_dir "${SKILLS[$name]}" "$GEMINI_SKILLS_DIR/$name"
    if [[ "$DRY_RUN" -eq 0 && -f "$skill_md" ]]; then
      format_markdown_for_target "$skill_md" "$name" "gemini" 0 "$GEMINI_SKILLS_DIR/$name/SKILL.md"
    fi
  done

  for name in "${!AGENTS[@]}"; do
    target_allowed "${AGENTS[$name]}" "gemini" || continue
    GEMINI_MANAGED+=("agents/$name")
    backup_existing "$GEMINI_AGENTS_DIR/$name" "gemini" "agents/$name"
    if [[ "$DRY_RUN" -eq 0 ]]; then
      mkdir -p "$GEMINI_AGENTS_DIR"
      format_markdown_for_target "${AGENTS[$name]}" "${name%.md}" "gemini" 0 "$GEMINI_AGENTS_DIR/$name"
    fi
  done

  for name in "${!GEMINI_HOOKS[@]}"; do
    GEMINI_MANAGED+=("hooks/$name")
    backup_existing "$GEMINI_HOOKS_DIR/$name" "gemini" "hooks/$name"
    if [[ "$DRY_RUN" -eq 0 ]]; then
      mkdir -p "$GEMINI_HOOKS_DIR"
      cp "${GEMINI_HOOKS[$name]}" "$GEMINI_HOOKS_DIR/$name"
    fi
  done

  if [[ -n "$MEMORY_INDEX_TMP" ]]; then
    GEMINI_MANAGED+=("rules/zz-memory-index.md")
    [[ "$DRY_RUN" -eq 0 ]] && format_markdown_for_target "$MEMORY_INDEX_TMP" "zz-memory-index" "gemini" 1 "$GEMINI_RULES_DIR/zz-memory-index.md"
  fi

  if [[ -f "$REPO_ROOT/mcps/gemini.json" ]]; then
    backup_existing "$PLUGIN_DIR/mcp_config.json" "gemini" "mcp_config.json"
    [[ "$DRY_RUN" -eq 0 ]] && cp "$REPO_ROOT/mcps/gemini.json" "$PLUGIN_DIR/mcp_config.json"
  fi

  prune_and_save_state "$PLUGIN_DIR/.ai-config-managed" "$PLUGIN_DIR" "${GEMINI_MANAGED[@]}"

  for name in "${!PLUGINS[@]}"; do
    mirror_dir "${PLUGINS[$name]}" "$GEMINI_ROOT/config/plugins/$name"
  done

  echo "[OK] Gemini Antigravity sincronizado -> $PLUGIN_DIR"
else
  echo "[SKIP] No se encontro $GEMINI_ROOT"
fi

# --- Destino 2: GitHub Copilot ---
COPILOT_ROOT="$HOME/.copilot"
if [[ -d "$COPILOT_ROOT" ]]; then
  COPILOT_INSTR_DIR="$COPILOT_ROOT/instructions"
  COPILOT_SKILLS_DIR="$COPILOT_ROOT/skills"
  COPILOT_AGENTS_DIR="$COPILOT_ROOT/agents"
  COPILOT_HOOKS_DIR="$COPILOT_ROOT/hooks"
  COPILOT_MANAGED=()

  [[ "$DRY_RUN" -eq 0 ]] && mkdir -p "$COPILOT_INSTR_DIR" "$COPILOT_SKILLS_DIR"

  for name in "${!RULES[@]}"; do
    target_allowed "${RULES[$name]}" "copilot" || continue
    base="${name%.md}"
    instr_name="$base.instructions.md"
    COPILOT_MANAGED+=("instructions/$instr_name")
    backup_existing "$COPILOT_INSTR_DIR/$instr_name" "copilot" "instructions/$instr_name"
    [[ "$DRY_RUN" -eq 0 ]] && format_markdown_for_target "${RULES[$name]}" "$base" "copilot" 1 "$COPILOT_INSTR_DIR/$instr_name"
  done

  for name in "${!SKILLS[@]}"; do
    skill_md="${SKILLS[$name]}/SKILL.md"
    if [[ -f "$skill_md" ]]; then
      target_allowed "$skill_md" "copilot" || continue
    fi
    COPILOT_MANAGED+=("skills/$name")
    backup_existing "$COPILOT_SKILLS_DIR/$name" "copilot" "skills/$name"
    mirror_dir "${SKILLS[$name]}" "$COPILOT_SKILLS_DIR/$name"
    if [[ "$DRY_RUN" -eq 0 && -f "$skill_md" ]]; then
      format_markdown_for_target "$skill_md" "$name" "copilot" 0 "$COPILOT_SKILLS_DIR/$name/SKILL.md"
    fi
  done

  for name in "${!AGENTS[@]}"; do
    target_allowed "${AGENTS[$name]}" "copilot" || continue
    COPILOT_MANAGED+=("agents/$name")
    backup_existing "$COPILOT_AGENTS_DIR/$name" "copilot" "agents/$name"
    if [[ "$DRY_RUN" -eq 0 ]]; then
      mkdir -p "$COPILOT_AGENTS_DIR"
      format_markdown_for_target "${AGENTS[$name]}" "${name%.md}" "copilot" 0 "$COPILOT_AGENTS_DIR/$name"
    fi
  done

  for name in "${!COPILOT_HOOKS[@]}"; do
    COPILOT_MANAGED+=("hooks/$name")
    backup_existing "$COPILOT_HOOKS_DIR/$name" "copilot" "hooks/$name"
    if [[ "$DRY_RUN" -eq 0 ]]; then
      mkdir -p "$COPILOT_HOOKS_DIR"
      cp "${COPILOT_HOOKS[$name]}" "$COPILOT_HOOKS_DIR/$name"
    fi
  done

  if [[ -n "$MEMORY_INDEX_TMP" ]]; then
    COPILOT_MANAGED+=("instructions/zz-memory-index.instructions.md")
    [[ "$DRY_RUN" -eq 0 ]] && format_markdown_for_target "$MEMORY_INDEX_TMP" "zz-memory-index" "copilot" 1 "$COPILOT_INSTR_DIR/zz-memory-index.instructions.md"
  fi

  if [[ -f "$REPO_ROOT/mcps/copilot.json" ]]; then
    backup_existing "$COPILOT_ROOT/mcp-config.json" "copilot" "mcp-config.json"
    [[ "$DRY_RUN" -eq 0 ]] && cp "$REPO_ROOT/mcps/copilot.json" "$COPILOT_ROOT/mcp-config.json"
  fi

  prune_and_save_state "$COPILOT_ROOT/.ai-config-managed" "$COPILOT_ROOT" "${COPILOT_MANAGED[@]}"

  echo "[OK] GitHub Copilot sincronizado -> $COPILOT_ROOT"
else
  echo "[SKIP] No se encontro $COPILOT_ROOT"
fi

# --- Destino 3: Estandar Agent Skills (~/.agents/skills) ---
# Nota: Gemini Antigravity ya descubre ~/.agents/skills/ ademas de migrated-settings/skills/.
# Si existe ~/.gemini, se omite el despliegue en ~/.agents/skills/ (y se podan solo las gestionadas por ai-config)
# para evitar skills duplicadas en Antigravity y conservar el filtrado <!-- target:gemini -->.
AGENTS_ROOT="$HOME/.agents"
if [[ -d "$AGENTS_ROOT" ]]; then
  AGENTS_SKILLS_DIR="$AGENTS_ROOT/skills"
  AGENTS_MANAGED=()

  if [[ -d "$GEMINI_ROOT" ]]; then
    prune_and_save_state "$AGENTS_ROOT/.ai-config-managed" "$AGENTS_ROOT"
    echo "[SKIP] Agent Skills (~/.agents/skills) omitido porque Antigravity ya carga migrated-settings/skills/ (sin duplicados)."
  else
    [[ "$DRY_RUN" -eq 0 ]] && mkdir -p "$AGENTS_SKILLS_DIR"

    for name in "${!SKILLS[@]}"; do
      skill_md="${SKILLS[$name]}/SKILL.md"
      if [[ -f "$skill_md" ]]; then
        target_allowed "$skill_md" "agents" || continue
      fi
      AGENTS_MANAGED+=("skills/$name")
      backup_existing "$AGENTS_SKILLS_DIR/$name" "agents" "skills/$name"
      mirror_dir "${SKILLS[$name]}" "$AGENTS_SKILLS_DIR/$name"
      if [[ "$DRY_RUN" -eq 0 && -f "$skill_md" ]]; then
        format_markdown_for_target "$skill_md" "$name" "agents" 0 "$AGENTS_SKILLS_DIR/$name/SKILL.md"
      fi
    done

    prune_and_save_state "$AGENTS_ROOT/.ai-config-managed" "$AGENTS_ROOT" "${AGENTS_MANAGED[@]}"

    echo "[OK] Agent Skills estandar sincronizado -> $AGENTS_SKILLS_DIR"
  fi
else
  echo "[SKIP] No se encontro $AGENTS_ROOT"
fi

# --- Destino 4: Android Studio (~/.android-studio/skills) ---
ANDROID_STUDIO_ROOT="$HOME/.android-studio"
if [[ -d "$ANDROID_STUDIO_ROOT" ]]; then
  ANDROID_STUDIO_SKILLS_DIR="$ANDROID_STUDIO_ROOT/skills"
  ANDROID_STUDIO_MANAGED=()

  [[ "$DRY_RUN" -eq 0 ]] && mkdir -p "$ANDROID_STUDIO_SKILLS_DIR"

  for name in "${!ANDROID_STUDIO_SKILLS[@]}"; do
    ANDROID_STUDIO_MANAGED+=("skills/$name")
    backup_existing "$ANDROID_STUDIO_SKILLS_DIR/$name" "android-studio" "skills/$name"
    mirror_dir "${ANDROID_STUDIO_SKILLS[$name]}" "$ANDROID_STUDIO_SKILLS_DIR/$name"
  done

  prune_and_save_state "$ANDROID_STUDIO_ROOT/.ai-config-managed" "$ANDROID_STUDIO_ROOT" "${ANDROID_STUDIO_MANAGED[@]}"

  echo "[OK] Android Studio sincronizado -> $ANDROID_STUDIO_SKILLS_DIR"
else
  echo "[SKIP] No se encontro $ANDROID_STUDIO_ROOT"
fi

# --- Destino 5: Gitignore global (fusion segura) ---
sync_global_gitignore

if [[ "$DO_BACKUP" -eq 1 && "$DRY_RUN" -eq 0 && -d "$BACKUP_ROOT" ]]; then
  echo "[Backup] Copia guardada en -> $BACKUP_ROOT"
fi

if [[ "$DO_PUSH" -eq 1 && "$DRY_RUN" -eq 0 && "$HAS_GIT" -eq 1 ]]; then
  AHEAD="$(git -C "$REPO_ROOT" rev-list --count '@{u}..HEAD' 2>/dev/null || echo 0)"
  if [[ "$DID_COMMIT" -eq 1 || "$AHEAD" -gt 0 ]]; then
    echo "[git] Subiendo cambios de ai-config a GitHub..."
    git -C "$REPO_ROOT" push
  else
    echo "[git] Nada pendiente de subir a GitHub."
  fi
fi

if [[ -n "$MEMORY_INDEX_TMP" ]]; then
  rm -f "$MEMORY_INDEX_TMP"
fi

if [[ "$DRY_RUN" -eq 0 && -n "$LOCAL_REMOTE_URL" && -f "$REPO_ROOT/scripts/sync-memory.sh" ]]; then
  bash "$REPO_ROOT/scripts/sync-memory.sh"
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[DryRun] Simulacion completada sin escribir archivos."
fi
