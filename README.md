# `ai-config` — Configuración centralizada multi-agente (Windows + Linux/CachyOS)

Repositorio personal con la **fuente única de verdad** para reglas, skills y plugins propios de tus entornos de agentes IA (**Gemini Antigravity**, **GitHub Copilot**, **Android Studio** y estándar `~/.agents/skills/`).

## Estructura

```text
ai-config/
├── rules/           # Reglas comunes (con filtrado opcional targets: y <!-- target:X -->)
├── skills/          # Skills comunes en formato SKILL.md
├── agents/          # Subagentes personalizados (filtrables por targets:)
├── hooks/           # Hooks separados por cliente (hooks/gemini/, hooks/copilot/)
├── mcps/            # MCPs adaptados sin redundancias (mcps/gemini.json, mcps/copilot.json)
├── plugins/         # Plugins propios
├── android-studio/  # Skills técnicas exclusivas de Android Studio (sin duplicar skills/ comunes)
├── knowledge/       # Historial técnico personal de Tabula (knowledge/tabula.md)
├── docs/            # Documentación de arquitectura y decisiones (arquitectura-y-contexto.md)
├── manifests/       # Manifiestos de plugins externos (plugins.json) y vendoreados (vendored-plugins.json)
├── scripts/         # Utilidades de mantenimiento (sync-vendored-plugins.py)
├── .github/         # GitHub Action semanal que abre PR al actualizar plugins vendoreados
├── work/            # (Ignorada en .gitignore) Overrides locales corporativos (rules/, skills/, hooks/)
├── setup.ps1        # Instalador todo-en-uno para Windows
├── setup.sh         # Instalador todo-en-uno para Linux (CachyOS) / macOS
├── sync.ps1         # Despliegue + filtrado por cliente + prune (Windows)
├── sync.sh          # Despliegue + filtrado por cliente + prune (Linux/macOS)
├── update-plugins.ps1 # Instalacion y actualizacion de plugins de marketplace (Windows)
├── update-plugins.sh  # Instalacion y actualizacion de plugins de marketplace (Linux/macOS)
├── watch.ps1        # Observador en vivo para Windows
└── .gitattributes   # Garantiza finales de línea LF en scripts .sh, Markdown, JSON, Python y YAML
```

## Instalar en otro PC (2 pasos)

### Linux (CachyOS / Arch / Ubuntu)
```bash
git clone https://github.com/<TU-USUARIO>/ai-config.git "$HOME/ai-config"
bash "$HOME/ai-config/setup.sh" --install-deps --install-plugins
```

### Windows
```powershell
git clone https://github.com/<TU-USUARIO>/ai-config.git "$env:USERPROFILE\ai-config"
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\ai-config\setup.ps1" -InstallDeps -InstallPlugins
```

### Opciones de arranque disponibles en `setup.sh` / `setup.ps1`

| Opción Linux/macOS (`setup.sh`) | Opción Windows (`setup.ps1`) | Efecto |
|---|---|---|
| `--install-deps` | `-InstallDeps` | Comprueba e instala `uv`/`uvx` (para MCPs como Serena) y verifica/instala `node`/`npx`. |
| `--install-plugins` | `-InstallPlugins` | Instala de forma idempotente todos los marketplaces y plugins declarados en `manifests/plugins.json` vía `agy` y `copilot`. |
| `--clean` | `-Clean` | Respalda y limpia elementos gestionados previos y relanza el asistente de configuración inicial (`.ai-config.local.json`). |
| `--non-interactive` | `-NonInteractive` | Aplica configuración segura por defecto (`gitMode: pull-only`) sin preguntar. |
| `--backup` | `-Backup` | Respalda en `~/ai-config-backups/<fecha>/` cualquier configuración previa antes de sobrescribir. |
| `--no-schedule` | `-NoSchedule` | Omite el registro del timer/tarea programada de 15 min y del observador en vivo. |
| `--no-profile` | `-NoProfileUpdate` | Omite añadir `sync-ai` y `push-ai` al perfil de shell. |

