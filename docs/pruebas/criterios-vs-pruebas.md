# Revisión de criterios contra pruebas

**Revisión:** 2026-12-06, sobre `premain` (0990a43) más la migración 26.
**Responsable:** Coni.
**Fuente de los criterios:** SRS «Grupo1_AvanceEscrito» (§3.1, tabla de RF, y §3.2, Gherkin y flujos de cada RF). Los casos TC están en [`casos.json`](casos.json).

Para cada criterio se buscó la prueba que lo verifica **tal como está escrito**. Se revisaron tres cosas: que la prueba exista, que compruebe lo que dice su nombre y que use los datos del criterio.

| Estado | Significado |
|---|---|
| ✅ Cubierto | Una prueba automatizada verifica el criterio. |
| 🟡 Parcial | Se verifica la regla, pero con otros datos, a otro nivel o sin una parte del criterio. |
| 🔴 Sin prueba | No hay una prueba que lo verifique (puede que la función tampoco exista). |
| ⚠️ Desvío | El sistema hace otra cosa que el SRS. Hay que validarlo con la contraparte (tarea de Nati) y después ajustar el SRS o el sistema. |

## Resumen

- **Criterios revisados:** 42 de 18 RF.
- **Resultado:** 28 ✅, 9 🟡, 4 🔴 y 1 ⚠️. Al final hay 3 puntos para validar con la contraparte: el ⚠️ y dos decisiones de diseño que quedaron marcadas como 🟡.
- **Corregido en este PR:**
  - RF-4 E1 (DEF-11), RF-14 A4/E2/E3 (DEF-12) y RF-24 «tutor designado» (DEF-10) pasan a ✅.
  - Se arregló un falso positivo en pgTAP 04 (DEF-09).
  - Se corrigió la fecha UTC de la nómina (DEF-08).
- **Ejecución local:** las 579 pruebas pgTAP corrieron sobre PostgreSQL 18 (PGlite).
  - Pasan 577.
  - Fallan 2 de `02_relational_integrity` solo por el código de error que cambió en PostgreSQL 18 (DEF-13). En la versión de Supabase pasan.
  - Las pruebas Flutter nuevas no se pudieron correr aquí. Las corre el CI del PR.

## RF-1 · Catálogo e instancias

| Criterio | Prueba | Estado | Observación |
|---|---|---|---|
| Instancia del 1 de agosto al 28 de noviembre, los sábados: se generan 18 sesiones y Gestión de la sede las ve | pgTAP 07 «se generan 18 sesiones» · `calendario_screen_test` | 🟡 | Las 18 sesiones están cubiertas. Que «Gestión de la sede las ve» se prueba en widgets con datos falsos, no contra la base. |
| Una clase suspendida no cuenta en la asistencia | pgTAP 07 «La clase suspendida no cuenta en el porcentaje» · pgTAP 22 (tampoco cuenta para los pendientes de consentimiento) | ✅ | |

## RF-2 · Cuentas y acceso

| Criterio | Prueba | Estado | Observación |
|---|---|---|---|
| Gestión de la sede A intenta crear una cuenta de tutora, de Gestión o de comunicación: se rechaza y se registra | pgTAP 06 «Gestión no puede autorizar cuentas de voluntariado» + «El intento de Gestión queda en la auditoría» | ✅ | |
| Gestión crea la cuenta de una alumna de su sede: la alumna recibe la invitación por correo | pgTAP 04, 06 y 25: Gestión recibe 42501 al autorizar y al invitar | ⚠️ | Decidido el 2026-12-11: Accesos (autorizar e invitar) es solo de la Directiva, también para las alumnas. Se quitó de Gestión la entrada «Accesos de alumnas» y la migración 28 dejó `invitaciones_sin_activar` solo para la Directiva. La prueba de pgTAP 04 pasaba por un falso positivo (DEF-09, ya corregido). Queda como desvío por validar con la contraparte. |
| La invitación por correo llega también a quienes entran por las cargas masivas | pgTAP 25 «Se puede invitar la autorización que dejó la carga…» | ✅ | Migración 28: en Accesos, las autorizaciones pendientes (de Accesos o de las cargas) tienen «Enviar invitación». Autorizar a una tutora o a Gestión desde Accesos crea su ficha en Voluntariado. |
| Bloqueo tras 3 intentos fallidos (TC-03) | pgTAP 05, 06 | 🟡 | Pasa en local. En Supabase Cloud (plan Free) no se puede activar el hook (DEF-07). |

## RF-3 · Nómina

