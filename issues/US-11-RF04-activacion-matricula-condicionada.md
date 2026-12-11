---
name: "Historia de Usuario"
about: "Plantilla ágil y directa para historias de usuario con trazabilidad a RF/RNF"
title: "US-11: Activación de Matrícula Condicionada y Alertas por Consentimiento Pendiente"
labels: ["user-story", "Must", "RF-04", "Gestion"]
assignees: ""
---

### 📌 Trazabilidad
- **Prioridad / Tipo:** Must (MVP)
- **Requisito funcional (Base):** RF-4 · Registro de autorizaciones del apoderado
- **Requisitos no funcionales (Indirectos):** RNF-S-5 (Cumplimiento normativo menores), RNF-M-1 (Pruebas unitarias de reglas críticas)
- **Reglas de negocio asociadas:** RB-1 (Consentimiento informado previo)

---

### 👤 Historia de Usuario
> **Como** integrante de la Directiva,  
> **quiero** que el sistema active la matrícula de la alumna únicamente tras registrar el consentimiento de datos y me alerte sobre autorizaciones pendientes tras dos sesiones,  
> **para** asegurar que ninguna menor participe sin respaldo legal y realizar gestiones de regularización a tiempo.

---

### ✅ Criterios de Aceptación
> *Condiciones necesarias para validar que la historia está lista.*
- [ ] **Escenario 1 (Transición automática a activa):** Dada una alumna en estado "preinscrita", cuando se registra su autorización de tratamiento de datos como "otorgada", entonces su inscripción transiciona automáticamente a estado "activa", permitiendo su inclusión en las listas de asistencia.
- [ ] **Escenario 2 (Bloqueo de pase de lista sin consentimiento):** Dada una alumna cuya autorización de tratamiento de datos sigue en estado "pendiente" o "no otorgada", cuando una tutora abre la lista de asistencia del curso, entonces la alumna no aparece como activa para ser evaluada ni listada para asistencia ordinaria (RB-1).
- [ ] **Escenario 3 (Alerta por consentimiento pendiente tras 2 sesiones):** Dada una alumna preinscrita cuya autorización permanece pendiente luego de transcurridas 2 sesiones del curso, cuando la Directiva abre la nómina de alumnas, entonces la alumna figura destacada como regularización urgente (filtro *preinscritas*).

---

### 🛠️ Tareas
- [ ] Backend / Lógica: Trigger / función en base de datos para actualizar `estado` de la tabla `inscripciones` a `activa` cuando `autoriza_tratamiento_datos = true`.
- [ ] Frontend / UI: Aviso de regularización urgente y filtro de preinscritas en la nómina de la Directiva (`directorio_alumnas_view.dart`).
- [ ] Pruebas mínimas: TC-06 (Caso de prueba que verifica que la inscripción no pasa a activa sin autorización previa de datos).

---

### 📝 Ajustes del MVP
- Como las autorizaciones son de la Directiva (US-10), la alerta de consentimiento pendiente se muestra en su nómina y no en el panel de Gestión (decidido el 2026-11-16).
- (2026-12-06, migración 26) Se vuelve al SRS (RF-4 E1): la alumna con la autorización pendiente tras 2 sesiones también aparece en la lista de **Gestión de su sede** (`consentimientos_pendientes()`), con el contacto de la apoderada. La Directiva sigue registrando las autorizaciones. Las sesiones se cuentan con la fecha de Chile (DEF-08). Pruebas: pgTAP 22 y `pendientes_historial_designada_test.dart`.