Qué deja configurado automáticamente `setup.sh` / `setup.ps1`:
- **Observador en vivo** (`ai-config-watch.path` en CachyOS vía `inotify`; `AI-Config-Watch` en Windows): en cuanto guardas una regla, skill o plugin en `~/ai-config/`, despliega y sube a GitHub en segundos.
- **Auto-sync periódico (`--pull --push` / `-Pull -Push`)** al iniciar sesión y cada **15 min** (`systemd --user` en CachyOS; Tarea Programada en Windows) para recibir cambios hechos desde otros PCs.
- **Actualización semanal de plugins de Marketplace** (`ai-config-plugins.timer` en CachyOS; `AI-Config-UpdatePlugins` en Windows, lunes 09:00) ejecutando `update-plugins.sh` / `update-plugins.ps1` para instalar faltantes y actualizar los ya instalados vía `agy` y `copilot`.
- **Hook Git `post-merge`**: cualquier `git pull` manual sincroniza al instante.
- **Comandos `sync-ai`, `push-ai`, `update-ai-plugins`, `ai-doctor` y `sync-memory`** en Fish, Bash, Zsh y PowerShell.
- **Wizard de primer `setup` (y `-Clean` / `--clean`)**: configura `.ai-config.local.json` (modo `pull-only` seguro por defecto para compañeros o `pull-push` para propietario/fork, identidad Git local opcional, `CONTEXT7_AUTHORIZATION`, capa `work/` y remoto privado opcional para `local/`).
- **Guardarraíl anti-fugas (`pre-commit` + CI)**: `scripts/check-leaks.py` bloquea secretos, rutas personales reales y archivos de `work/`/`local/` antes de subir a GitHub.
- **Memoria en capas (`local/knowledge/` y `work/knowledge/`)**: `tabula` y `rules/auto-aprendizaje.md` consolidan lecciones en `tabula.md` + `memory-index.md` compacto desplegado automáticamente como `zz-memory-index`.
- **Actualización dual de plugins**: `update-plugins` gestiona `manifests/` (públicos) y, si existen en equipos corporativos, `work/manifests/` (ver plantillas en [docs/work-example/manifests/](docs/work-example/manifests/)).
- **Primer despliegue** en `~/.gemini`, `~/.copilot` y `~/.android-studio` (más `~/.agents/skills/` solo cuando no existe `~/.gemini`, evitando duplicados en Antigravity; con limpieza automática `.ai-config-managed` sin tocar skills ajenas como Azure).

> **Actualización de plugins vendoreados en `plugins/` (ej. `copilot-awesome`):** la GitHub Action semanal [`.github/workflows/update-vendored-plugins.yml`](.github/workflows/update-vendored-plugins.yml) sincroniza las skills declaradas en `manifests/vendored-plugins.json` desde sus repos origen y abre una Pull Request automática para revisión. Requiere tener habilitado **Settings → Actions → General → Allow GitHub Actions to create and approve pull requests** en GitHub.

## Uso diario

- **Desplegar cambios locales**: `sync-ai`
- **Bajar novedades de GitHub y desplegar**: `sync-ai --pull` (Linux) / `sync-ai -Pull` (Windows)
- **Sincronizar y subir automáticamente**: `sync-ai --pull --push` / `sync-ai -Pull -Push` (o `push-ai "feat: mensaje"`)
- **Instalar/actualizar plugins de Marketplace**: `update-ai-plugins` (admite `--dry-run` / `-DryRun` y `--install-only` / `-InstallOnly`)
- **Diagnóstico del entorno**: `ai-doctor` (ejecuta `doctor.ps1` / `doctor.sh`)
- **Sincronizar memoria personal (`local/`)**: `sync-memory` (si configuraste `localRemoteUrl`)
- **Publicar instantánea limpia en espejo público**: `./scripts/publish-public.sh` (Linux/macOS) / `.\scripts\publish-public.ps1` (Windows)
- **Simular sin escribir**: `sync-ai --dry-run` / `sync-ai -DryRun`
- **Hacer copia de seguridad antes de sobrescribir** (útil si el PC tenía una migración parcial previa): añade `--backup` (Linux) o `-Backup` (Windows) a `setup` o `sync`. Los respaldos se guardan en `~/ai-config-backups/<fecha>/`.

## Documentación de arquitectura

Consulta [docs/arquitectura-y-contexto.md](./docs/arquitectura-y-contexto.md) para el detalle completo de decisiones de diseño, filtrado por cliente (`targets:` / `<!-- target:X -->`) y automatización.
