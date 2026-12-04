---
targets: [gemini]
trigger: model_decision
description: "Use when a task references a sibling folder, active/open document, or secondary project folder that is outside the terminal sandbox (PermissionDenied / UnauthorizedAccessException) in a multi-folder project."
---

# Trabajo en proyectos multi-carpeta cuando una carpeta queda fuera del sandbox

En proyectos con varias carpetas abiertas en el IDE (p. ej. frontend y backend en carpetas hermanas), la sesión puede recibir únicamente la primera carpeta en `Active Workspaces`, haciendo que el sandbox de terminal (`BypassSandbox: false`) devuelva `PermissionDenied` / `UnauthorizedAccessException` al acceder a las carpetas secundarias.

Cuando ocurra esto con una carpeta del proyecto (por ejemplo, visible en `Active Document`, `Other open documents` o mencionada por el usuario en la misma raíz de trabajo), **no detengas el flujo ni pidas al usuario reabrir el workspace**:

- **Lectura y edición de archivos**: usa directamente `read_file`, `edit_file` y `write_file` con la ruta absoluta de la carpeta secundaria, ya que no están limitadas por el montaje del sandbox de terminal.
- **Comandos de terminal (`git`, `rg`, `mvn`, etc.)**: si el acceso en sandbox falla por `PermissionDenied` / `UnauthorizedAccessException` sobre esa carpeta secundaria del proyecto, reintenta el comando concreto con `BypassSandbox: true` usando la ruta absoluta (p. ej. `git -C <ruta>` o `rg ... <ruta>`) manteniendo el mismo `toolSummary`, y continúa la tarea con normalidad.
- **Alcance mínimo**: mantén `BypassSandbox: false` para todo lo que opere en el workspace principal y aplica `BypassSandbox: true` solo a rutas pertenecientes al proyecto del usuario.
