---
name: activar-rumba
description: Use when se solicita una revisión posterior de una feature, limpieza de código, desenredo de spaghetti, optimización de rama o auditoría de calidad/SOLID/Compose/seguridad generando hallazgos priorizados.
---

# activar-rumba

## Principio

Contrasta la rama de feature frente a la rama base y el objetivo acordado, convirtiendo defectos reales o mejoras demostrables en una lista priorizada de hallazgos accionables. La revisión es **independiente, de solo lectura y no amplía el alcance aprobado**.

## Entradas necesarias

Confirma antes de empezar que dispones de:
- el objetivo o plan acordado de la feature (desde el artefacto de sesión o el chat);
- la rama base confirmada (p. ej. `develop`) y la rama de feature actual.

<!-- target:gemini -->
Si falta alguno o no está verificable, pregunta con `ask_question` y pausa la revisión.
<!-- /target:gemini -->
<!-- target:copilot -->
Si falta alguno o no está verificable, pregunta con `ask_questions` y pausa la revisión.
<!-- /target:copilot -->

## Ejecución en solo lectura (subagente aislado)

<!-- target:gemini -->
Lanza un subagente aislado en solo lectura (`invoke_subagent` con `TypeName: "research"`) pasándole el objetivo acordado, la rama base, la rama de feature y la ruta del repositorio.
<!-- /target:gemini -->
<!-- target:copilot -->
Lanza un subagente revisor en solo lectura pasándole el objetivo acordado, la rama base, la rama de feature y la ruta del repositorio.
<!-- /target:copilot -->

El revisor analiza el diff completo (`git diff <base>...HEAD` y `git status --short --untracked-files=all`) evaluando estas dimensiones:

1. **SOLID, reutilización y desenredo de código spaghetti:**
   - duplicación de lógica entre pantallas, ViewModels o repositorios;
   - funciones o composables demasiado largos o con responsabilidad mezclada;
   - acoplamiento indebido entre UI Compose y capa de datos/red.
2. **Kotlin, Coroutines y Jetpack Compose:**
   - fugas de ciclo de vida, uso incorrecto de `Dispatchers.Main`/IO o cancelación de coroutines;
   - recomposiciones innecesarias, falta de *state hoisting*, claves ausentes en `LazyColumn`/`LazyRow`, `remember`/`derivedStateOf` mal aplicados o riesgo de ANR (apoyándose en criterios de `jetpack-compose-performance` y `anr-audit-and-fix`).
3. **Seguridad y permisos Android:**
   - permisos excesivos o sin gestión adecuada, `Intent`/Activities/Receivers exportados sin protección, almacenamiento inseguro de tokens/datos o secretos expuestos (apoyándose en criterios de `android-permissions-security` y `android-intent-security`).
4. **Tests y edge cases reales:**
   - estados de carga/error/vacío, rotación/recreación, casos límite sin cobertura o tests frágiles/redundantes.

## Formato de salida (hallazgos priorizados)

Presenta los hallazgos ordenados por severidad (`P0` crítico/seguridad/crash → `P1` arquitectura/bug/rendimiento → `P2` limpieza/simplificación) con este formato por hallazgo:
- **ID:** `H-01`, `H-02`, ...
- **Prioridad:** `P0` / `P1` / `P2`
- **Archivo(s) y líneas:** ruta exacta
- **Problema y evidencia:** qué ocurre en el diff real
- **Solución propuesta:** cambio concreto y mínimo (sin ampliar alcance)

Guarda la lista en un artefacto de sesión o nota temporal de trabajo (sin crear burocracia innecesaria en el repo) y sugiere pasar a `/pegar-escobazos` para aplicar los hallazgos que el usuario apruebe.

## Límites

- Nunca edites código fuente ni ejecutes operaciones Git de escritura durante `activar-rumba`.
- No inventes problemas ni añadas mejoras cosméticas fuera de alcance si el código ya cumple limpiamente.