| Criterio | Prueba | Estado | Observación |
|---|---|---|---|
| Planilla de 30 filas con 2 RUT inválidos: quedan 28 inscritas y las 2 rechazadas con su motivo | pgTAP 10 · `planilla_test` · `alumnas_screens_test` | 🟡 | La regla está cubierta (módulo 11, motivo por fila), pero con planillas más chicas. Se sugiere un caso con exactamente 30/2, que también sirve para AT-3. |
| Una alumna de la sede A en 2025 que se inscribe en la sede B en 2026: una sola ficha con dos inscripciones | pgTAP 09 «Sigue habiendo una sola ficha» + «dos inscripciones independientes» | ✅ | |

## RF-4 · Autorizaciones del apoderado

| Criterio | Prueba | Estado | Observación |
|---|---|---|---|
| Al añadir la alumna al curso se registran sus autorizaciones de datos y de imagen | pgTAP 09 (`registrar_autorizaciones`) · `alumnas_screens_test` (ficha) | ✅ | |
| Paso 4: al otorgar la autorización de datos, la inscripción pasa a activa | pgTAP 09 «no pasa a activa sin el consentimiento» (TC-06) · pgTAP 22 | ✅ | |
| Alumna sin autorización de imagen: la tutora es advertida antes de marcar la foto como apta | pgTAP 14 «Se listan las presentes sin autorización de imagen» · `justificativos_evidencias_test` | ✅ | |
| A1: la revocación deja las fotos posteriores no aptas | pgTAP 09 (`evidencia_apta_canal`) | ✅ | |
| E1: tras dos sesiones con la autorización pendiente, la alumna aparece en la lista de pendientes del Equipo de Gestión | pgTAP 22 (§1, 11 pruebas) · `pendientes_historial_designada_test` (RF-4 E1) | ✅ | **Nuevo** (DEF-11). Antes solo se destacaba en la nómina de la Directiva. |

## RF-5 · Asistencia de alumnas

| Criterio | Prueba | Estado | Observación |
|---|---|---|---|
| Clase de 30 alumnas, 3 ausentes: 27/3 con autora y hora | E2E-01 · `clase_repository_test` · pgTAP 11 | 🟡 | La E2E marca 3 ausentes sobre la nómina del seed, que no tiene 30 alumnas. La regla (autora y hora) está cubierta. |
| Sin conexión: aviso de pendiente y envío al volver la conexión | `cola_sincronizacion_test` · `clase_repository_test` (sin red) · `hub_screens_test` (nube) | 🟡 | Automatizado. Falta la prueba en Android y iPhone físicos (TC-08). |
| A2/E2: dos tutoras guardan, gana la última | pgTAP 11 · `clase_repository_test` (TC-09) | ✅ | |

## RF-6, RF-7 y RF-8 · Justificativos

| Criterio | Prueba | Estado | Observación |
|---|---|---|---|
| RF-6: la alumna redacta su justificativo en el portal | pgTAP 14 · `justificativos_evidencias_test` (TC-19) | ✅ | |
| RF-7: Gestión resuelve y la tutora ve el estado | pgTAP 14 y 18 · `justificativos_evidencias_test` (TC-20) | ✅ | |
| RF-8: justificativo con su archivo adjunto, de visibilidad restringida | — | 🔴 | Hoy el justificativo es solo texto (US-36 quedó fuera). Es tarea de Anto. |

## RF-9 · Evidencia fotográfica

| Criterio | Prueba | Estado | Observación |
|---|---|---|---|
| La foto queda ligada a la clase con su fecha y su autora, y la clase deja de estar pendiente | pgTAP 14 · `justificativos_evidencias_test` | ✅ | |
| Una clase realizada hace más de 48 h sin foto aparece en las pendientes de Gestión | pgTAP 14 «figura pendiente, con sus tutoras» | ✅ | |
| Fotos sin conexión (R-1) | — | 🔴 | La cola sin conexión no sube fotos. Es tarea de Walter. |

## RF-10, RF-11 y RF-12 · Reportes y auditoría

| Criterio | Prueba | Estado | Observación |
|---|---|---|---|
| RF-10: dashboard | `directorio_screens_test` · pgTAP 16 (TC-24) | 🟡 | Hoy es por sede. El SRS y la tarea de Angie lo piden por curso. |
| RF-11: con el filtro de sede y período, la asistencia en CSV trae una fila por alumna y clase | pgTAP 16 «una fila por alumna y clase» | ✅ | |
| RF-12: una corrección conserva el valor anterior, la autora y la fecha | pgTAP 12 «La corrección guarda el valor anterior y el nuevo» | ✅ | |
| RF-12: una exportación registra quién la hizo, cuándo y con qué filtro | pgTAP 16 (`auditoria_accesos_descargas`) | ✅ | |
| RF-12 A1: quién **consultó** la ficha de una alumna | — | 🔴 | Solo se registran los accesos denegados, no las lecturas permitidas. Es tarea de Walter y Anto. |

