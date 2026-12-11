# Feedback de usuarias

Aquí se consolida lo que dicen las usuarias (tutoras, Gestión, Directiva y alumnas) en las sesiones de validación (TC-36, SRS §10.3), en el formulario anónimo y en las reuniones con la contraparte.

Cada comentario se resume en una fila y termina en una de estas decisiones:
- **Defecto:** pasa a [`defectos.md`](defectos.md) con su ID DEF-xx.
- **Mejora:** pasa al backlog como issue o historia.
- **Desvío del SRS:** pasa a la lista de validación con la contraparte (ver [`criterios-vs-pruebas.md`](criterios-vs-pruebas.md)).
- **Sin acción:** se explica por qué.

## Reglas
- **Sin datos personales:** ni nombre, ni correo, ni sede, ni rostros. Las participantes se identifican por perfil y número (P1-1, P1-2, P2-1…), igual que en `kit-usabilidad/planilla-observacion.csv`.
- **Formulario aparte:** el formulario anónimo se guarda separado del registro de consentimiento (SRS §10.3).
- **Comentarios resumidos:** se resume lo que se dijo, sin transcribir. Si una cita es necesaria, va entre comillas y corta.
- **Solo lo observado:** si nadie lo dijo ni se observó, no entra aquí.

## Fuentes

| Código | Fuente | Instrumento |
|---|---|---|
| OBS | Sesión observada (moderador y observador) | `kit-usabilidad/planilla-observacion.csv` |
| SUS | Cuestionario SUS al terminar | `kit-usabilidad/sus.csv` |
| FORM | Formulario anónimo de 5 preguntas | `kit-usabilidad/formulario-anonimo.csv` |
| CONT | Reunión o mensaje de la contraparte (Directiva de Niñas Pro) | Acta de la reunión |
| BETA | Uso de la beta por el equipo o la contraparte | Issue en GitHub |

## Registro

| ID | Fecha | Fuente | Perfil | RF / US | Comentario (resumen) | Tipo | Prioridad | Decisión | Vínculo |
|---|---|---|---|---|---|---|---|---|---|
| FB-01 | 2026-12-07 | OBS | T01 | RF-7, RF-24 | Las acciones no deberían estar en Ajustes: pide un menú general donde estén las distintas cosas. | mejora | alta | Menú ☰ de acciones por familia en la barra superior (Gestión y Tutora), con las acciones del ⚡ y las que estaban en Ajustes. Ajustes queda solo para el perfil, la apariencia y la cuenta. | README «Menú ☰ y Ajustes» |
| FB-02 | 2026-12-07 | OBS | T01 | RF-7 | Aparece mucha información de golpe en el inicio; debería estar más organizada. | mejora | media | En parte: las acciones salieron del inicio y de Ajustes al menú ☰. El equipo decidió mantener la información del inicio como está; reorganizarla queda para otra iteración. | Backlog |
| FB-03 | 2026-12-07 | OBS | T01 | US-37 | El botón *Eliminar* del justificativo, en el inicio, se puede apretar sin querer. | defecto | media | Pendiente: el inicio se mantiene. *Eliminar* ya pide confirmación; falta decidir si se separa de *Evaluar justificativo*. | Backlog |
| FB-04 | 2026-12-07 | OBS | T02 | RNF-U-3 | Bonita y bien, pero estrecha para un celular por cómo está compuesta: el texto se corta. Parece más pensada para escritorio. | mejora | media | En parte: el menú ☰ usa filas de ancho completo con el texto en varias líneas. Falta revisar en 360 px las pantallas donde se corta el texto. | Por revisar en la próxima sesión |
| FB-05 | 2026-12-07 | OBS | T02 | — | No le costó encontrar las funciones. | — | baja | Sin acción: comentario positivo. | — |
| FB-06 | 2026-12-07 | OBS | T03 | RF-7 | Bonita; los contenedores se ajustan bien y están resumidos, pero hay mucha información que podría desplegarse solo si se necesita. | mejora | media | En parte: las familias del menú ☰ se despliegan al tocarlas. La información del inicio se mantiene (ver FB-02). | README «Menú ☰ y Ajustes» |
| FB-07 | 2026-12-07 | OBS | T03 | US-37 | Confundió la sección de justificativos del inicio con un lugar para adjuntar justificativos. | mejora | media | En parte: *Ingresar justificativo* es ahora una acción con nombre en el menú ☰ (*Alumnas*). Falta aclarar el título de la sección del inicio. | Backlog |
| FB-08 | 2026-12-07 | OBS | T03 | RNF-U-1 | El rayito (⚡) no dice qué hace y una se pierde: pide agregarle palabras. | mejora | alta | Se reemplazó el ⚡ por el menú ☰, donde cada acción tiene ícono, nombre y para qué sirve. | README «Menú ☰ y Ajustes» |

**Columnas:**
- **Tipo:** `defecto`, `mejora`, `duda` o `desvío`.
- **Prioridad:** `alta` (impide la tarea), `media` (la tarea se completa con dificultad) o `baja` (de forma).
- **Vínculo:** el DEF-xx, el issue o el punto de la lista de desvíos.

## Qué validar en las próximas sesiones (iteración de diciembre)

Además de las tareas T1 a T3 del kit, se agregan tareas para las funciones nuevas:

| Tarea | Perfil | Qué se observa |
|---|---|---|
| T4 | P1 (tutora con el rol designado) | ¿Encuentra cómo pasar la lista de tutoras desde su inicio y la guarda sin ayuda? |
| T5 | P2 (Gestión) | ¿Entiende la lista de consentimientos pendientes y que la autorización la registra la Directiva? |
| T6 | P5 (alumna con un curso anterior) | ¿Encuentra su curso anterior y entiende que es de solo lectura? |

## Consolidado

Se completa al cerrar cada ronda de validación:
- **Participantes por perfil:** P1 = _, P2 = _, P3 = _, P5 = _.
- **H1:** % de tutoras con T1+T2 sin ayuda y en ≤ 180 s: _ (cumple si es ≥ 80 %).
- **H3:** SUS promedio _ (rango _ a _). Cumple si es ≥ 68.
- **Comentarios:** _ defectos (DEF-…), _ mejoras, _ desvíos y _ sin acción.
