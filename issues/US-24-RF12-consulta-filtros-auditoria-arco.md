---
name: "Historia de Usuario"
about: "Plantilla ágil y directa para historias de usuario con trazabilidad a RF/RNF"
title: "US-24: Consulta y Filtros de Auditoría para Cumplimiento y Derechos ARCO"
labels: ["user-story", "Must", "RF-12", "Directorio"]
assignees: ""
---

### 📌 Trazabilidad
- **Prioridad / Tipo:** Must (MVP)
- **Requisito funcional (Base):** RF-12 · Registro de auditoría
- **Requisitos no funcionales (Indirectos):** RNF-S-2 (Mínimo privilegio), RNF-S-4 (Auditoría trazable), RNF-S-5 (Derechos ARCO Ley 19.628 / 21.719)
- **Reglas de negocio asociadas:** RB-6 (Acceso a datos según rol y sede)

---

### 👤 Historia de Usuario
> **Como** integrante del Directorio o del Equipo de Gestión (en sus sedes asignadas),
> **quiero** consultar la bitácora de auditoría mediante filtros avanzados por persona, alumna, tipo de acción y rango de fechas,  
> **para** atender solicitudes de derechos de acceso (ARCO) de apoderados que deseen conocer quién ha visualizado o modificado los datos de su hija.

---

### ✅ Criterios de Aceptación
> *Condiciones necesarias para validar que la historia está lista.*
- [ ] **Escenario 1 (Filtrado de bitácora por alumna para derecho de acceso):** Dado un apoderado que ejerce formalmente su derecho de acceso sobre los datos de su hija, cuando el Directorio filtra la auditoría por el RUT de la alumna, entonces el sistema despliega el historial completo de accesos, modificaciones y consultas vinculadas a esa menor.
- [ ] **Escenario 2 (Filtro por usuaria o voluntaria):** Dado un caso de sospecha de fuga de información o auditoría interna, cuando el Directorio filtra por el ID o correo de una voluntaria, entonces se listan todas las acciones ejecutadas por dicha cuenta en un rango de fechas.
- [ ] **Escenario 3 (Auditoría por rol y sede):** Directiva consulta el registro nacional; Gestión consulta los eventos de sus sedes asignadas. Tutora, Alumna y Comunicación no ven el visor; si invocan la RPC de consulta, se deniega y registra el intento.

---

### 🛠️ Tareas
- [ ] Frontend / UI: Panel de visor de auditoría con filtros por fecha, usuario, tipo de acción y RUT de alumna.
- [ ] Backend / Lógica: Políticas RLS y consultas optimizadas sobre `auditoria_cambios_datos` y `auditoria_accesos_descargas`.
- [ ] Pruebas mínimas: TC-16 (Verificación de consulta de auditoría filtrada por alumna para responder a solicitud de derecho de acceso).

---

### 📝 Ajustes del MVP
- Ajuste RF-12 posterior al MVP: Gestión reutiliza el visor desde Ajustes, con el alcance por sede que ya garantiza `consultar_auditoria`.
- La auditoría registra cambios, descargas y accesos denegados; no registra cada apertura de ficha (las "consultas" del escenario 1) (decidido el 2026-11-16).

- Las solicitudes de acceso a archivos se registran antes de firmar URLs; no prueban que la descarga terminó. Los respaldos de autorización se vinculan al RUT de la alumna; las fotos se vinculan solo a la clase, no a las identidades de quienes aparecen.
