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
| Datos | guardar y volver a leer, archivos antiguos o de versiones nuevas, copia de seguridad, borrar todo, archivo dañado (se aparta a Copias, sin datos de ejemplo encima), elementos ilegibles que se descartan sin vaciar su lista, versión del formato (archivo antiguo sin versión y de la versión actual) |
| Sincronización | con una red simulada: solo se lee tu fila de la cuenta y se rechaza la de otro usuario; editar durante una subida, bajada con cambios sin subir, reintentos; con el archivo dañado no se sube nada hasta que eliges; tu cuenta con datos de una versión más nueva (pausa, sin tocar la cuenta) |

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
