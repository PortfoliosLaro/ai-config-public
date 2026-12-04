---
name: digamelon
description: Use when el usuario quiere generar el mensaje de commit y/o preparar el commit y Pull Request en GitHub al final de una feature o iteración de cambios, limitado a los cambios pendientes y respetando GitFlow.
---

# digamelon

## Propósito y límites

Redacta el mensaje de commit (y opcionalmente el resumen de Pull Request para GitHub) a partir de los cambios reales del repositorio. En entornos personales (sin bloqueo corporativo `work/`), puede ejecutar `git add` y `git commit` locales si el usuario lo solicita, pero **pide siempre confirmación explícita antes de `git push` o `merge` hacia `develop`/`main`**, y nunca borra ramas ni reescribe historial (`gitflow-ramas.md`).

## Recopilación de evidencia

1. Verifica que la ruta actual pertenece a un repositorio Git y consulta el estado actual:
   - `git branch --show-current`
   - `git status --short`
   - `git diff HEAD --stat` y `git diff HEAD` (si hay archivos nuevos sin rastrear relevantes, inspecciónalos para resumir su propósito).
   - `git log -n 10 --format="%h %s"` para identificar el estilo de commits del repositorio y no repetir puntos ya commiteados en la misma rama.
2. **Delimitación:** el mensaje debe describir exclusivamente los cambios pendientes desde `HEAD` (o el conjunto de la rama respecto a `develop` si el usuario pide un resumen de PR).
3. Excluye archivos personales o ignorados (artefactos temporales, configuraciones locales de IDE).

## Formato del mensaje de commit

Redacta en **español** siguiendo estilo claro y conciso (Conventional Commits si el repo lo usa, p. ej. `feat(ui): ...`, `fix(data): ...`; añade `#<issue>` solo si existe un issue de GitHub asociado):

```text
<tipo>(<ámbito opcional>): <Resumen breve y claro del objetivo principal en una línea>

- Se <punto clave 1>.
- Se <punto clave 2>.
```

## Ejecución controlada

1. Muestra primero el mensaje de commit propuesto (y la descripción de PR si el usuario pidió preparar PR).
2. Si el usuario confirma o pidió commitear en local, ejecuta `git add` selectivo de los archivos del proyecto y `git commit`.
3. Antes de ejecutar `git push` o abrir/fusionar un PR hacia `develop`/`main`, solicita **confirmación explícita** al usuario.
