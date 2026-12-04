---
trigger: model_decision
description: "Use whenever creating, editing, refactoring, or reviewing source code in any language to enforce project conventions, formatting, naming, component reuse, SOLID principles, and minimal, high-signal commenting."
---

# Convenciones de proyecto, diseño (SOLID) y comentarios

## Análisis previo de muestras y convenciones del proyecto

- **Muestreo previo obligatorio**: antes de crear o modificar código, inspecciona al menos **2 o 3 archivos representativos** del mismo módulo, paquete o capa (clases hermanas, tests o configuración equivalente) y, si existen, ficheros de estilo del repositorio (`.editorconfig`, `checkstyle`, `eslint`, `prettier`, `pom.xml`, etc.).
- **Respeta estrictamente las convenciones observadas**:
  - **Formato**: indentación (tabs vs. espacios y tamaño), saltos de línea (`CRLF`/`LF`), estilo de llaves, orden y agrupación de `import`, longitud de línea y disposición de anotaciones.
  - **Nomenclatura**: prefijos y sufijos de clases, interfaces, implementaciones (`Impl`, `Service`, `Filter`, `Test`, etc.), paquetes, constantes, métodos, variables y el idioma usado en identificadores y logs.
  - **Estructura y arquitectura**: capas y paquetes existentes, estilo de inyección de dependencias (XML vs. anotaciones, campo vs. constructor), manejo de excepciones, logging y carga de propiedades.
- **Consistencia al editar**: al tocar un archivo existente, sigue exactamente su estilo y no reformatees líneas ajenas a tu cambio salvo petición expresa del usuario.

## Reutilización de componentes y principios SOLID

- **Inspección previa obligatoria**: antes de crear una clase, función, componente o utilidad nueva, busca en el proyecto (y en sus módulos o librerías internas) candidatos ya existentes que resuelvan el problema o puedan extenderse limpiamente.
- **Reutilizar antes que duplicar**: usa los componentes, servicios, validadores o helpers existentes siempre que sea posible. Crea código o clases nuevas solo cuando no exista un candidato reutilizable o cuando forzar la reutilización rompa los principios SOLID.
- **Criterio SOLID**:
  - **S (Responsabilidad única)**: no sobrecargues una clase existente con responsabilidades ajenas solo por evitar crear una nueva; si el propósito es distinto, extrae o crea el componente adecuado.
  - **O (Abierto/Cerrado)**: prioriza extender o parametrizar el comportamiento existente (estrategias, composición, interfaces) antes de duplicar flujos casi idénticos.
  - **L / I / D**: respeta contratos de interfaces existentes, evita interfaces infladas y depende de abstracciones cuando haya múltiples implementaciones.
  - **Preservación de contratos públicos**: al extender modelos o APIs existentes, mantén las firmas y tipos de retorno previos por retrocompatibilidad (p. ej. conservando el getter clásico y añadiendo un getter o método alternativo para el nuevo tipo/estructura), salvo conflicto inevitable o aprobación explícita del cambio de contrato.
  - **Evolutivos (lógica esencial, reciclaje de banderas y serialización)**: prioriza la retrocompatibilidad, el aprovechamiento de la lógica existente y una solución esencial, directa y eficaz antes que generar múltiples métodos o clases aisladas; si hay duda entre aislar código nuevo o modificar un flujo existente, pregunta antes al usuario. Antes de crear *flags* nuevos o alterar DTOs entre servicios, verifica si pueden reciclarse banderas existentes y mantén las marcas internas fuera del contrato JSON (`@JsonIgnore` o equivalente + mapeo local).

## Pautas para comentarios en el código

- **No satures el código**: no añadas comentarios que repitan lo que el código ya expresa de forma evidente (p. ej. describir getters, asignaciones simples o llamadas autoexplicativas). Prioriza nombres claros de clases, métodos y variables frente a comentarios aclaratorios.
- **Cuándo sí comentar**:
  - Código complejo, algorítmico o no legible a simple vista (explicando el *porqué* de la decisión, invariantes o restricciones no obvias, no el *qué* línea a línea).
  - **Inicios y finales de procesos complicados**: usa marcadores breves y uniformes para delimitar fases o bloques extensos que requieran ordenación visual y estructural.
- **Respeta la documentación existente**: conserva Javadoc, docstrings y comentarios útiles previos que sigan vigentes al editar un fichero.
