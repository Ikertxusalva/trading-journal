# Cómo comprobar que Life OS funciona

Hay tres niveles de pruebas. Los dos primeros son automáticos y el tercero lo haces tú en el iPhone.

## 1. Pruebas de la lógica (automáticas)

Más de 100 comprobaciones de lo que hace la app por dentro:

| Sección | Qué se comprueba (ejemplos) |
|---|---|
| Calendario | crear, editar y borrar eventos; deshacer; eventos que cruzan la medianoche; eventos de todo el día; «A continuación» |
| Recordatorios | bandeja, «Hoy», «Mañana», «Programado»; completar, aplazar, mover; paso de «Mañana» a «Hoy» al cambiar de día |
| Añadir rápido | frases como «Dentista mañana a las 17:30», «Recuérdame llamar a mamá el viernes», «Cena con Ana el 24 a las 21 2h» |
| Hábitos | marcar y desmarcar, contadores, rachas, días que no tocan, resumen del día |
| Rutinas | progreso por pasos, agenda, rutinas en pausa |
| Retos | empezar, marcar días, abandonar, terminar |
| Entreno | planes de inicio, series, volumen, guardar y descartar, subida de peso propuesta, récords (1RM), repetir el último entreno |
| Salud | cálculo de la preparación, frases («Listo para apretar»…), informe semana / mes / año, Coach Life OS |
| DetoxM | totales, productividad, cambiar la categoría de una app, desconexiones |
| Widgets | mismos números que Inicio, agenda en orden, día nuevo a medianoche, marcar hábitos desde el widget y que llegue a la app, App Group con otro nombre (Sideloadly) |
| Datos | guardar y volver a leer, archivos antiguos o de versiones nuevas, copia de seguridad, borrar todo, archivo dañado (se aparta a Copias, sin datos de ejemplo encima), elementos ilegibles que se descartan sin vaciar su lista (también dentro de un hábito, un entreno, una rutina…), ajustes ilegibles que se apuntan, con el archivo dañado no se escribe ritmo.json, copias de una versión más nueva que no se restauran, versión del formato (archivo antiguo sin versión y de la versión actual) |
| Sincronización | con una red simulada: solo se lee tu fila de la cuenta y se rechaza la de otro usuario (también en la respuesta de la subida); editar durante una subida (también con la subida automática), bajada con cambios sin subir, conflicto real (pausa sin tocar la cuenta ni los datos de aquí, pregunta con las dos versiones, cada opción guarda la otra en Copias como `LifeOS-descartada-…` antes de aplicar, sin Copias no se aplica nada, sin conexión al elegir no se cambia nada, si tu cuenta cambia justo al elegir no se aplica nada, las descartadas no se borran solas, con «Actualiza Life OS» no se enseña la pregunta, textos con horas reales), cambios automáticos que no cuentan como tuyos (el iPhone viejo que solo pasa «Mañana» a «Hoy» no pisa tu cuenta), reintentos tras un error de red, respuesta de subida perdida; copias con nombre propio de tu cuenta sustituida y de lo de aquí antes de bajar; con el archivo dañado no se sube nada hasta que eliges; tu cuenta con datos de una versión más nueva (pausa, sin tocar la cuenta) |
| Cuenta | qué se decide al comparar con tu cuenta, qué se sube (sin Salud ni Tiempo de uso), correo, Apple y mensajes de error |
| En directo | actividades en directo del entreno, del foco y de la desconexión |
| iPhone | sincronización con el Calendario y los Recordatorios del iPhone |

Se ejecutan:

- **En GitHub**, en cada subida (paso «Pruebas de la lógica»). El resumen de la ejecución muestra la tabla con el resultado de cada prueba.
- **En tu iPhone**, en **Ajustes → Diagnóstico**. Son las mismas pruebas y trabajan sobre una copia en memoria, así que no tocan tus datos ni tus avisos.

## 2. Pruebas de interfaz (automáticas, en un iPhone simulado)

GitHub abre la app en un simulador y la usa como lo harías tú:

- abre todas las pestañas;
- escribe «Comprar pan para la prueba» en Añadir y comprueba que aparece en Recordatorios;
- escribe «Dentista mañana a las 17:30» y comprueba que entiende la fecha y la hora;
- marca un hábito en Inicio;
- empieza un entreno en modo foco, completa una serie, salta el descanso y lo guarda;
- minimiza el entreno y vuelve a él;
- abre Salud, cambia a DetoxM y vuelve;
- abre «Tu semana» y cambia entre Semana, Mes y Año;
- cambia el tema;
- abre Ajustes → Diagnóstico y comprueba que sale «Todo funciona».

Cada prueba guarda una captura del final (artefacto «pruebas-interfaz»).

## 3. En tu iPhone (a mano)

Lo que solo se puede probar en un iPhone de verdad: notificaciones, vibración, la app Salud y que los datos sigan ahí al cerrar la app.

En **Ajustes → Diagnóstico** tienes:

- **Este iPhone**: versión, si tus datos se leen y se pueden guardar, permiso de notificaciones y avisos programados, estado de Salud y si los widgets pueden leer tus datos (App Group).
- **Pruebas en vivo**: enviar una notificación de prueba, probar la vibración y conectar la app Salud.
- **Comprobación a mano**: 15 pasos para recorrer toda la app (widgets incluidos), con casillas que se guardan.
