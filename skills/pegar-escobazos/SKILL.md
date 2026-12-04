---
name: pegar-escobazos
description: Use when el usuario solicita aplicar de forma selectiva hallazgos de una revisión de activar-rumba, priorizar arreglos o transformar una revisión en cambios de código.
---

# pegar-escobazos

## Principio

Una revisión propone cambios; no autoriza por sí sola un parche concreto. No escribas archivos hasta que el usuario haya seleccionado los hallazgos y aprobado el diff exacto. La urgencia, «aplícalos todos» o una aprobación general no sustituyen esa última aprobación.

## Flujo

1. **Validar la fuente de hallazgos.** Usa la revisión de `activar-rumba` indicada (en el chat o en artefactos de sesión); si hay varias revisiones candidatas, pregunta cuál usar. Comprueba solo los archivos necesarios para verificar cada hallazgo. Si está resuelto, obsoleto o contradice cambios locales, explica la evidencia y pregunta antes de proponerlo. Si no quedan hallazgos accionables, informa y termina.
2. **Seleccionar hallazgos.**
   - Si el usuario ya enumeró explícitamente los identificadores exactos al invocar la skill (p. ej. `/pegar-escobazos H-01, H-02`), confirma esa selección directamente y pasa al paso 3.
   - Si no especificó identificadores concretos o dijo «todos», presenta identificador, prioridad, resumen y archivos afectados y pregunta para que el usuario elija uno, varios, todos o ninguno. No infieras la selección.
3. **Preparar una propuesta de solo lectura.**
   <!-- target:gemini -->
   Lanza un único subagente nuevo con `invoke_subagent` (`TypeName: "research"`), limitado a los hallazgos elegidos y sus archivos relevantes.
   <!-- /target:gemini -->
   <!-- target:copilot -->
   Lanza un único subagente nuevo de solo lectura, limitado a los hallazgos elegidos y sus archivos relevantes.
   <!-- /target:copilot -->
   Prohíbele escribir, iniciar otros agentes o inventariar el proyecto entero. Solicita aplicabilidad, conflictos con cambios locales, diff unificado exacto (secuencial sin solapamientos cuando varios hallazgos toquen el mismo archivo), pruebas afectadas y limitaciones. El diff debe proceder de la respuesta real de ese subagente: si falla o no puede completarlo, detente y no construyas un diff de sustitución.
4. **Mostrar y aprobar.** Enseña el diff completo y legible.
   <!-- target:gemini -->
   Pregunta con `ask_question`, por separado para cada parche, si se aprueba.
   <!-- /target:gemini -->
   <!-- target:copilot -->
   Pregunta con `ask_questions`, por separado para cada parche, si se aprueba.
   <!-- /target:copilot -->
   «Sí, aplica todos» o nombrar los IDs antes de ver el diff **no** cuenta como aprobación del parche. Rechaza los no aprobados. Si el usuario pide ajustes, vuelve a proponer y solicita aprobación del nuevo diff.
5. **Implementar solo lo aprobado.**
   <!-- target:gemini -->
   Tras la aprobación explícita, delega únicamente esos parches a un subagente nuevo mediante `invoke_subagent` (`TypeName: "self"`), acotado estrictamente a aplicar el diff aprobado.
   <!-- /target:gemini -->
   <!-- target:copilot -->
   Tras la aprobación explícita, delega únicamente esos parches a un subagente nuevo de implementación, acotado estrictamente a aplicar el diff aprobado.
   <!-- /target:copilot -->
   **Incluye siempre el diff unificado literal completo** de cada parche aprobado en el prompt del subagente (nunca un resumen) para evitar desviaciones. Pídele seguir el diff aprobado al pie de la letra, preservar cambios locales y detenerse si el estado real ya no coincide con la vista previa.
6. **Verificar e informar.** Comprueba el resultado (`git diff` de solo lectura sobre los archivos afectados) y ejecuta las pruebas Gradle pertinentes (`./gradlew testDebugUnitTest` / `./gradlew lintDebug`). Informa por hallazgo qué cambió, qué se omitió y qué pruebas se ejecutaron; distingue claramente fallos y limitaciones. No declares éxito sin salida verificable.

## Señales para detenerse

| Situación | Acción |
|---|---|
| Revisión ambigua o sin hallazgos accionables | Pregunta o informa; no edites. |
| Hallazgo ya resuelto o en conflicto con cambios locales | Expón la evidencia y pide decisión para ese hallazgo. |
| Propuesta con archivos o cambios no respaldados por hallazgos seleccionados | No la apliques; solicita una propuesta acotada o consulta al usuario. |
| Falla la propuesta de solo lectura o el estado real no coincide | Detente y explica el bloqueo; no prepares ni apliques un diff de sustitución. |
