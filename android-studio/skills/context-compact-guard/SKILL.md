---
name: context-compact-guard
description: "Regla global obligatoria para todas las sesiones: vigila el consumo de la ventana de contexto y aplica compactación (resumen estructurado y recorte de contexto) si el historial se acerca o supera el millón (1.000.000) de tokens para evitar sobrecarga y liquidación de cuota."
---
# Control de Ventana de Contexto y Compactación (> 1M Tokens)

Esta skill aplica de forma preventiva en **todas las sesiones largas de desarrollo** para proteger la cuota y mantener respuestas rápidas y precisas.

## Reglas operativas

1. **Umbral de compactación (1.000.000 de tokens):**
   - Si la sesión se acerca o supera el millón de tokens (o el cliente/modelo indica que el contexto acumulado es muy alto tras múltiples ciclos de lectura, logs extensos o salidas grandes), **detén la acumulación innecesaria y ejecuta compactación** (usando el mecanismo de compactación disponible en el entorno o, si el cliente no expone un comando directo, generando un resumen de relevo ultra-compacto para continuar en una sesión limpia).
2. **Higiene continua de tokens durante la sesión:**
   - Lee únicamente los rangos de líneas necesarios (`startLine` / `endLine`) en archivos grandes en lugar de releer ficheros completos repetidamente.
   - Evita pegar archivos enteros o trazas masivas de Gradle/logcat en el chat; resume errores y referencias usando enlaces a archivos y líneas.
   - Agrupa lecturas y búsquedas independientes en paralelo para reducir turnos y overhead de historial.
3. **Formato del resumen de compactación / relevo:**
   - Rama Git actual y archivos modificados/sin commitear.
   - Decisiones tomadas y cambios ya completados y verificados.
   - Lista breve y priorizada de lo que falta exactamente por hacer.
   - Bloqueadores o preguntas abiertas (si las hay).
