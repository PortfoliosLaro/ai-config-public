---
name: montar-jaleo
description: Use whenever el usuario solicita implementar una nueva feature, pantalla o plan de diseño (en artefactos de sesión o en el chat), incluso sin invocar explícitamente /montar-jaleo; si hay dudas sobre si aplica el ciclo completo, pregunta antes de empezar. Si aún no existe un plan confirmado y revisado, delega en pagar-picarats. Orquesta implementación (preferiblemente con enjambres/subagentes paralelos), rama GitFlow, verificación Gradle y despliegue/prueba opcional en emulador antes de pasar a activar-rumba.
---

# montar-jaleo

## Principio

Centraliza la ejecución de una feature o evolutivo desde un plan confirmado hasta dejar el cambio implementado en su rama GitFlow, compilado, verificado con tests y (si el usuario lo pide) probado en emulador/dispositivo, listo para el bucle de calidad `/activar-rumba` ↔ `/pegar-escobazos` y cierre con `/digamelon`. Si falta la fase previa de análisis y diseño, apóyate en `/pagar-picarats`. Nunca asumas requisitos, alcance ni rama base sin confirmación.

## Activación automática y criterio ante dudas

- **Activación sin invocación explícita:** activa esta skill automáticamente en cuanto sea inequívoco que el usuario pide implementar una nueva feature o plan de diseño, aunque no escriba `/montar-jaleo`.
- **Criterio ante dudas:** si no está claro si la petición corresponde al ciclo completo o a un ajuste puntual/consulta aislada, **pregunta explícitamente al usuario** antes de iniciar.

## Flujo de obra

### 1. Contexto y rama GitFlow (sin asumir)

- Verifica la rama actual y el estado del repositorio con Git (`git branch --show-current`, `git status --short`).
- Si falta confirmar el alcance o la rama base, pregunta antes de empezar:
  <!-- target:gemini -->
  Usa `ask_question` para confirmar el alcance y la rama base (p. ej. `develop`).
  <!-- /target:gemini -->
  <!-- target:copilot -->
  Usa `ask_questions` para confirmar el alcance y la rama base (p. ej. `develop`).
  <!-- /target:copilot -->
- En proyectos personales (sin bloqueo corporativo `work/`), si aún estás en `develop` o `main`, crea o cambia a la rama `feature/<slug>` correspondiente siguiendo `gitflow-ramas.md` (sin borrar ramas pasadas ni reescribir historial).

### 2. Fase previa de análisis y diseño (`pagar-picarats`, si aplica)

- Si todavía no existe un plan confirmado y revisado (o si el usuario pide diseñar antes de tocar código), **delega en `pagar-picarats` (`/pagar-picarats`)** para ejecutar el diseño con `grill-me`, la planificación y la revisión aislada.
- Detente al cerrar el plan y espera confirmación explícita del usuario antes de implementar.

### 3. Implementación (con enjambres o subagentes paralelos)

- Tras la confirmación explícita del usuario, usa el plan confirmado como guía de implementación:
  <!-- target:gemini -->
  - Si hay **2 o más bloques independientes** (p. ej. UI Compose, ViewModel/Domain, Data/Room o Tests), divide el trabajo en paralelo usando `swarm` (`workspace: "share"` para autores que editan en paralelo) o `invoke_subagent` (`TypeName: "self"`, `Workspace: "share"` cuando editen archivos distintos) coordinando la integración final en tu espacio de trabajo.
  - Si es una única pieza cohesiva o el usuario pide ejecución directa, implementa con un único subagente o directamente en la sesión principal.
  <!-- /target:gemini -->
  <!-- target:copilot -->
  Delega la implementación en subagentes por bloques independientes (UI Compose, Dominio/ViewModel, Data, Tests) cuando haya >=2 frentes paralelizables; si es un cambio pequeño y acoplado, impleméntalo directamente.
  <!-- /target:copilot -->
- **Calidad estructural:** respeta `diseno-reutilizacion-comentarios.md` (SOLID, funciones cortas, reutilización de composables y helpers existentes, cero código spaghetti). En los tests nuevos, reutiliza *helpers* privados para evitar montajes duplicados, evita *stubs* muertos, usa *imports* limpios y cubre los casos de borde reales (sentidos inversos, negativos, nulos/vacíos y normalización).
- Respeta estrictamente el alcance aprobado: no introduzcas cambios fuera de alcance, código muerto ni dependencias innecesarias.

### 4. Verificación real (Gradle)

- Antes de dar por cerrada la implementación, haz una poda rápida de simplicidad tanto en producción como en los tests nuevos: elimina auxiliares sobrantes, validaciones redundantes, duplicación en tests, *stubs* muertos y comentarios obvios.
- Ejecuta las comprobaciones pertinentes del proyecto Android/Kotlin:
  - `./gradlew testDebugUnitTest` (o el módulo afectado)
  - `./gradlew lintDebug` (y `detekt`/`ktlintCheck` si están configurados)
  - `./gradlew assembleDebug`
- Informa siempre del comando exacto ejecutado, el resultado observado y cualquier limitación real. Nunca afirmes que compila o pasa tests sin salida verificable.

### 5. Puente al ciclo de calidad, despliegue y cierre

- Al terminar la obra y verificar el estado (`git status --short`), sugiere continuar en orden con:
  1. `/activar-rumba` para revisión independiente (Kotlin/Compose/SOLID/seguridad);
  2. `/pegar-escobazos` para aplicar selectivamente los hallazgos aprobados (iterando con `/activar-rumba` hasta que decidas parar);
  3. `/lanzar-cuhete` para compilación final y prueba en emulador/dispositivo;
  4. `/digamelon` para commit y preparación de PR en GitHub;
  5. opcionalmente `/tabula` si hubo aprendizajes complejos para mejorar skills/reglas.

## Límites

- Pide confirmación explícita al usuario antes de `git push` o `merge` hacia `develop`/`main`, y nunca elimines ramas ni reescribas historial publicado (`gitflow-ramas.md`).
- No modifiques `.gitignore` para configuraciones personales de IA sin consultar antes al usuario.
