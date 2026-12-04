# `ai-config` — Configuración centralizada multi-agente (Windows + Linux/macOS)

Conjunto portable de **reglas, skills, subagentes, hooks, MCPs y plugins** para sincronizar de forma unificada distintos clientes de agentes IA (**Gemini Antigravity**, **GitHub Copilot**, **Android Studio** y estándar `~/.agents/skills/`).

## Instalación rápida

### Linux (CachyOS / Arch / Ubuntu) / macOS
```bash
git clone https://github.com/PortfoliosLaro/ai-config-public.git "$HOME/ai-config"
bash "$HOME/ai-config/setup.sh" --install-deps --install-plugins
```

### Windows (PowerShell)
```powershell
git clone https://github.com/PortfoliosLaro/ai-config-public.git "$env:USERPROFILE\ai-config"
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\ai-config\setup.ps1" -InstallDeps -InstallPlugins
```

> Si solo quieres probar o consumir actualizaciones sin preguntas interactivas, añade `--non-interactive` (Linux/macOS) o `-NonInteractive` (Windows): configura por defecto el modo seguro **`pull-only`**.

### Opciones de `setup.sh` / `setup.ps1`

| Linux/macOS (`setup.sh`) | Windows (`setup.ps1`) | Efecto |
|---|---|---|
| `--install-deps` | `-InstallDeps` | Comprueba e instala `uv`/`uvx` (para MCPs como Serena) y verifica/instala `node`/`npx`. |
| `--install-plugins` | `-InstallPlugins` | Instala de forma idempotente los plugins declarados en `manifests/plugins.json` vía `agy` y `copilot`. |
| `--non-interactive` | `-NonInteractive` | Aplica configuración segura por defecto (`gitMode: pull-only`) sin preguntas. |
| `--clean` | `-Clean` | Respalda y limpia elementos gestionados previos y relanza el asistente de configuración local (`.ai-config.local.json`). |
| `--backup` | `-Backup` | Respalda en `~/ai-config-backups/<fecha>/` cualquier configuración previa antes de sobrescribir. |
| `--no-schedule` | `-NoSchedule` | Omite el registro de la sincronización periódica (15 min) y del observador en vivo. |
| `--no-profile` | `-NoProfileUpdate` | Omite añadir los comandos auxiliares al perfil de shell. |

## Qué configura `setup` automáticamente

- **Modo Git seguro por defecto (`pull-only`)**: en el asistente inicial puedes elegir `pull-only` (recomendado si consumes este repositorio directamente: solo hace `pull` y despliega en local) o `pull-push` (si trabajas sobre tu propio *fork*).
- **Despliegue por cliente**:
  - `~/.gemini/config/plugins/migrated-settings/` (Gemini Antigravity)
  - `~/.copilot/` (GitHub Copilot)
  - `~/.android-studio/skills/` (Android Studio, si existe)
  - `~/.agents/skills/` (solo cuando no existe `~/.gemini`, evitando duplicados en Antigravity)
- **Limpieza segura (`.ai-config-managed`)**: elimina elementos obsoletos gestionados por `ai-config` sin tocar skills ni plugins de terceros.
- **Actualización periódica y observador en vivo**: sincroniza cambios locales al instante y actualiza periódicamente el repositorio según tu `gitMode`.
- **Actualización semanal de plugins** (`update-plugins.sh` / `update-plugins.ps1`): mantiene al día los plugins declarados en `manifests/plugins.json`.
- **Comandos de shell**: `sync-ai`, `push-ai` (solo activo en modo `pull-push`), `update-ai-plugins`, `ai-doctor` y `sync-memory` en Bash, Zsh, Fish y PowerShell.
- **Guardarraíl anti-fugas (`pre-commit`)**: `scripts/check-leaks.py` bloquea secretos, rutas locales con usuario y archivos privados antes de cualquier commit.

## Personalización propia sin conflictos (`local/` y `work/`)

El repositorio admite dos capas locales ignoradas en `.gitignore` (con precedencia `común < local < work`) para que puedas adaptar reglas, skills, plugins o manifiestos sin modificar los archivos base:

- **`local/`**: personalizaciones propias de tu entorno o memoria (`local/knowledge/`). Opcionalmente puedes sincronizarla con un repositorio privado propio indicando `localRemoteUrl` durante `setup`.
- **`work/`**: overrides específicos de entorno corporativo o de trabajo (ver plantillas en [docs/work-example/manifests/](docs/work-example/manifests/)).

## Uso diario

- **Desplegar cambios locales a tus clientes**: `sync-ai`
- **Traer novedades del repositorio y desplegar**: `sync-ai --pull` (Linux/macOS) / `sync-ai -Pull` (Windows)
- **Instalar/actualizar plugins de Marketplace**: `update-ai-plugins` (admite `--dry-run` / `-DryRun` y `--install-only` / `-InstallOnly`)
- **Diagnóstico del entorno**: `ai-doctor` (ejecuta `doctor.sh` / `doctor.ps1`)
- **Simular sin escribir archivos**: `sync-ai --dry-run` / `sync-ai -DryRun`
- **Respaldar antes de sobrescribir**: añade `--backup` / `-Backup` a `setup` o `sync` (guardado en `~/ai-config-backups/<fecha>/`).
- **Si usas un *fork* propio (`gitMode: pull-push`)**: `sync-ai --pull --push` / `sync-ai -Pull -Push` o `push-ai "feat: mensaje"`.

## Estructura del repositorio

```text
ai-config/
├── rules/           # Reglas comunes (filtrado opcional por targets: y <!-- target:X -->)
├── skills/          # Skills comunes en formato SKILL.md
├── agents/          # Subagentes personalizados (filtrables por targets:)
├── hooks/           # Hooks separados por cliente (hooks/gemini/, hooks/copilot/)
├── mcps/            # Configuración MCP por cliente (mcps/gemini.json, mcps/copilot.json)
├── plugins/         # Plugins propios
├── android-studio/  # Skills técnicas específicas de Android Studio
├── manifests/       # Manifiestos de plugins externos (plugins.json) y vendoreados (vendored-plugins.json)
├── scripts/         # Utilidades de mantenimiento y validación anti-fugas
├── docs/            # Documentación de arquitectura y ejemplos de capa work/
├── setup.ps1 / .sh  # Instalador todo-en-uno
├── sync.ps1 / .sh   # Motor de despliegue y filtrado por cliente
├── doctor.ps1 / .sh # Diagnóstico del entorno
└── update-plugins.ps1 / .sh # Instalación y actualización de plugins
```

## Documentación de arquitectura

Consulta [docs/arquitectura-y-contexto.md](./docs/arquitectura-y-contexto.md) para el detalle completo de decisiones de diseño, filtrado por cliente y automatización.
