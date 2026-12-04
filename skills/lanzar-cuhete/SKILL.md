---
name: lanzar-cuhete
description: Use when el usuario solicita compilar, desplegar en emulador o dispositivo Android y ejecutar una prueba real extremo a extremo (invocable con /lanzar-cuhete o delegada desde montar-jaleo). Aplica modo debug seguro por defecto para no alterar backends o datos de producción; verifica Gradle, instalación vía adb/android-cli, UI y logcat.
---

# lanzar-cuhete

## Principio

Orquesta la compilación, despliegue controlado y prueba en vivo de la aplicación Android en un emulador o dispositivo conectado. Por defecto opera en **modo seguro** (`debug` buildType, datos locales/mocks), evitando tocar backends o bases de datos de producción salvo orden expresa del usuario, y limpia cualquier cambio temporal de prueba al finalizar.

## Flujo de obra

### 1. Diagnóstico previo y modo de ejecución

- Comprueba el entorno disponible antes de compilar:
  - Wrapper Gradle (`./gradlew` / `.\gradlew.bat`) y variantes/flavors definidos en el proyecto.
  - Dispositivos o emuladores conectados (`adb devices` o `android-cli` / Device Hub). Si no hay ninguno activo, pregunta al usuario qué AVD arrancar o si prefiere solo validación Gradle.
- **Modo seguro por defecto:** usa la variante `debug` (y flavor mock/local si existe). Si la prueba requiere conectar con un backend real o Firebase de producción, pide **confirmación explícita** antes de continuar.

### 2. Compilación y verificaciones estáticas (Gradle)

- Ejecuta en orden las comprobaciones del proyecto:
  1. `./gradlew testDebugUnitTest`
  2. `./gradlew lintDebug` (más `detekt` / `ktlintCheck` si existen en el proyecto)
  3. `./gradlew assembleDebug`
- Si falla cualquier paso, detente e informa con la salida exacta del error antes de intentar instalar el APK.

### 3. Despliegue y prueba en vivo (`adb` / `android-cli`)

- Instala la app debug en el emulador/dispositivo (`./gradlew installDebug` o `adb install -r <apk>`).
- Limpia el buffer de logcat previo (`adb logcat -c`) y lanza la actividad principal (`adb shell am start -n <applicationId>/<activity>` o `android-cli`).
- Ejecuta o guía la verificación del flujo afectado:
  - Si existen tests instrumentados pertinentes: `./gradlew connectedDebugAndroidTest` (o el test específico).
  - Inspecciona el estado visual/layout y captura errores en tiempo real con `adb logcat -d` filtrando por el paquete de la app (`FATAL EXCEPTION`, `ANR`, excepciones no capturadas, recomposiciones o errores de red).

### 4. Limpieza y cierre

- Si se aplicó algún ajuste temporal de depuración (p. ej. flag o endpoint mock local), revierte el cambio y vuelve a ejecutar `./gradlew testDebugUnitTest` para confirmar que el repositorio queda limpio.
- Resume con evidencia real: comandos ejecutados, dispositivo/emulador usado, resultado de tests/lint y estado observado en `logcat`. Nunca declares éxito sin salida verificable.

## Límites

- No apuntes a entornos de producción ni uses credenciales reales sin confirmación expresa del usuario.
- No ejecutes `git push` ni fusiones ramas en esta fase.
