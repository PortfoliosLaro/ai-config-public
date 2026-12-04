---
name: pagar-picarats
description: Use when el usuario solicita analizar, diseñar o planificar una nueva feature, pantalla o cambio antes de implementar (invocable con /pagar-picarats, al iniciar con /plan o delegada desde montar-jaleo). Orquesta detección de contexto, diseño con grill-me selectivo, planificación orientada a enjambres (Android/Kotlin/Compose) y revisión aislada en solo lectura, sin modificar código fuente.
---

# pagar-picarats

## Principio

Centraliza la fase previa de análisis, diseño lógico/UI, planificación y revisión aislada antes de escribir código fuente. No edites código fuente ni ejecutes operaciones Git que persistan estado en esta fase: responder preguntas o revisar el plan no autoriza a implementar; la ejecución solo empieza tras aprobación explícita (pasando a `/montar-jaleo`).

## Flujo de obra

### 1. Detección de entrada y contexto (sin asumir)

- Recoge el punto de partida desde la idea descrita en el chat, un diseño previo en artefactos de sesión o un issue de GitHub (si existe).
- Verifica la rama actual y el estado del repositorio con Git de solo lectura (`git branch --show-current`, `git status --short`), además de detectar la estructura del proyecto (módulos Gradle, `build.gradle.kts`, paquetes UI/Domain/Data, Jetpack Compose, etc.).
- Pregunta siempre antes de empezar si falta algún dato clave (sin asumir valores por convención):
  <!-- target:gemini -->
  Usa `ask_question` para confirmar:
  <!-- /target:gemini -->
  <!-- target:copilot -->
  Usa `ask_questions` para confirmar:
  <!-- /target:copilot -->
  1. el objetivo y alcance exacto de la feature (qué pantallas, flujos o módulos entran y qué queda fuera);
  2. la rama base confirmada (no infieras `main` ni `develop` sin comprobarlo).

### 2. Alineamiento y diseño (`grill-me` selectivo)

- Contrasta los requisitos con el código real del repositorio (arquitectura MVVM/MVI/Clean, dependencias en `libs.versions.toml` o `build.gradle.kts`, navegación, estado y componentes Compose existentes).
- Identifica huecos, decisiones de diseño abiertas (navegación, estado offline/Room, permisos, manejo de errores, animaciones/accesibilidad) y posibles efectos secundarios.
- Si existen decisiones abiertas, realiza una entrevista breve y estructurada con preguntas una a una y recomendación clara hasta cerrar cada decisión antes de planificar. Si el alcance es claro y sin ambigüedades, confírmalo brevemente y pasa a planificación.

### 3. Planificación controlada orientada a enjambres

<!-- target:gemini -->
- Apóyate en el flujo nativo `/plan` → `/grill-me` → `writing-plans` (sin tocar código durante el diseño).
<!-- /target:gemini -->
<!-- target:copilot -->
- Elabora el borrador de diseño y descomponlo en tareas verificables y paralelizables sin tocar código durante esta fase.
<!-- /target:copilot -->

- Analiza 2–3 archivos representativos de cada módulo/capa que se va a tocar para respetar estrictamente formato, indentación, nomenclatura Kotlin, *state hoisting* en Compose, principios SOLID y estructura del proyecto.
- **Reutiliza y simplifica antes de añadir:** aprovecha composables, *themes*, casos de uso, repositorios y utilidades existentes; evita código spaghetti, duplicación o dependencias innecesarias.
- **Guarda el plan solo como memoria de trabajo para los agentes** (artefacto de sesión o nota temporal ignorada en Git, sin generar documentos burocráticos para gestores externos) detallando:
  - archivos y módulos Gradle a crear o modificar;
  - división explícita en **bloques independientes paralelizables** para enjambre/subagentes (p. ej. Capa Data/Room vs. Domain/ViewModel vs. UI Compose vs. Tests unitarios);
  - contratos, modelos de estado (`UiState`, eventos) y navegación que deben respetarse;
  - pruebas unitarias mínimas y óptimas a añadir (un caso por camino distinto —incluyendo sentidos inversos, casos negativos, nulos/vacíos y normalización de claves—, diseñadas con *helpers* reutilizables en el test para evitar duplicación, *stubs* muertos, *plumbing* complejo o dependencias extra).

### 4. Revisión final aislada del plan

- Lanza un subagente revisor en solo lectura (`research` en Antigravity; subagente de lectura en Copilot) para auditar el plan frente al código real en 4 dimensiones:
  1. consistencia de contratos entre UI Compose, ViewModel, Domain y Data/Red;
  2. casos límite (rotación/recreación, estados de carga/error/vacío, permisos, ciclos de vida/coroutines);
  3. simplificación, reutilización de componentes existentes y prevención de código spaghetti;
  4. huecos reales pendientes.
<!-- target:gemini -->
- Si el revisor detecta dudas bloqueantes, ciérralas con el usuario (`/grill-me`) y ajusta el plan.
<!-- /target:gemini -->
<!-- target:copilot -->
- Si el revisor detecta dudas bloqueantes, ciérralas con el usuario preguntando una a una y ajusta el plan.
<!-- /target:copilot -->

### 5. Cierre de análisis y puente a implementación

- Presenta un resumen conciso del plan revisado y pide **aprobación explícita** para pasar a implementar con `/montar-jaleo`.
- **Nunca edites código fuente** hasta recibir esa confirmación explícita.

## Límites

- No edites código fuente ni pruebas en esta fase.
- No ejecutes operaciones Git de escritura en esta fase; solo Git de lectura.
- No modifiques `.gitignore` para archivos personales de IA sin consultar antes al usuario.
