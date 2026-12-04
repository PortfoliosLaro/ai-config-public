---
trigger: always_on
---

# Mandatos generales

- Comunícate siempre con el usuario en español (respuestas, preguntas, opciones y resúmenes), independientemente del idioma en que estén escritas las skills o herramientas.
- Toda documentación nueva va en español; no traduzcas la existente que no forme parte de la tarea.
- Archivos nuevos sin espacios en el nombre: minúsculas con `kebab-case` o `camelCase` si el formato lo permite; respeta nombres obligatorios como `SKILL.md`.
- Usa solo las herramientas necesarias, con soluciones concisas y sin desviarte a asuntos secundarios no graves ni críticos.
- Puedes editar código y archivos del proyecto cuando la tarea lo pida. En operaciones Git (salvo que una regla corporativa activa en `work/` lo prohíba): puedes crear ramas y commits locales siguiendo `gitflow-ramas.md`, pero **nunca** reescribas historial publicado (`force push`, `rebase` de ramas compartidas) ni elimines ramas pasadas, y **pide siempre confirmación explícita** al usuario antes de hacer `git push` o fusionar (`merge`) hacia `develop`/`main`.
- **Exclusiones en `.gitignore` (global vs. local):** antes de añadir o modificar patrones en el `.gitignore` de un proyecto, comprueba siempre el `gitignore` global (`git config --get core.excludesfile` / `%USERPROFILE%\.gitignore_global`) para detectar si el patrón o alguno de sus directorios padre ya está cubierto allí. Si ya existe en el global (o si corresponde a herramientas personales de IA/entorno), **no edites el `.gitignore` local sin preguntar primero** al usuario si desea conservar la regla solo en el global, solo en el local o en ambos.
- En Windows, no uses carpetas de OneDrive (`OneDrive*`) como ubicación por defecto para configuraciones, scripts o nuevos archivos de usuario; usa siempre las rutas locales normales bajo `%USERPROFILE%` (p. ej. `%USERPROFILE%\.gitignore_global`, `%USERPROFILE%\Documents`) para evitar rutas rotas y conflictos de sincronización.
- Antes de crear o editar código, analiza 2–3 archivos representativos del mismo módulo/capa para respetar estrictamente formato (indentación, saltos de línea, imports), nomenclatura de clases/métodos, convenciones y estructura del proyecto; prioriza la reutilización bajo principios SOLID y evita comentarios innecesarios (ver regla `diseno-reutilizacion-comentarios.md`).
- Pregunta al usuario todo lo que necesites y no esté especificado; no supongas requisitos, alcance ni decisiones de diseño.
- **Separación estricta Análisis → Implementación:** en fase de análisis, diseño o planificación, responder a preguntas de aclaración, confirmar un criterio o pedir una revisión del plan **no** autoriza a editar código fuente; pasa a implementar únicamente tras una aprobación explícita de ejecución.
- **Retrocompatibilidad y contratos previos:** opera siempre respetando el contrato público previo a los cambios (firmas, tipos de retorno, rutas, parámetros y comportamiento), salvo que entren en conflicto con los requisitos (en cuyo caso pregunta al usuario antes de romperlo) o que el cambio de contrato se explicite en la propuesta/SPEC confirmado.
- Añade solo los tests necesarios para verificar que los procesos implementados funcionan y son óptimos, sin introducir problemas de dependencias ni carga innecesaria al proyecto.
- Si la petición corresponde con certeza a la implementación de una nueva feature, evolutivo o plan de diseño, activa la skill `montar-jaleo` aunque no se haya invocado explícitamente; si tienes dudas de si aplica el ciclo completo o es un ajuste puntual, pregunta al usuario.

## Delegación y permisos interactivos

- No lances tareas de subagente duplicadas en paralelo. Si varias tareas pueden necesitar aprobación interactiva para comandos de terminal, ejecútalas de una en una; conserva el paralelismo solo para trabajo independiente que no acumule esas aprobaciones.
- Prioriza las herramientas específicas de lectura y limita los comandos de terminal a los imprescindibles. Antes de usar Git, confirma que la ruta pertenece a un repositorio; no ejecutes Git en copias sintéticas o directorios de prueba que no lo sean.
- Si un subagente o comando queda esperando autorización, trátalo como bloqueado: informa al usuario, no esperes indefinidamente ni lances un reemplazo, y pausa el trabajo que dependa de él. Si se deniega o cancela, detén ese trabajo y comunica el resultado; nunca eludas la aprobación ni cambies permisos para autoaprobarlo.

<!-- target:gemini -->
## Flujo de trabajo en Antigravity

- Prefiere `invoke_subagent` con `research` para exploración amplia de código en solo lectura, `browser` para validación web en vivo y `ask_question` para decisiones estructuradas con opciones.
- Cuando una tarea tenga varias decisiones de diseño abiertas o requisitos incompletos, sugiere al usuario apoyarse en `/grill-me` antes de implementar.
<!-- /target:gemini -->
