---
trigger: model_decision
description: "Use when creating, checking, naming, or reviewing Git branches, pull requests, or GitFlow repository structure."
---

# Estructura y nomenclatura GitFlow (Árbol Permanente)

- **Ramas permanentes:**
  - `main` o `master`: código estable de producción (solo recibe merges desde `develop` vía `release/*` o `hotfix/*`).
  - `develop`: rama de integración continua (recibe los merges/PRs `--no-ff` de `feature/*` y `fix/*`).
- **Ramas con prefijo obligatorio (se conservan tras el merge):**
  - `feature/<nombre-corto>` (o `feature/#<ticket>-<nombre>`): nace de `develop` y se fusiona en `develop`.
  - `fix/<nombre-corto>` o `bugfix/<nombre-corto>`: corrección sobre `develop`; nace de `develop` y se fusiona en `develop`.
  - `release/<version>`: preparación de versión; nace de `develop` y se fusiona en `main`/`master` y `develop`.
  - `hotfix/<nombre-corto>`: corrección urgente en producción; nace de `main`/`master` y se fusiona en `main`/`master` y `develop`.
- **Árbol permanente (sin eliminaciones ni reescritura):**
  - Nombres en minúsculas (`kebab-case` o `snake_case`, sin espacios).
  - **PROHIBIDO** eliminar ramas pasadas (`git branch -d/-D`, `git push origin --delete`, `gh pr merge --delete-branch`) ni hacer *squash*/*force push*: todas las ramas (`base_*`, `anhadir_auth`, `feature/*`, etc.) se conservan intactas en local y en `origin` tras fusionarse.
- **Límite de ejecución:** si está activa una regla corporativa de bloqueo Git (capa `work/`), limita tus comprobaciones a lectura (`status`, `branch`, `log`, `diff`) y facilita los comandos al usuario. En entornos personales (sin `work/`), puedes crear ramas y commits respetando el árbol permanente y pidiendo confirmación antes de `push` o `merge` hacia `develop`/`main`.
