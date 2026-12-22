# Life OS

> Antes se llamaba **Ritmo**. Cambia el nombre visible (inicio del iPhone, widgets, textos); el código sigue en `Sources/Ritmo` y el identificador `com.ritmo.planner` se mantiene para que la nueva versión se instale encima y conserve tus datos.

App de iOS (SwiftUI, iOS 17+) para organizar tu día: **agenda, recordatorios, entrenamiento y hábitos/rutinas/retos** en un solo sitio.
Se compila con [xtool](https://github.com/xtool-org/xtool), sin Xcode, desde Linux, Windows (WSL) o macOS, aunque así no lleva los widgets ni Siri (ver [más abajo](#compilar-e-instalar-en-tu-iphone-con-xtool)). La app completa se compila con el proyecto de `Runner/` (xcodegen + Xcode), que es lo que usa GitHub Actions.

## Diseño

![Life OS en modo oscuro y claro](docs/preview.jpg)

Sistema visual propio (`Sources/Ritmo/Theme/Theme.swift`), inspirado en interfaces de trading modernas (Vest Markets) y en Geist de Vercel:

- **Monocromo de alto contraste** (`#0B0B0B` / `#F2F2F2`) con un único **verde de marca** (`#194430` / `#57BC8A`); el color solo aparece cuando significa algo (verde = hecho, naranja = pendiente, rojo = borrar).
- **Modo claro y oscuro** (o automático), elegible en Ajustes.
- Superficies con **borde hairline de 1 px** en vez de sombras, radios de 16 (tarjetas) y 10–12 (controles).
- **Cifras protagonistas** con decimales pequeños, **etiquetas monoespaciadas** en mayúsculas para metadatos, titulares con tracking negativo y degradado.
- **Barras segmentadas** de progreso, puntos de estado y una **trama de puntos** sutil en las cabeceras.

## Ejercicios personalizados

- Al **añadir un ejercicio** (a un entreno en curso o a una rutina), la primera fila es *Crear ejercicio personalizado*. Si buscas algo que no está, aparece *Crear «lo que buscaste»* con el nombre ya escrito. Al guardarlo se añade directamente.
- Cada ejercicio propio tiene nombre, parte del cuerpo, material, músculo principal y secundarios, si se mide por repeticiones y peso o por tiempo, y pasos opcionales («Cómo se hace»). No hay límite: puedes crear tantos como quieras.
- Llevan la etiqueta **Tuyo** y el filtro **Míos** los muestra solos, en la biblioteca y al añadir. La búsqueda ignora mayúsculas y tildes, y también busca por músculos.
- No se pueden repetir nombres, tampoco con los de la biblioteca: «press de BANCA» avisa de que ya existe «Press de banca».
- **Editar**: desde su ficha (*Editar*), deslizando la fila en la biblioteca o con una pulsación larga al añadir. Si ya tiene entrenos registrados no se puede cambiar cómo se mide, para que el historial siga cuadrando.
- **Eliminar**: se quita de las rutinas que lo usaban. Si ya está en algún entreno, el historial conserva su nombre. Se puede deshacer.
- Se guardan con el resto de datos y van en las copias de seguridad.

Código: `Store/AppStore+Exercises.swift` y `Views/Workout/ExerciseViews.swift`. Las pruebas están en la sección «Ejercicios propios» del diagnóstico.

## Entrenos en Apple Health y aviso de preparación baja

- **Guardar entrenos en Salud**: con Salud conectada, cada entreno que terminas se guarda en la app Salud como «Fuerza tradicional» (inicio, fin y duración), así cuenta en tus anillos y en tu historial. Se activa o desactiva en *Salud → Guardar entrenos en Salud*. Si alguno no se puede guardar, se reintenta durante 7 días cada vez que Life OS lee Salud.
- **Preparación baja**: si tu preparación de hoy está por debajo de 60, al empezar un entreno Life OS te pregunta si prefieres la **versión suave**: un 10 % menos de peso (redondeado a tu incremento) y una serie menos en los ejercicios que tienen más de dos. El entreno queda como «… · suave» y, mientras dura, no te propone subir peso.
- Requiere el permiso de escritura de Salud (iOS lo pide junto con el de lectura). Con un Apple ID gratuito depende de que la firma incluya HealthKit, igual que la lectura.

Código: `Store/AppStore+Training.swift`, `HealthService.saveWorkout` y el diálogo en `Views/Workout/WorkoutHomeView.swift`. Las pruebas están en la sección «Salud» del diagnóstico.

## Revisión semanal en Inicio

- El **fin de semana y el lunes** aparece en Inicio la tarjeta *Revisa tu semana*. En dos minutos ves cómo fue la semana frente a la anterior: hábitos cumplidos, entrenos frente a tu objetivo, sueño medio, tiempo de móvil, minutos de foco y recordatorios hechos, más el detalle de cada hábito.
- Una frase automática resume la semana y señala el hábito que más se te resistió.
- Anotas qué ha ido bien y qué cambiarías, y fijas una **intención para la semana siguiente**. Esa intención se queda en Inicio toda la semana, con el progreso en curso.
- Las revisiones se guardan con el resto de tus datos, así que también van en la copia de seguridad.
- **Aviso del domingo**: el domingo a las 19:00 te llega «Revisa tu semana» si aún no la has revisado (si ya lo hiciste el sábado, pasa al domingo siguiente). Se desactiva en *Ajustes → Notificaciones → Recordar la revisión semanal*.

Código: `Store/AppStore+Weekly.swift` y `Views/Home/WeeklyReviewView.swift`. Las pruebas están en la sección «Semana» del diagnóstico.

## Tus datos a prueba de fallos

- **Solo tu fila**: la sincronización pide a tu cuenta únicamente tus datos (`user_id=eq.<tu id>`) y rechaza cualquier fila de otro usuario sin tocar nada en el iPhone.
- **Sin cambios perdidos**: algo solo cuenta como subido si es lo que hay ahora; lo que edites mientras se sincroniza se vuelve a subir. Nunca se bajan datos encima de cambios sin subir.
- **Cambios aquí y en tu cuenta (regla «Preguntar»)**: si hay cambios tuyos sin subir y tu cuenta cambió desde otro dispositivo con otro contenido, la sincronización se pausa en este iPhone sin subir ni bajar nada, y Life OS pregunta qué versión conservar (tarjeta en Inicio, estado en Ajustes → Cuenta y fila en Diagnóstico). La pregunta enseña las dos versiones: «Este iPhone» (desde cuándo hay cambios sin subir y qué tiene) y «Tu cuenta» (dispositivo, hora y qué tiene). La que no elijas se guarda antes en Copias con nombre propio (`LifeOS-descartada-cuenta-AAAA-MM-DD-HHMM.json` o `LifeOS-descartada-este-iPhone-AAAA-MM-DD-HHMM.json`, con la hora de esa versión) y no se borra nunca sola. La elección se aplica entera o no se aplica: si no se puede guardar la copia, si falla la conexión o si tu cuenta vuelve a cambiar justo al elegir, no se cambia nada. Mientras tanto la app se usa con normalidad. Si lo que hay en tu cuenta es lo que subió este iPhone (se perdió la respuesta), no se pregunta. Si además hay que actualizar Life OS, solo se muestra «Actualiza Life OS».
- **Cambios automáticos**: lo que cambia la app sola (pasar «Mañana» a «Hoy», apuntar que un entreno ya está en Salud, enlazar con el Calendario y Recordatorios del iPhone, Salud y Tiempo de uso) no cuenta como cambio tuyo: por sí solo no se sube ni provoca la pregunta. Si tu cuenta cambió, se baja y se vuelve a aplicar encima. Lo que traes del Calendario o Recordatorios del iPhone sí cuenta como tuyo.
- **Copias de la sincronización**: la versión de tu cuenta sustituida (`LifeOS-cuenta-sustituida-AAAA-MM-DD-HHMMSS.json`, también al subir una copia restaurada) y lo de aquí antes de bajar (`LifeOS-antes-de-sincronizar-…`). Se conservan las 10 más recientes de cada tipo (las versiones descartadas en un conflicto, todas) y la rotación de copias diarias no las toca.
- **Archivo dañado**: si `ritmo.json` no se puede abrir, se aparta a Copias como `LifeOS-no-se-pudo-abrir-AAAA-MM-DD.json` (la rotación de copias diarias no lo borra), no se ponen datos de ejemplo encima y no se sube nada hasta que eliges: restaurar la última copia, descargar desde tu cuenta, buscar una copia en Archivos o empezar de cero (con cuenta, esto desactiva la sincronización en este iPhone).
- **Elementos sueltos ilegibles**: se descartan uno a uno sin vaciar su lista; el original se guarda antes en Copias (`LifeOS-antes-de-descartar-…`) y se avisa una vez. El recuento por tipo sale en Diagnóstico.
- **Versión del formato**: tus datos llevan `formatVersion` (los archivos anteriores, sin el campo, son la versión 1) y lo que se sube lleva también la versión de la app. Si tu cuenta tiene datos de una versión más nueva, la sincronización queda en pausa sin tocar tu cuenta y Life OS pide actualizar; se reanuda sola al actualizar. Al cambiar el modelo de forma que una versión anterior no pueda leerlo sin perder nada, hay que subir `AppData.currentFormatVersion`.

Código: `Store/AppStore+DataSafety.swift`, `Store/AppStore+Sync.swift` y `Services/SyncService.swift`. Los textos de los avisos están en `Data/DataTexts.swift`. Las pruebas están en las secciones «Datos» y «Sincronización» del diagnóstico.

## Novedades de la versión 3.2: copias de seguridad

- **Copia automática en iCloud Drive**: en *Ajustes → Copia de seguridad* eliges una carpeta (normalmente de iCloud Drive) y, cada vez que sales de Life OS, se guarda ahí `LifeOS-copia.json` (la más reciente) y una copia por día (`LifeOS-copia-AAAA-MM-DD.json`, las últimas 14). Si borras la app o cambias de iPhone, tus datos siguen en iCloud.
- Usa el selector de carpetas de iOS, así que **funciona con un Apple ID gratuito** (instalando con xtool o Sideloadly); no necesita el permiso de iCloud de una cuenta de desarrollador de pago.
- **Copias en el iPhone**: además se guardan 7 copias diarias en *Archivos → En mi iPhone → Life OS → Copias*.
- **Restaurar**: *Restaurar desde una copia…* acepta las copias automáticas, las exportaciones y el archivo interno `ritmo.json`. Antes de sustituir nada guarda tus datos actuales en `Copias/LifeOS-antes-de-restaurar.json` y ofrece «Deshacer». Rechaza archivos que no son de Life OS.
- **Arreglos**: el mapa de *Constancia* ya muestra el historial anterior a la fecha de creación del hábito (por ejemplo, tras restaurar una copia), y la Agenda ya no dice «Todo sincronizado».

Código: `Store/AppStore+Backup.swift` y `BackupSection` en `Views/Settings/SettingsView.swift`. Las pruebas están en la sección «Datos» del diagnóstico.

## Novedades de la versión 3.1: widgets

![Widgets de Life OS](docs/widgets.jpg)

Tres widgets nativos (WidgetKit) en modo claro y oscuro:

| Widget | Tamaños | Qué muestra |
|---|---|---|
| **Hoy** | pequeño, mediano, grande y pantalla de bloqueo (círculo, rectángulo y línea) | anillo de progreso del día, lo que queda, lo siguiente en la agenda; el grande añade hábitos, tareas, agua y hábitos que se marcan con un toque |
| **Hábitos** | pequeño, mediano y círculo de bloqueo | los hábitos de hoy con su racha; **se marcan desde el widget** sin abrir la app |
| **Entreno** | pequeño, mediano y rectángulo de bloqueo | preparación de hoy (Salud), próximo entreno y entrenos de la semana |

Cómo funcionan:

- La app escribe un resumen del día en un **App Group** (`group.com.ritmo.planner`) cada vez que guarda, y los widgets se recargan.
- Al marcar un hábito en un widget, la extensión actualiza el resumen y deja la acción pendiente; Life OS la aplica a tus datos al abrirse.
- Los widgets avanzan solos («Siguiente» cambia tras cada evento) y a medianoche empiezan el día a cero aunque no abras la app.
- Tocar un widget abre Life OS en la pestaña correspondiente (`ritmo://home`, `ritmo://routines`, `ritmo://workout`).
- Si el App Group no está disponible, los widgets muestran un ejemplo con «ABRE RITMO». Al instalar con Sideloadly el nombre del grupo puede cambiar; la app lo lee del perfil de instalación.

Código: vistas y datos compartidos en `Sources/Ritmo/Widgets` (se compilan en la app y en la extensión), extensión en `Runner/Widgets`, y el resumen se genera en `Store/AppStore+Widgets.swift`. La `.ipa` de GitHub Actions ya incluye la extensión.

## Novedades de la versión 3

- **Entreno rediseñado**: cabecera con anillo de *preparación* (sueño, VFC y pulso en reposo), sueño, pulso y pasos de hoy, tarjeta "Próximo" con botón de play e informe **Tu semana** (Semana / Mes / Año) con barras, media, comparación con el periodo anterior y un resumen del Coach Life OS.
- **Modo foco al entrenar**: anillo segmentado de series, "Ejercicio 1 de 5" y el siguiente, volumen / kcal / tiempo desde la última serie, sugerencia de subir peso ("Usar 65 kg"), botones − / + para reps y peso, y un botón grande "Completar serie". Se puede volver a la lista completa.
- **Salud** (nueva pestaña, junto a DetoxM): lee de la app Salud el sueño, los pasos, la frecuencia en reposo, la VFC, las calorías activas y el peso. Muestra la preparación del día, tarjetas con comparación frente a tu media y gráficas de sueño (14 días) y pasos (7 días). Solo lectura.
- Todo en modo claro y oscuro.

## Novedades de la versión 2

- **Captura inteligente**: escribe "Dentista mañana a las 17:30" o "Recuérdame pagar la luz el viernes" y Life OS crea el evento o recordatorio con su fecha.
- **Bienvenida** en tres pasos (nombre, apariencia, hábitos y plan de entreno inicial).
- **Deshacer** al borrar, deslizar para completar/posponer, vibraciones sutiles.
- **Sobrecarga progresiva**: sugiere subir peso cuando completaste todas las series; "Repetir último entreno"; gráfica de volumen semanal.
- **Ajustes**: apariencia, vibración, objetivos, incremento de peso, exportar datos en JSON.
- **CI**: GitHub Actions compila con Xcode 16 y genera capturas de todas las pantallas en claro y oscuro (artefacto `screenshots`).

## Secciones

| Pestaña | Qué hace |
|---|---|
| **Inicio** | Cabecera con fecha y saludo, tira semanal, progreso del día en barra segmentada, contadores (hábitos, agua, minutos de foco), línea temporal "Tu día", intención diaria, agenda, recordatorios y hábitos de hoy. Temporizador de foco. |
| **Agenda** | Calendario por **Día / Semana / Mes**: eventos, entrenos programados, rutinas y recordatorios con fecha. Eventos con aviso (notificación local). |
| **Recordatorios** | "Vaciado mental": escribe una idea por línea, suéltalas en la bandeja y ordénalas con un toque (Hoy / Mañana / Fecha / Importante). Alarmas con notificación. |
| **Entreno** | Adaptación de [openGym](https://github.com/DuarteSantos8/openGym): rutinas semanales, planes de inicio (5×5, PPL, torso/pierna, full body, en casa), entreno guiado con registro de series (kg × reps o tiempo), series de calentamiento, temporizador de descanso con notificación, detección de marcas personales (1RM estimado), mapa de actividad, peso corporal con gráfica e historial. Biblioteca de 65 ejercicios con instrucciones y ejercicios propios. |
| **DetoxM** | Métricas de uso del móvil: productividad, tiempo improductivo y total (con comparación frente a tu media), tiempo sin móvil, límite diario, desbloqueos, uso por horas (productivo arriba, improductivo abajo), apps con categoría editable (productiva / neutral / improductiva) y sesiones de desconexión con temporizador y aviso. |
| **Rutina** | Crear rutinas (bloques de pasos a una hora y días concretos), vista "Programadas", rutinas activas, **retos** de 24 h, 48 h, 7, 21, 30 y 66 días con reglas diarias y calendario, y **hábitos** (sí/no, contador o minutos) con rachas, recordatorios y mapa de constancia. |

Los datos se guardan en local (JSON en Documentos), con copias automáticas en la carpeta que elijas (iCloud Drive).

**Cuenta y sincronización**: al abrir la app puedes iniciar sesión con un código por correo o con «Iniciar sesión con Apple». Con sesión iniciada, tus datos se sincronizan con tu cuenta en **Supabase** (una fila por usuario, que nadie más puede leer): se suben al cambiar algo y se bajan al abrir la app. Si cambiaste cosas aquí y en otro dispositivo a la vez, Life OS pregunta qué versión conservar y guarda la otra en Copias. Salud y Tiempo de uso no salen del iPhone. Con «Continuar sin cuenta» todo se queda en local, como antes.

Código: `Services/AuthService.swift`, `Services/SyncService.swift` y `Store/AppStore+Sync.swift`.

### DetoxM y los datos del iPhone

iOS no deja que una app lea directamente el "Tiempo de uso": hay que usar la API Screen Time de Apple.

1. **Permiso** (`FamilyControls`, ya integrado en `ScreenTimeService`): botón "Conectar". Necesita el entitlement `com.apple.developer.family-controls`, disponible con una cuenta de desarrollador de pago (no con un Apple ID gratuito).
2. **Datos**: por privacidad, los minutos por app solo pueden leerse y pintarse dentro de una extensión `DeviceActivityReport`. La interfaz de DetoxM recibe un `UsageDay`, así que la misma vista puede alojarse en esa extensión.

Mientras tanto, DetoxM funciona con tus sesiones de desconexión y con datos de ejemplo (menú ⚙︎ → "Cargar datos de ejemplo").

### Salud y HealthKit

La app pide permiso de **solo lectura** a HealthKit (`NSHealthShareUsageDescription` y el entitlement `com.apple.developer.healthkit` en `Ritmo.entitlements`). Sin permiso o sin datos, la pestaña Salud ofrece "Ver con datos de ejemplo". La preparación es una estimación orientativa, no un dato médico.

## Pruebas

- **Ajustes → Diagnóstico** (en la app): más de 100 pruebas de la lógica, estado del iPhone (permisos, datos, Salud), pruebas en vivo (notificación, vibración, Salud) y una lista para probar a mano.
- **GitHub Actions** (en cada PR, con el resultado de fusionarla, y al subir a `main`): las mismas pruebas de lógica (`Tests/RitmoTests/LogicTests.swift`), capturas de todas las pantallas y pruebas de interfaz en un iPhone simulado (`Runner/UITests`).
- Detalles en [docs/PRUEBAS.md](docs/PRUEBAS.md).

## Probar en el simulador

GitHub Actions compila la app (`Runner/project.yml` + xcodegen), la instala en un iPhone simulado, la abre con `-demo YES -tour YES` (datos de ejemplo y recorrido automático por todas las pantallas) y graba vídeo en claro y oscuro (artefacto `app-run`). Vista previa: [`docs/ritmo-demo.mp4`](docs/ritmo-demo.mp4).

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

**Qué incluye y qué no.** xtool compila solo el paquete `Sources/Ritmo` con `Info.plist` y `Ritmo.entitlements` de la raíz: la app con todas sus pestañas. No incluye la extensión de widgets ni la Live Activity (`Runner/Widgets`), ni las frases de Siri y Atajos (`Runner/Shortcuts.swift`), y el `Ritmo.entitlements` de la raíz no tiene el App Group. Todo eso solo está en el proyecto de `Runner/` (`cd Runner && xcodegen generate` y abrir `RitmoRunner.xcodeproj` en Xcode). Para instalar la app completa sin Xcode, usa la `.ipa` que genera GitHub Actions (artefacto `LifeOS-ipa`) con Sideloadly o AltStore.

## Estructura

```
Package.swift          Paquete SwiftPM (una librería = la app)
xtool.yml              Configuración de xtool (bundle ID, Info.plist)
Info.plist             Claves extra (idioma, orientación)
Sources/Ritmo/
  RitmoApp.swift       Punto de entrada
  Theme/               Tokens de diseño y componentes (tarjetas, cifras, barras, chips)
  Models/              Eventos, recordatorios, hábitos, rutinas, retos, entrenos
  Store/AppStore.swift Estado y persistencia
  Services/            Notificaciones locales y lenguaje natural (SmartParser)
  Data/                Catálogo de ejercicios y planes de inicio
  Views/               Inicio, Agenda, Recordatorios, Entreno, Rutina/Hábitos/Retos,
                       Captura, Bienvenida, Ajustes
Tests/RitmoTests/      Pruebas de la lógica y capturas de pantalla automáticas (claro y oscuro)
Runner/                Proyecto completo con xcodegen: app, widgets, Siri y pruebas de interfaz
```

## Créditos

La sección de entrenamiento se inspira en el modelo de datos y las funciones de openGym (Duarte Santos, AGPL-3.0): estructura del catálogo de ejercicios, planes de inicio por días de la semana, registro de series, temporizador de descanso y récords. El código Swift y los textos de Life OS están escritos desde cero; no se copia código ni contenido multimedia de openGym.
