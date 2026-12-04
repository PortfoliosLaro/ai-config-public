# Arquitectura y contexto de `ai-config`

Documento de referencia para agentes IA y mantenimiento futuro del repositorio `ai-config`. Resume las decisiones de diseño, la estructura multi-agente y las reglas operativas acordadas.

---

## 1. Propósito y principio rector

`ai-config` es la **fuente única de verdad** para las personalizaciones globales de agentes IA entre varios equipos (**Windows** y **Linux/CachyOS**) y varios clientes:
- **Gemini Antigravity** (IDE, extensión de VS Code y asistente integrado vía BYOA en Android Studio a partir de Rabbit 2).
- **GitHub Copilot** (VS Code / CLI).
- **Estándar Agent Skills (`~/.agents/skills/`)** (Android Studio sin BYOA, Codex CLI y clientes compatibles; sincronizado con `.ai-config-managed` sin tocar skills gestionadas por terceros como Azure, y omitido automáticamente si existe `~/.gemini` porque Antigravity ya lee `~/.agents/skills/` además de `migrated-settings/skills/`, lo que causaría duplicados y perdería el filtrado `<!-- target:gemini -->`).

Nunca se versionan `~/.gemini` ni `~/.copilot` completos (contienen bases SQLite, cachés, locks y sesiones locales). Solo se versionan las personalizaciones limpias y portables.

---

## 2. Estructura del repositorio

```text
ai-config/
├── rules/           # Reglas .md (Antigravity: rules/*.md | Copilot: instructions/*.instructions.md)
├── skills/          # Skills portables en formato estándar SKILL.md
├── agents/          # Subagentes personalizados .md
├── hooks/           # Hooks separados por cliente: hooks/gemini/ y hooks/copilot/
├── mcps/            # Configuración MCP adaptada sin redundancias: mcps/gemini.json y mcps/copilot.json
├── plugins/         # Plugins propios de Antigravity (p. ej. copilot-awesome con skills portables)
├── android-studio/  # Skills especificas de Android Studio (se despliegan en ~/.android-studio/skills/ si existe ~/.android-studio)
├── manifests/       # Manifiestos declarativos de plugins externos (plugins.json) y vendoreados (vendored-plugins.json)
├── scripts/         # Utilidades de mantenimiento (p. ej. sync-vendored-plugins.py para GitHub Actions)
├── .github/         # Workflows de GitHub Actions (actualizacion semanal por PR de plugins vendoreados)
├── git/             # Plantilla de gitignore_global (fusionada de forma segura por sync)
├── docs/            # Documentación de arquitectura y decisiones (este documento)
├── work/            # (IGNORADA en .gitignore) Capa corporativa local de un equipo concreto
├── sync.ps1 / .sh   # Motor de despliegue, filtrado por cliente, backup, prune y auto-push
├── update-plugins.ps1 / .sh # Instalacion y actualizacion idempotente de plugins de marketplace (agy y copilot)
├── setup.ps1 / .sh  # Instalador todo-en-uno por SO (hooks, watcher, timers, alias, primer sync)
├── watch.ps1        # Observador en vivo (FileSystemWatcher con debounce 3s) para Windows
└── .gitattributes   # Fuerza LF en *.sh, *.md, *.json, *.py y *.yml (crítico entre Windows y Linux)
```

---

## 3. Reglas de privacidad y portabilidad

1. **Capa `local/` y `work/` estrictamente locales (precedencia `común < local < work`)**: ambas excluidas en `.gitignore`, junto con `.ai-config.local.json` (estado por máquina). En equipos donde existen, `sync` las fusiona en orden determinista; en equipos sin ellas, se omiten sin errores.
2. **Cero rastros locales en la capa común**: prohibido incluir rutas con nombre de usuario (`C:\Users\...`), nombres corporativos, binarios exclusivos de un SO o secretos en texto plano. Usar siempre `~`, `$HOME`, `%USERPROFILE%` y variables de entorno (`${VAR}`). El script `scripts/check-leaks.py` (hook `pre-commit` + CI) blinda `main` frente a fugas.
3. **Onboarding seguro en primer `setup` (`-Clean` / `--clean`)**: configura `gitMode` (`pull-only` por defecto para equipo/consumo, `pull-push` para propietario/fork) en `.ai-config.local.json`, evitando que compañeros disparen `push` automáticos hacia `origin`.
4. **Identidad Git local**: en equipos corporativos se configura `git config --local user.name` y `user.email` con la cuenta personal de GitHub para no mezclar identidades ni exponer correos laborales.

---

## 4. Filtrado inteligente por cliente y auditoría obligatoria

Antes de crear o editar cualquier regla, skill, agente, hook o MCP, el agente debe auditar en qué cliente aporta valor real y qué sería redundante:

- **En `rules/`, `skills/*/SKILL.md` y `agents/`**:
  - `targets: [gemini]` o `targets: [copilot]` en el *frontmatter* YAML excluye el elemento del otro cliente (y elimina la clave `targets:` al desplegar).
  - Bloques `<!-- target:gemini --> ... <!-- /target:gemini -->` y `<!-- target:copilot --> ... <!-- /target:copilot -->` adaptan secciones concretas dentro de un mismo archivo (p. ej. `mandatos-generales.md` y `mcp-contextual-routing.md`).
  - En Copilot, `trigger: always_on` se traduce a `applyTo: "**"` y `trigger: model_decision` se traduce dejando solo `description:` para conservar la carga bajo demanda (*progressive disclosure*).
