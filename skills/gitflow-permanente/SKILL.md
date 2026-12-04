---
name: gitflow-permanente
description: "Reglas obligatorias de GitFlow con árbol permanente (prefijos feature/fix/release/hotfix, sin eliminaciones de ramas ni reescritura destructiva de historial) para todos los proyectos. Úsala SIEMPRE que trabajes con ramas Git, commits guiados, Pull Requests, merges a develop o releases a master/main."
---

# GitFlow de Árbol Permanente (Sin Eliminaciones)

Esta skill define el modelo estándar y obligatorio de gestión de ramas e historial en Git y GitHub para todos los proyectos del usuario.

> **Límite según entorno:** si está activa la capa corporativa `work/` (`bloqueo-git-escritura.md`), el agente **nunca ejecuta** los comandos de escritura de esta guía (`checkout`, `commit`, `push`, `pull`, `gh pr ...`): solo los facilita al usuario. En entornos personales (sin `work/`), puede crear ramas y commits locales, pidiendo siempre **confirmación explícita** antes de `git push` o `merge` hacia `develop`/`main`.

## Principio Central: Árbol Permanente de Avance Continuo

El historial de Git debe conservarse como un **árbol permanente de avances**, donde cada rama representa un hito o funcionalidad trazable de principio a fin:

1. **PROHIBIDO eliminar ramas pasadas:**
   - **NUNCA** ejecutes `git branch -d`, `git branch -D` ni `git push origin --delete <rama>`.
   - **NUNCA** pases el flag `--delete-branch` al cerrar o fusionar un Pull Request con `gh pr merge`.
   - Todas las ramas (`base_*`, `feature/*`, `fix/*`, etc.) deben permanecer intactas tanto en local como en `origin` después de fusionarse en `develop`.
2. **PROHIBIDO destruir o aplanar el historial:**
   - No uses `git push --force`, `git reset --hard` sobre commits compartidos ni *squash merges* que oculten los commits guiados de una rama.
   - Los merges hacia `develop` y hacia `master` deben preservar los commits de fusión (`--no-ff` o merge commit estándar de PR) para que la topología del grafo muestre claramente de dónde nació cada rama y cuándo se integró.

---

## Jerarquía de Ramas y Nomenclatura

```text
master (Raíz estable de producción / hitos consolidados)
  └── develop (Rama de integración continua)
        ├── base_inicial_front         (legado; se fusiona en develop y SE CONSERVA)
        ├── anhadir_auth               (legado; se fusiona en develop y SE CONSERVA)
        ├── feature/<nombre-corto>     (nace de develop, se fusiona en develop y SE CONSERVA)
        └── fix/<nombre-corto>         (nace de develop, se fusiona en develop y SE CONSERVA)
```

- **Prefijos obligatorios** (minúsculas, `snake_case` o `kebab-case`, sin espacios):
  - `feature/<nombre-corto>` (o `feature/#<ticket>-<nombre>`): nueva funcionalidad desde `develop`.
  - `fix/<nombre-corto>` o `bugfix/<nombre-corto>`: corrección de fallo sobre `develop`.
  - `release/<version>`: preparación de hito/versión desde `develop` hacia `master`/`main` y `develop`.
  - `hotfix/<nombre-corto>`: corrección urgente desde `master`/`main` hacia `master`/`main` y `develop`.

### 1. Inicio de una nueva funcionalidad (Rama Feature)
Cada nueva funcionalidad o bloque de trabajo nace siempre desde `develop` actualizado:
```bash
git checkout develop
git pull --ff-only origin develop
git checkout -b feature/<nombre-corto>
```

### 2. Desarrollo mediante Commits Guiados
- Avanza en la rama activa realizando commits atómicos y descriptivos (`feat(...)`, `fix(...)`, `chore(...)`), validando con el usuario cada paso cuando así lo solicite.
- Antes de cerrar la rama, sube todos los commits a `origin`:
```bash
git push -u origin feature/<nombre-corto>
```

### 3. Integración en `develop` (Pull Request / Merge sin borrar la rama)
- Abre un Pull Request desde `feature/<nombre-corto>` hacia `develop`:
```bash
gh pr create --base develop --head feature/<nombre-corto> --title "<título>" --body "<descripción>"
```
- Una vez fusionado el PR en `develop` (ya sea desde la web de GitHub o con `gh pr merge --merge` **sin** `--delete-branch`):
  1. Deja la rama `feature/<nombre-corto>` intacta en local y en `origin`.
  2. Cambia a `develop` y actualiza la referencia local:
```bash
git checkout develop
git pull --ff-only origin develop
```
  3. Desde ese `develop` actualizado, crea la siguiente rama cuando comience la próxima tarea.

### 4. Consolidación en `master` (Hitos / Releases)
- `master` (o `main`) actúa como la **raíz estable de todo el proyecto**.
- No se trabaja directamente sobre `master`.
- Solo cuando `develop` acumule un conjunto relevante y verificado de cambios (un hito o versión estable) y el usuario lo indique, se abrirá un PR o merge (`--no-ff`) desde `develop` hacia `master`, manteniendo igualmente todas las ramas previas intactas.
