---
name: tabula
description: "Úsala SOLO cuando el usuario pida explícitamente con /tabula o por nombre registrar un problema técnico complejo ya resuelto en el historial global de Tabula y/o hacer una retrospectiva de la tarea para detectar complicaciones y mejorar skills o reglas en ~/ai-config/."
---

# Tabula: memoria técnica y mejora continua de skills

Usa esta skill solo cuando el usuario la invoque explícitamente con `/tabula` o por nombre (o cuando acepte tu sugerencia de registrar una lección aprendida). Sirve para consolidar aprendizaje real tras una tarea o incidente en dos planos complementarios: el historial técnico en capas (`~/ai-config/local/knowledge/` para portátil/personal y `~/ai-config/work/knowledge/` para corporativo, ambos ignorados en el repo principal) y la mejora continua de las skills y reglas en `~/ai-config/`.

## Selección de modo

Si el usuario no especificó el modo al invocar `/tabula`, pregunta primero qué modo ejecutar:

<!-- target:gemini -->
Usa `ask_question` para elegir entre:
<!-- /target:gemini -->
<!-- target:copilot -->
Usa `ask_questions` para elegir entre:
<!-- /target:copilot -->

1. **Registro técnico:** documentar un problema técnico complejo ya resuelto (síntoma, causa raíz, solución y validación) en `local/knowledge/` o `work/knowledge/` (`tabula.md` + índice compacto `memory-index.md`).
2. **Retrospectiva y mejora de skills/reglas:** auditar las complicaciones reales de la tarea actual y proponer mejoras concretas sobre las skills y reglas de `~/ai-config/`.
3. **Ambos:** registrar el problema técnico en Tabula y ejecutar la retrospectiva sobre `~/ai-config/`.

---

## Modo 1 — Registrar problema técnico resuelto

1. Revisa la conversación actual y, si hace falta, el contexto relevante del proyecto mediante lecturas. Registra solo errores complejos o importantes cuya resolución esté confirmada; si no está claro que se haya resuelto, pregunta antes de añadirlo.
2. Recoge únicamente los datos necesarios:
   - fecha y proyecto/módulo, si se conocen;
   - síntoma y mensaje de error relevante;
   - contexto técnico necesario para entender el caso;
   - causa raíz confirmada;
   - solución aplicada;
   - validación realizada y resultado;
   - aprendizaje o prevención útil para el futuro, si lo hay.
3. Si falta un dato importante que no pueda verificarse leyendo el contexto, haz una pregunta breve. No inventes causas, pasos, resultados ni detalles del entorno.
4. Redacta la entrada en español, con concisión y secciones Markdown claras. Omite secretos, credenciales, datos personales y detalles sensibles; sustitúyelos por descripciones neutras.
5. Determina la capa destino según la naturaleza del aprendizaje:
   - **Personal / portable:** `~/ai-config/local/knowledge/tabula.md` y `~/ai-config/local/knowledge/memory-index.md`.
   - **Corporativo / proyecto interno:** `~/ai-config/work/knowledge/tabula.md` y `~/ai-config/work/knowledge/memory-index.md`.
   Añade la entrada detallada al final de `tabula.md` (creando carpeta/archivo si no existen, sin sobrescribir entradas anteriores) y añade una línea resumen (`- [AAAA-MM-DD] <tema>: <regla o solución en 1 línea>`) en `memory-index.md` manteniendo este índice compacto (≤ 80 líneas; compacta o archiva entradas antiguas si se acerca al límite).
6. Lee de nuevo el final de ambos archivos para verificar que quedaron guardados y ejecuta el sincronizador local (`sync.ps1` / `sync.sh` sin `-Push`/`--push`) para desplegar `zz-memory-index`.

---

## Modo 2 — Retrospectiva de tarea y mejora de skills/reglas (`~/ai-config/`)

1. **Auditar fricciones reales:** revisa la sesión actual y detecta únicamente problemas observables y accionables:
   - contradicciones o solapamientos entre reglas y skills;
   - pasos manuales repetitivos que convenga sistematizar;
   - huecos en el flujo de trabajo (`pagar-picarats` → `montar-jaleo` → `activar-rumba` ↔ `pegar-escobazos` → `lanzar-cuhete` → [`exprimir-naranja` en `work/`] → `digamelon`);
   - fricciones de herramientas, entorno, despliegue o verificación que puedan prevenirse con una guardia clara.
2. **Contrastar con `~/ai-config/`:** lee las reglas y skills implicadas en `~/ai-config/` (capa común, `android-studio/skills/` y `~/ai-config/work/` si existe en el equipo actual). Antes de proponer cambios, comprueba:
   - en qué clientes aplica (Gemini Antigravity, GitHub Copilot, Android Studio o combinaciones con bloques `<!-- target:gemini -->` / `<!-- target:copilot -->`);
   - ausencia de colisiones con capacidades nativas o plugins ya instalados;
   - separación común (portable, sin rutas con usuario, sin nombres corporativos ni secretos) vs. `work/` (local corporativo).
3. **Proponer y pedir aprobación:** presenta cada mejora propuesta indicando archivo exacto en `~/ai-config/`, fricción que resuelve y cambio concreto. Pide aprobación explícita antes de editar ningún archivo. Si no hay mejoras accionables reales, indícalo y no inventes cambios.
4. **Aplicar y sincronizar en modo seguro:**
   - Ejecuta el sincronizador local antes de editar `~/ai-config/`:
     - Windows: `powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\ai-config\sync.ps1"`
     - Linux/macOS: `bash "$HOME/ai-config/sync.sh"`
   - Aplica únicamente los cambios aprobados en `~/ai-config/` (nunca editando copias en `~/.gemini/`, `~/.copilot/` ni `~/.android-studio/`).
   - Vuelve a ejecutar el sincronizador local inmediatamente después de editar (nunca con `-Push`/`--push` sin confirmación explícita).

---

## Límites

- No edites archivos del repositorio de la aplicación al ejecutar Tabula; solo puedes leerlos para comprender o verificar el caso.
- No ejecutes operaciones Git que cambien o persistan estado durante Tabula sin confirmación explícita (y nunca en entornos con `work/`).
- No registres una incidencia sin resolución confirmada ni conviertas una hipótesis en un hecho.
- No edites `~/ai-config/` sin aprobación explícita del usuario sobre las mejoras propuestas.