- **Prevención de colisiones**: comprobar siempre si el cliente ya incluye un `.md` o skill nativa/de plugin (`GEMINI.md`, `AGENTS.md`, `copilot-instructions.md`, skills *builtin*) para no duplicar ni inutilizar reglas existentes.
- **Criterio de MCPs y Hooks actuales**:
  - **Gemini Antigravity**: solo `serena` en `mcps/gemini.json` (Context7, Chrome DevTools, subagente `browser`, terminal y lectura de PDF/media ya son nativos o plugins de Marketplace; la carga *lazy* de MCPs también es nativa, por lo que no lleva `mcp-context-router`).
  - **GitHub Copilot**: `oraios/serena`, `io.github.upstash/context7` (`${CONTEXT7_AUTHORIZATION}`) y `io.github.ChromeDevTools/chrome-devtools-mcp` en `mcps/copilot.json`, más `hooks/copilot/mcp-context-router.{json,cjs}` (sin GitKraken ni herramientas con rutas de Windows).

---

## 5. Automatización y concurrencia

- **Despliegue reactivo e inmediato**:
  - **Windows**: `setup.ps1` registra `AI-Config-Watch` (`watch.ps1`, *debounce* 3 s), `AI-Config-AutoSync` (inicio de sesión + cada 15 min) ejecutando `sync.ps1 -Pull -Push` y `AI-Config-UpdatePlugins` (semanal, lunes 09:00) ejecutando `update-plugins.ps1`. Acepta `-InstallDeps` (`uv`/`uvx` + comprobación `node`/`npx`) e `-InstallPlugins` (delega en `update-plugins.ps1 -InstallOnly` para instalar los plugins de `manifests/plugins.json` vía `agy` y `copilot`).
  - **Linux (CachyOS)**: `setup.sh` activa `ai-config-watch.path` (`systemd --user` + `inotify` sobre `rules/`, `skills/`, `agents/`, `hooks/`, `mcps/`, `plugins/`, `android-studio/`, `manifests/`, `git/`), `ai-config-sync.timer` (arranque + cada 15 min) ejecutando `sync.sh --pull --push` y `ai-config-plugins.timer` (semanal, lunes 09:00) ejecutando `update-plugins.sh`. Acepta `--install-deps` (`uv`/`uvx` + comprobación `node`/`npx`) y `--install-plugins` (delega en `update-plugins.sh --install-only`).
- **Actualización de plugins (públicos + corporativos locales)**:
  - **Plugins vendoreados públicos (`manifests/vendored-plugins.json`)**: la GitHub Action semanal `.github/workflows/update-vendored-plugins.yml` ejecuta `scripts/sync-vendored-plugins.py` y abre PR automática.
  - **Plugins externos de Marketplace (`manifests/plugins.json`) y corporativos locales (`work/manifests/`)**: `update-plugins.ps1` / `update-plugins.sh` instalan/actualizan los públicos y, si existen `work/manifests/plugins.json` o `work/manifests/vendored-plugins.json`, los ejecutan localmente desplegando cambios con `sync` local.
- **Memoria en capas y diagnóstico**:
  - `local/knowledge/` y `work/knowledge/` almacenan `tabula.md` e índices compactos `memory-index.md` desplegados como `zz-memory-index`; `scripts/sync-memory.{ps1,sh}` permite sincronizar `local/` con un repo privado aparte (`localRemoteUrl`).
  - `doctor.ps1` / `doctor.sh` (`ai-doctor`) verifica CLIs, variables MCP, hooks, tareas programadas y tamaño de índices de memoria.
- **Gitignore global**: `setup` comprueba `git config --global core.excludesfile` y lo configura por defecto en `~/.gitignore_global` si falta; `sync` añade de forma idempotente los patrones de `git/gitignore_global` que falten sin sobrescribir reglas previas del usuario.
- **Seguridad y limpieza**:
  - **Bloqueo de concurrencia**: `Local\AIConfigSyncLock` / `Local\AIConfigPluginsLock` (`Mutex`) en Windows y `flock` (`ai-config-sync.lock` / `ai-config-plugins.lock`) en Linux evitan colisiones.
  - **Limpieza de obsoletos**: `.ai-config-managed` en `~/.gemini/config/plugins/migrated-settings/`, `~/.copilot/`, `~/.agents/` (si aplica) y `~/.android-studio/` elimina automáticamente elementos borrados de `ai-config` sin tocar archivos ajenos ni plugins de terceros.
  - **Backup opcional**: `-Backup` / `--backup` guarda copia previa en `~/ai-config-backups/<fecha>/` antes de sobrescribir (recomendado en equipos con migraciones parciales previas).
  - **Límite para agentes IA**: los agentes solo ejecutan `sync.ps1` / `sync.sh` en modo local (sin `-Push`/`--push`); el auto-push queda exclusivamente a cargo de las tareas del sistema operativo o del usuario.
