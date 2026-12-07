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
| | | | | | *Aún no hay sesiones registradas.* | | | | |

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
