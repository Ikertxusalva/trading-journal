# Ritmo

App de iOS (SwiftUI, iOS 17+) para organizar tu día: **agenda, recordatorios, entrenamiento y hábitos/rutinas/retos** en un solo sitio, con estética oscura de Apple.
Se compila con [xtool](https://github.com/xtool-org/xtool), sin Xcode, desde Linux, Windows (WSL) o macOS.

## Secciones

| Pestaña | Qué hace |
|---|---|
| **Inicio** | Cabecera con fecha y saludo, tira semanal, anillo de progreso del día, contadores (hábitos, agua, minutos de foco), línea temporal "Tu día", intención diaria, agenda, recordatorios y hábitos de hoy. Temporizador de foco. |
| **Agenda** | Calendario por **Día / Semana / Mes**: eventos, entrenos programados, rutinas y recordatorios con fecha. Eventos con aviso (notificación local). |
| **Recordatorios** | "Vaciado mental": escribe una idea por línea, suéltalas en la bandeja y ordénalas con un toque (Hoy / Mañana / Fecha / Importante). Alarmas con notificación. |
| **Entreno** | Adaptación de [openGym](https://github.com/DuarteSantos8/openGym): rutinas semanales, planes de inicio (5×5, PPL, torso/pierna, full body, en casa), entreno guiado con registro de series (kg × reps o tiempo), series de calentamiento, temporizador de descanso con notificación, detección de marcas personales (1RM estimado), mapa de actividad, peso corporal con gráfica e historial. Biblioteca de 65 ejercicios con instrucciones y ejercicios propios. |
| **Rutina** | Crear rutinas (bloques de pasos a una hora y días concretos), vista "Programadas", rutinas activas, **retos** de 24 h, 48 h, 7, 21, 30 y 66 días con reglas diarias y calendario, y **hábitos** (sí/no, contador o minutos) con rachas, recordatorios y mapa de constancia. |

Los datos se guardan en local (JSON en Documentos). No hay cuentas ni servidores.

## Compilar e instalar en tu iPhone con xtool

1. Instala Swift 6.x para Linux: <https://swift.org/install/linux> (en macOS basta con Xcode o las Command Line Tools).
2. Instala `usbmuxd` (`sudo apt-get install usbmuxd`) para hablar con el iPhone por USB.
3. Descarga **Xcode.xip** desde <https://developer.apple.com/download/all/?q=Xcode> (necesita tu Apple ID).
4. Instala xtool:
   ```bash
   curl -fL "https://github.com/xtool-org/xtool/releases/latest/download/xtool-$(uname -m).AppImage" -o xtool
   chmod +x xtool && sudo mv xtool /usr/local/bin/
   xtool setup   # inicia sesión con tu Apple ID y le das la ruta a Xcode.xip
   ```
5. Conecta el iPhone (con el modo desarrollador activado) y, en la carpeta del proyecto:
   ```bash
   xtool dev
   ```
   Compila, firma e instala la app. Cambia `bundleID` en `xtool.yml` si quieres usar tu propio identificador.

## Estructura

```
Package.swift          Paquete SwiftPM (una librería = la app)
xtool.yml              Configuración de xtool (bundle ID, Info.plist)
Info.plist             Claves extra (modo oscuro, idioma, orientación)
Sources/Ritmo/
  RitmoApp.swift       Punto de entrada
  Theme/               Colores, tarjetas, laureles, anillos, fondo de círculos
  Models/              Eventos, recordatorios, hábitos, rutinas, retos, entrenos
  Store/AppStore.swift Estado y persistencia
  Services/            Notificaciones locales
  Data/                Catálogo de ejercicios y planes de inicio
  Views/               Inicio, Agenda, Recordatorios, Entreno, Rutina/Hábitos/Retos
```

## Créditos

La sección de entrenamiento se inspira en el modelo de datos y las funciones de openGym (Duarte Santos, AGPL-3.0): estructura del catálogo de ejercicios, planes de inicio por días de la semana, registro de series, temporizador de descanso y récords. El código Swift y los textos de Ritmo están escritos desde cero; no se copia código ni contenido multimedia de openGym.
