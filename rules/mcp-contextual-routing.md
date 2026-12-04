---
trigger: model_decision
description: "Use when deciding whether a task benefits from an MCP server, selecting among Context7, Serena, GitHub, or Chrome DevTools, or checking MCP availability."
---

# Contextual MCP routing

Use the smallest relevant MCP set; prefer native IDE/agent tools and read-only terminal commands when they suffice.

<!-- target:gemini -->
| Tarea | Herramienta / MCP preferido |
|---|---|
| Docs de librerías, frameworks y SDKs | `Context7` (`context7_context7`) |
| Documentación oficial Gemini API | `gemini-api-docs` (`mcp_gemini-api_gemini-api-docs_gemini_get_doc`) |
| Navegación de símbolos, referencias y análisis semántico | `Serena` (`migrated-settings_serena`, activando primero el proyecto) |
| Notas y transcripciones de reuniones | `Granola` (`granola_granola`) |
| Estado, diff, log y blame de Git local | `git` CLI en modo de solo lectura |
| Interacción web en vivo | Subagente nativo `browser` (`invoke_subagent`) y skills de `chrome-devtools-plugin` para rendimiento/a11y/cookies |

Do not use the `browser` subagent or `chrome-devtools-plugin` for static source-code work.
<!-- /target:gemini -->
<!-- target:copilot -->
| Tarea | Herramienta / MCP preferido |
|---|---|
| Docs de librerías, frameworks y SDKs | `Context7` (`io.github.upstash/context7`) |
| Navegación de símbolos, referencias y análisis semántico | `Serena` (`oraios/serena`, activando primero el proyecto) |
| Estado, diff, log y blame de Git local | `git` CLI en modo de solo lectura |
| Interacción web en vivo, consola, red y rendimiento | `Chrome DevTools` (`io.github.ChromeDevTools/chrome-devtools-mcp`) |

Do not use `chrome-devtools-mcp` for static source-code work.
<!-- /target:copilot -->

Call MCP tools only when they are available in the active session; if a needed server is unavailable, say so and use an alternative only if it preserves the result. A routing hint is advisory and does not authorize file changes, commits, or pushes.
