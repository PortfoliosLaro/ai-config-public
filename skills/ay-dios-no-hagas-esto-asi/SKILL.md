---
name: ay-dios-no-hagas-esto-asi
description: "Úsala SOLO cuando el usuario la invoque explícitamente con /ay-dios-no-hagas-esto-asi o por nombre. Orquesta de principio a fin y de forma consecutiva todo el flujo personal (pagar-picarats -> montar-jaleo -> activar-rumba <-> pegar-escobazos -> lanzar-cuhete -> digamelon) sin que el usuario tenga que invocar cada fase manualmente."
---

# ay-dios-no-hagas-esto-asi

## Activación estricta

**NUNCA actives esta skill por iniciativa propia.** Úsala **únicamente** cuando el usuario la invoque de forma explícita con `/ay-dios-no-hagas-esto-asi` o nombrándola expresamente.

## Principio

Encadena de forma continua y ordenada todas las skills del flujo personal Android/Kotlin, leyendo y siguiendo las instrucciones de cada skill en su turno hasta el cierre, respetando únicamente las puertas de seguridad obligatorias (aprobación del plan, selección/aprobación de diffs en revisión y confirmación de `push`/`merge`).

## Secuencia consecutiva obligatoria

Ejecuta las fases en este orden exacto, anunciando brevemente cada transición de fase:

### Fase 1 — Análisis y diseño (`pagar-picarats`)
- Lee y ejecuta íntegramente `pagar-picarats`: detección de contexto, alineamiento de diseño, planificación orientada a bloques paralelos y revisión aislada en solo lectura.
- **Puerta obligatoria:** pide aprobación explícita del plan antes de escribir código fuente.

### Fase 2 — Implementación y verificación (`montar-jaleo`)
- Una vez aprobado el plan, lee y ejecuta `montar-jaleo` desde la creación de rama `feature/<slug>` e implementación (sin repetir preguntas ya resueltas en la Fase 1):
  <!-- target:gemini -->
  - usa enjambre (`swarm` con `workspace: "share"`) o subagentes paralelos (`invoke_subagent`) cuando haya >=2 bloques independientes;
  <!-- /target:gemini -->
  <!-- target:copilot -->
  - delega en subagentes paralelos por capas/módulos cuando haya >=2 bloques independientes;
  <!-- /target:copilot -->
  - ejecuta las verificaciones Gradle pertinentes (`testDebugUnitTest`, `lintDebug`, `assembleDebug`).

### Fase 3 — Bucle de calidad (`activar-rumba` ↔ `pegar-escobazos`)
- Lee y ejecuta `activar-rumba` en solo lectura para generar los hallazgos priorizados (`P0`/`P1`/`P2`).
- Si no hay hallazgos accionables, pasa directamente a la Fase 4.
- Si hay hallazgos, pasa a `pegar-escobazos` para que el usuario elija qué hallazgos aplicar y apruebe sus diffs; tras aplicarlos y verificarlos, pregunta si desea otra vuelta de `activar-rumba` o pasar ya a la Fase 4.

### Fase 4 — Despliegue y prueba en vivo (`lanzar-cuhete`)
- Lee y ejecuta `lanzar-cuhete` en modo debug seguro por defecto (Gradle + emulador/dispositivo vía `adb`/`android-cli` + `logcat`), verificando limpieza y tests unitarios al terminar.

### Fase 5 — Cierre y subida (`digamelon`)
- Lee y ejecuta `digamelon` para redactar el mensaje de commit (y descripción de PR en GitHub si aplica), ejecutar `git add`/`git commit` local si procede y pedir **confirmación explícita** antes de `git push` o `merge` hacia `develop`/`main`.

### Fase 6 — Retrospectiva opcional (`tabula`)
- Al cerrar todo el flujo, pregunta en una línea si desea ejecutar `/tabula` para registrar algún aprendizaje complejo; no la ejecutes sin confirmación expresa.

## Límites

- No saltes fases sin motivo ni omitas las lecturas de cada skill al llegar a su turno.
- No re-preguntes datos (rama base, alcance, objetivo) que ya quedaron confirmados en fases anteriores de la misma ejecución.