## RF-14 · Portal de la alumna

| Criterio | Prueba | Estado | Observación |
|---|---|---|---|
| La alumna ve solo sus datos y los recursos de sus sesiones | pgTAP 16 · `reportes_portal_alertas_test` · acceso cruzado S2-09 a S2-16 | ✅ | |
| Al cambiar el identificador en la dirección recibe «no autorizada» | E2E-02 · pgTAP 16 y 22 | ✅ | |
| E1: el intento queda registrado | pgTAP 16 (`auditoria_seguridad`) | ✅ | |
| A4: consulta un período anterior en solo lectura, con su asistencia, su participación y su porcentaje final | pgTAP 22 (§2) · `pendientes_historial_designada_test` (RF-14) | ✅ | **Nuevo** (DEF-12). |
| E2: la inscripción retirada conserva la lectura | pgTAP 22 «La alumna retirada conserva la lectura de su curso» · test de widgets (sin «Justificar Falta») | ✅ | **Nuevo**. |
| E3: sin secciones anteriores, el portal no muestra el historial | pgTAP 22 «el historial viene vacío» · test de widgets | ✅ | **Nuevo**. |
| A2: responde la encuesta del mes (RF-21) | — | 🔴 | RF-21 no está implementado. Es tarea de Angie. |

## RF-16, RF-20, RF-23 y RF-25

| Criterio | Prueba | Estado | Observación |
|---|---|---|---|
| RF-16: 3 inasistencias seguidas sin justificar envían una alerta a Gestión | pgTAP 16 y 17 · `reportes_portal_alertas_test` (TC-21) | ✅ | |
| RF-20: cada alumna presente tiene su registro de participación en la clase | pgTAP 11 y 13 (TC-13) | ✅ | |
| RF-20: la alumna ve su propia participación, sin la de sus compañeras ni una comparación | pgTAP 16 (portal) | 🟡 | Se prueba que el portal trae solo lo propio. Que no haya un ranking es una decisión de diseño, no una prueba. |
| RF-23: planilla de 8 filas con 2 RUT inválidos: 6 fichas y 2 rechazadas | pgTAP 15 «6 fichas nuevas y 2 filas rechazadas» | ✅ | |
| RF-23: una ficha con dos participaciones | pgTAP 15 (TC-18) | ✅ | |
| RF-25: reparto semanal de roles | pgTAP 3 y 15 · `voluntariado_roles_*_test` (TC-23) | ✅ | |

## RF-24 · Asistencia de tutoras

| Criterio | Prueba | Estado | Observación |
|---|---|---|---|
| Clase con 8 tutores: un **tutor designado** marca 3 ausentes y guarda, y quedan 5/3 con autora y hora | `clase_repository_test` (TC-10, 8 con 3 ausentes) · pgTAP 11 y 22 (solo la designada o Gestión) · `pendientes_historial_designada_test` | ✅ | **Corregido** (DEF-10). Antes cualquier tutora de la sede podía guardar en la base, y la app solo se lo ofrecía a Gestión. |
| Sin conexión: aviso de pendiente y envío al volver | `cola_sincronizacion_test` (la misma cola que RF-5) | 🟡 | Igual que en RF-5: falta la prueba en dispositivos físicos (TC-08). |
| E2: dos tutoras guardan la misma lista: prevalece el último guardado y el anterior queda en el historial | pgTAP 11 «Un guardado anterior que llega tarde no pisa la corrección» · pgTAP 12 (auditoría) | 🟡 | El «historial» es la auditoría, que solo lee la Directiva. Hay que validar con la contraparte si basta con eso. |

## Pruebas de aceptación (AT) sin prueba automatizada equivalente

| AT | Qué falta |
|---|---|
| AT-1, AT-2 | Medición con tutoras reales (TC-36) y el corte de conexión en dispositivos físicos (TC-08). |
| AT-3 | El caso exacto de 30 filas con 2 RUT inválidos (ver RF-3). |
| AT-4 | El archivo adjunto del justificativo (RF-8, Anto). |
| AT-6 | La línea base del tiempo de reunir evidencia: necesita la entrevista con la Directiva. |

## Desvíos para validar con la contraparte (lista de Nati)

1. **RF-2:** las cuentas de alumnas las autoriza e invita la Directiva, no Gestión (decidido el 2026-12-11 por el equipo; falta validarlo con la contraparte).
2. **RF-24 E2:** el «historial» de la lista anterior es la auditoría, que solo ve la Directiva.
3. **RF-4 E1:** Gestión ve los pendientes y el contacto de la apoderada, pero la autorización la registra la Directiva. Hay que confirmar que esa separación de roles se mantiene.
