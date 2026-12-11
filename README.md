# 💜 NiñasPro Hub

Plataforma integral web para la gestión académica, asistencia, seguimiento y coordinación de talleres de **NiñasPro**.

---

## 🏗️ Arquitectura y Tecnologías

- **Frontend:** Flutter Web (Dart 3.x / Flutter 3.x)
- **Backend as a Service:** Supabase (PostgreSQL 15/17 + Row Level Security + GoTrue Auth)
- **Infraestructura de Datos:** Migraciones versionadas en SQL + Pruebas unitarias de esquema y RLS con pgTAP
- **CI/CD:** GitHub Actions (Validación estricta en Pull Requests y despliegue automatizado a GitHub Pages y Supabase Cloud tras merge)

---

## 📁 Estructura del Proyecto

```text
ninas-pro-hub/
│
├── .github/                      # Automatización y CI/CD
│   ├── workflows/                # Pipelines de GitHub Actions
│   │   ├── ci-flutter.yml        # CI: Análisis estático, cobertura (>=80%) y build web
│   │   ├── ci-database.yml       # CI: Entorno local efímero y tests pgTAP
│   │   ├── cd-frontend.yml       # CD: Despliegue a GitHub Pages (solo si cambia frontend/**)
│   │   └── cd-database.yml       # CD: Despliegue a Supabase Cloud (solo si cambia supabase/**)
│   ├── ISSUE_TEMPLATE/           # Plantillas estandarizadas para User Stories
│   └── pull_request_template.md  # Template para asegurar DoD y checklist
│
├── frontend/                     # Aplicación Flutter Web (código cliente)
│   ├── lib/                      # Código fuente Dart/Flutter
│   │   ├── config/               # Configuración dinámica y resolución de entornos
│   │   ├── models/               # Modelos de dominio y sesión de la usuaria
│   │   ├── repositories/         # Acceso a datos sobre Supabase, un repositorio por dominio
│   │   ├── screens/              # Vistas por rol, acceso (auth/), Accesos (accesos/) y calendario de clases (calendario/)
│   │   ├── services/             # Autenticación (Supabase Auth) y salud del BaaS
│   │   ├── widgets/              # Componentes de UI y Healthchecker en tiempo real
│   │   └── main.dart             # Punto de entrada de la aplicación
│   ├── test/                     # Pruebas unitarias y de widgets (cobertura >= 80%)
│   ├── .env.example              # Plantilla de variables de entorno
│   ├── pubspec.yaml              # Dependencias de Flutter
│   └── Dockerfile.web            # Servidor Nginx ligero para despliegue local/contenedor
│
├── supabase/                     # Configuración del BaaS e Infraestructura de Datos
│   ├── config.toml               # Configuración del CLI local de Supabase (Auth, hooks, MFA)
│   ├── migrations/               # Scripts SQL versionados (tablas 3NF, RLS, triggers)
│   ├── templates/                # Correos de activación y recuperación
│   ├── seed.sql                  # Datos demo y cuentas por rol (solo local)
│   └── tests/database/           # Batería de pruebas unitarias de BD con pgTAP
│
├── .gitignore
├── LICENSE
└── README.md                     # Guía principal de inicio rápido
```

---

## ⚡ Inicio Rápido en Desarrollo Local

### Requisitos previos
- [Git](https://git-scm.com/)
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.x o superior)
- [Docker Desktop](https://www.docker.com/products/docker-desktop)
- [Node.js](https://nodejs.org/) (incluye `npx` para ejecutar Supabase CLI)

### 1. Iniciar Base de Datos Local (Supabase CLI)
```bash
# Levantar contenedores locales (PostgreSQL, Auth, Storage, Studio)
npx supabase start

# Ejecutar la batería de pruebas de base de datos con pgTAP
npx supabase test db
```
> El panel visual de administración local (Supabase Studio) estará disponible en `http://127.0.0.1:54323`.

### 2. Iniciar el Frontend (Flutter Web)
```bash
cd frontend

# Instalar dependencias
flutter pub get

# Ejecutar análisis estático (0 advertencias requeridas)
flutter analyze --fatal-infos --fatal-warnings

# Ejecutar pruebas unitarias con reporte de cobertura
flutter test --coverage

# Iniciar aplicación en Chrome (se conecta automáticamente a tu Supabase local)
flutter run -d chrome
```

> Después de cambiar `supabase/config.toml` o las plantillas de `supabase/templates/`, reinicia el stack (`npx supabase stop && npx supabase start`) para que Auth las tome. Las migraciones nuevas se aplican sin borrar datos con `npx supabase migration up`.

---

## 🔐 Autenticación y Accesos

### Cuentas demo (solo en local)
`supabase/seed.sql` crea estas cuentas, todas con la contraseña `NinasPro2026`:

| Correo | Rol |
|---|---|
| `directiva@ninaspro.cl` | Directiva (nacional). La primera vez inscribe su autenticador (MFA) |
| `camila.sepulveda@ninaspro.cl` | Equipo de Gestión, Sede Beauchef |
| `daniela.valenzuela@ninaspro.cl` | Tutora, Sede Beauchef |
| `valentina.soto@correo.cl` | Alumna, PCB Beauchef |

Los correos que envía Auth (invitaciones, activación y códigos de recuperación) llegan a **Mailpit**: `http://127.0.0.1:54324`. Para probar la invitación en local hay que levantar también las funciones con `npx supabase functions serve`.

### Flujos
- **Registro cerrado (US-04, US-05):** solo crea su cuenta quien tenga su correo autorizado en la vista **Accesos**. Solo la Directiva la tiene (*Ajustes → Accesos*) y autoriza cualquier rol y sede, incluidas las alumnas y la líder de sede. Al autorizar, la Edge Function `invitar-cuenta` envía una **invitación por correo** con un enlace de un solo uso (RF-2): la persona lo abre, crea su contraseña y entra. Mientras no la crea, figura en Accesos como *Invitación enviada, sin activar* y se le puede reenviar. Autorizar a una tutora o a alguien de Gestión desde Accesos crea su ficha en Voluntariado, que es la fuente de verdad del staff: un RUT que ya tiene ficha, cuenta o una autorización pendiente no se vuelve a autorizar con otro correo. Las autorizaciones que dejan las cargas masivas (voluntariado y alumnas) aparecen en Accesos como *Pendiente*, con **Enviar invitación**. Si el correo no sale, la autorización queda vigente 30 días y la persona puede entrar a *Primera vez: crear mi cuenta* con ese correo.
- **Intentos sin permiso:** si alguien que no es de la Directiva intenta autorizar un correo, la base responde `403` y registra el intento en `auditoria_seguridad`. Lo mismo pasa con los registros de correos no autorizados y con los bloqueos de cuenta. Solo la Directiva puede leer esa tabla y nadie puede modificarla.
- **Recuperar la contraseña:** *¿Olvidaste tu contraseña?* envía un **código de 6 dígitos** que se ingresa en la misma pantalla. Funciona aunque el correo se abra en otro dispositivo. Hasta guardar la contraseña nueva, la sesión no da acceso a datos.
- **Bloqueo tras 3 intentos fallidos (US-06):** el tercer intento bloquea la cuenta y la app envía en ese momento un código de recuperación. Al definir la contraseña nueva, la cuenta queda desbloqueada.
- **Segundo factor de la Directiva (RNF-S-1):** la Directiva solo accede a los datos con un código TOTP verificado en la sesión (`aal2`). La primera vez escanea un QR con una app autenticadora (Google Authenticator, Microsoft Authenticator o similar). Después ingresa el código en cada inicio de sesión. Para volver a inscribirlo en local, borra su factor en *Studio → Authentication → Users*.

### Configuración manual en Supabase Cloud
`cd-database.yml` aplica las migraciones (`supabase db push`), pero **no** sube `config.toml`. Ese archivo tiene valores de desarrollo, como `site_url = localhost:3000` y `max_frequency = 1s`. Por eso, en el panel del proyecto hay que configurar a mano:

1. **Authentication → Hooks:**
   - *Before User Created* → `public.hook_before_user_created`.
   - *Password Verification Attempt* → `public.hook_password_verification_attempt`. **Solo existe en los planes Teams y Enterprise**: en el plan Free no se puede activar, y entonces no hay bloqueo tras 3 intentos (DEF-07).
2. **Authentication → Email Templates:**
   - *Confirm signup* con el contenido de `supabase/templates/confirmacion.html`.
   - *Reset password* con el contenido de `supabase/templates/recuperacion.html`, que usa `{{ .Token }}`.
   - *Invite user* con el contenido de `supabase/templates/invitacion.html` (enlace con `token_hash` y `type=invite`). Sin esta plantilla el enlace de Supabase no lo puede canjear la app.
   - Los asuntos están en `config.toml`.
3. **Authentication → Multi-Factor:** TOTP habilitado (inscripción y verificación).
4. **Authentication → URL Configuration:**
   - *Site URL* = `https://rhussu.github.io/NinasPro-Hub/`.
   - La misma URL en *Redirect URLs*.
5. **Authentication → Providers → Email:**
   - Confirmación de correo activa.
   - OTP de 6 dígitos con vencimiento de 3600 s.
   - Contraseña mínima de 10 caracteres con minúsculas, mayúsculas y dígitos.
6. **SMTP propio** (*Authentication → SMTP Settings*). El SMTP de Supabase solo envía unos pocos correos por hora y únicamente al equipo del proyecto. **La invitación por correo (RF-2) lo necesita**: sin él, las invitaciones a personas fuera del equipo no llegan y deben usar *Primera vez*.
7. **Edge Functions:** `cd-database.yml` despliega `invitar-cuenta` con `supabase functions deploy`. Usa las claves que Supabase entrega a todas las funciones (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`); no hay secretos que agregar.

---

## 🗓️ Catálogo, instancias y calendario

Estas vistas ya leen y escriben en Supabase (`CatalogoRepository`). Las vistas sin repositorio propio siguen con los datos del mockup hasta sus PR.

- **Sedes y cursos (US-01):** la Directiva los administra en *Ajustes → Sedes* y *Ajustes → Cursos*. El nombre de la sede y el código del curso son únicos sin distinguir mayúsculas, tildes, espacios ni signos (`clave_nombre`). Si un nombre nuevo se parece mucho a otro (un error de tipeo o el prefijo "Sede"), la app pide confirmación. Una sede o un curso se puede eliminar mientras no tenga instancias, personas asignadas ni accesos pendientes. Si los tiene, el botón queda deshabilitado y explica qué lo usa. La coordinadora que se muestra es la líder de sede del Equipo de Gestión, asignada al autorizar su correo en **Accesos**.
- **Instancias (US-02):** en *Ajustes → Instancias y sesiones* la Directiva elige sede, curso, fechas, día y horario. La RPC `crear_instancia_curso` genera en la misma transacción una sesión `programada` por semana. No se pueden insertar instancias ni clases directamente. Si ya existe la misma instancia (curso, sede y período), la app pide confirmación y la crea como **sección paralela** (B, C…), con su propio cronograma.
- **Calendario (US-03):** Gestión lo abre desde *Ajustes → Gestión de la sede → Calendario de clases* y ve solo los cursos vigentes de su sede. La tutora ve el *Cronograma* de su curso en solo lectura. La Directiva lo abre al tocar una instancia. Una sesión programada se puede suspender con un motivo, y queda fuera del pase de lista y del porcentaje de asistencia (`asistencia_inscripcion`). También se puede reanudar o sumar una **sesión especial** con fecha y horario propios (RPC `agregar_sesion_especial`).

---

## 👧 Alumnas, cargas masivas y autorizaciones

La sección **Alumnas** de la Directiva ya usa Supabase (`AlumnasRepository`). **La gestión de las alumnas es solo de la Directiva:** fichas, inscripciones, cargas, retiros, autorizaciones, revocaciones y accesos. El Equipo de Gestión opera el semana a semana (clases y coordinación con las tutoras) y la base le responde `403` si intenta escribir datos de alumnas. Esto corrige un error de los requisitos que se arrastró a las historias US-04, US-10 y US-11.

- **Nómina:** una fila por inscripción (vista `nomina_alumnas`, solo para la Directiva). Muestra asistencia, consentimiento de datos, aptitud para fotos y estado.
- **Carga masiva (US-07, US-08):** *Carga masiva* acepta CSV UTF-8 (con coma o punto y coma) y XLSX. La app revisa la estructura: si las columnas no son exactamente las de la plantilla (*Descargar plantilla*), el archivo se rechaza completo y se informa qué falta o qué está desalineado. Luego la RPC `importar_alumnas` con `p_solo_validar` revisa cada fila sin guardar nada: **nueva**, **ya tiene ficha**, **ya inscrita** en el curso, **conflicto** o **con errores**.
  - Conflictos: RUT repetido en el archivo, RUT con ficha cuyos datos difieren de la planilla (se muestra cada diferencia), y correo de la alumna que ya usa otra persona.
  - Errores: RUT con dígito verificador incorrecto, falta el correo o el teléfono del apoderado/a, fecha de nacimiento no válida, etc.
  - Cada uno se avisa y se resuelve **ahí mismo** con el menú ⋯ de la fila: corregir datos, usar una de las filas repetidas, mantener o actualizar la ficha, inscribir sin correo o descartar. Las filas por resolver también se descargan como CSV.
  - *Confirmar carga* inscribe lo resuelto en una sola transacción como `preinscrita`. Lo que siga sin resolver queda en `conflictos_importacion` y se resuelve **después** desde *Alumnas → Conflictos de importación*: al quedar sin conflictos se inscribe en su curso.
- **Ficha única por RUT e inscripción individual (US-09):** el RUT se valida con módulo 11 y se compara sin puntos ni guion (`normalizar_rut`). Si ya existe, se reutiliza la ficha y solo se agrega la inscripción; si sus datos difieren, se avisa para mantenerla o actualizarla (también en la inscripción individual). Si la fila trae el correo de la alumna, ese correo queda autorizado para crear su cuenta. Alumnas, apoderados e inscripciones solo se crean con la RPC. El retiro (RPC `retirar_inscripcion`) exige fecha y motivo, y conserva la asistencia.
- **Autorizaciones (US-10, US-11):** en la ficha se registra el tratamiento de datos y cada canal de imagen (RPC `registrar_autorizaciones`). Un canal sin respuesta queda no autorizado. Para otorgar algo hay que adjuntar el documento firmado (PDF, PNG o JPG de hasta 5 MB). El documento se guarda en el bucket privado `autorizaciones` (`<alumna_id>/<archivo>`), que Storage cifra en reposo, y se abre con una URL firmada de 60 s. Al otorgar el tratamiento de datos, las preinscripciones pasan solas a `activa`. Sin él, la inscripción no puede activarse ni registrar asistencia. Las preinscritas que siguen sin consentimiento tras 2 sesiones desde su inscripción aparecen destacadas en la nómina.
- **Pendientes de consentimiento para Gestión (RF-4 E1, migración 26):** la RPC `consentimientos_pendientes()` lista las preinscritas de cursos vigentes con 2 o más sesiones (no suspendidas, contadas con la fecha de Chile) sin la autorización de datos otorgada, con el contacto de la apoderada y sin el RUT. Gestión ve las de su sede en su inicio y en *Ajustes → Consentimientos pendientes*. La Directiva ve todas. A la tutora y a la alumna la base les responde `403` y registra el intento. Gestión solo contacta a la apoderada: la autorización la sigue registrando la Directiva.
- **Revocación (US-12):** *Revocar autorización* desactiva uno o varios canales desde la fecha de la solicitud y guarda el motivo. `evidencia_apta_canal(evidencia, canal)` calcula la aptitud de cada foto: las de clases desde esa fecha dejan de ser aptas para el canal revocado (salvo que los rostros estén censurados), y las anteriores conservan su aptitud.

---

## 👩‍🏫 La clase en el aula: asistencia, participación y podio

La clase de Tutora y de Gestión ya usa Supabase (`ClaseRepository`). La tutora ve los cursos a los que está asignada (`tutores_instancia`) y Gestión, los de su sede. Si opera más de uno, elige el curso arriba de la pantalla. La **clase actual** es la última no suspendida cuya fecha ya llegó: la de hoy o, durante la semana, la del último día de clases. Las alertas de deserción siguen con los datos del mockup hasta el PR 7.

- **Pase de lista (US-13):** todas parten como Presente y la tutora alterna Presente ↔ Ausente. Las Justificadas aparecen con 🔒 y solo las cambia el Equipo de Gestión de la sede. Las preinscritas sin consentimiento no aparecen. El primer guardado deja la clase en `realizada`. Ni las clases futuras ni las suspendidas admiten registros.
- **Correcciones (US-15, US-33 escenario 3):** en el historial semana a semana, *Corregir lista* reabre una clase anterior, o *Pasar lista* si quedó sin registrar. Cada lista muestra quién hizo la última edición y a qué hora.
- **Ejercicios, participación y podio (US-28, US-29):** se registran solo para las alumnas **presentes del pase de lista guardado**. El podio lleva un lugar por alumna presente, hasta tres y cada uno con una alumna distinta: con dos se elige quién quedó primera y quién segunda, y con una sola, queda primera (migración 17). Si una alumna pasa a ausente, pierde su participación y su lugar en el podio de esa clase.
- **Asistencia de tutoras (US-33, RF-24):** la pasa la **tutora designada** para la clase o el Equipo de Gestión de la sede, con el equipo asignado al curso, que parte como presente. La tutora designada es la que tiene en esa clase un rol marcado *Pasa la lista de tutoras* (`rol_tarea_tutor.pasa_lista_tutoras`, migración 26). En el seed es «Foto y Asistencia». Ella ve *Asistencia de tutoras* en *La clase de hoy* de su menú ☰ y una tarjeta en su inicio; desde el mismo menú puede corregir las clases en que estuvo designada, y las demás le quedan en solo lectura. `guardar_asistencia_tutores` aplica la misma regla y responde `42501` a cualquier otra tutora.
- **Sin conexión (US-14, US-34):** cada guardado se escribe primero en el navegador (IndexedDB con `sembast_web`, `lib/data/offline/cola_sincronizacion.dart`) y se intenta subir de inmediato. Si no hay red, la lista muestra *Pendiente de envío por falta de conexión*. Se reenvía sola al volver internet (`connectivity_plus`), cada 30 s o al deslizar hacia abajo. Un guardado nuevo de la misma lista reemplaza al pendiente anterior, y los pendientes de una cuenta nunca se suben con la sesión de otra. Si la nube rechaza un cambio pendiente al subirlo (por ejemplo, la clase se suspendió mientras tanto), la nubecita lo avisa.
- **Reglas en la base (migración 15):** las tablas de la clase solo se escriben con las RPC `guardar_asistencia_clase`, `guardar_participacion_clase`, `guardar_podio_kahoot` y `guardar_asistencia_tutores`. Las RPC son idempotentes: reenviar una lista no duplica ni escribe nada. En cada registro gana el **último guardado según la hora del dispositivo** (`p_guardado_en`, sin pasar de la hora del servidor). Así, una lista que llega tarde por falta de conexión no pisa una corrección hecha después por otra persona. Las lecturas son `lista_asistencia_clase` y `lista_asistencia_tutores`, que respetan la RLS. Solo se asigna a un curso a una voluntaria con la adhesión firmada y vigente; quien salió del voluntariado no aparece en el pase de lista de tutoras de las clases posteriores (migración 19).
- **Auditoría (migración 16):** el trigger `auditar()` guarda en `auditoria_cambios_datos` cada alta, cambio y borrado de la asistencia de alumnas y tutoras y de la participación. Registra el valor anterior y el nuevo (JSONB), la autora, la IP y el navegador. Los cambios del sistema quedan con autora `NULL`. Nadie puede escribir, modificar ni borrar las bitácoras (ni siquiera la Directiva), que solo la Directiva lee.

---

## 📝 Justificativos y evidencia fotográfica

Los justificativos (`JustificativosRepository`) y las fotos de la clase (`EvidenciasRepository`) ya usan Supabase (migración 18).

- **La alumna justifica (US-35):** con *Justificar Falta* en su portal elige la clase a la que faltará o faltó (`clases_para_justificar`: las de sus cursos, no suspendidas, donde no figura presente), un motivo tipificado (Salud, Académico / Pruebas, Familiar / Personal, Transporte / Clima u Otro) y explica con sus palabras. Por ahora el justificativo es solo texto, sin archivos adjuntos (US-36 queda fuera). Queda **pendiente** (RPC `enviar_justificativo`) y ve su estado y la observación de Gestión en *Mis Justificativos*. Solo puede haber un pendiente o aprobado por clase; tras un rechazo puede enviar otro.
- **Gestión resuelve (US-16, US-37):** la bandeja de la pantalla de Gestión filtra Pendientes, Aprobados y Rechazados. *Aprobar* deja la asistencia de esa clase en **justificada**, y *Rechazar* exige una observación para la alumna (RPC `resolver_justificativo`). *Ingresar justificativo* (menú ☰ → *Alumnas*) registra el aviso de la apoderada ya aprobado (`registrar_justificativo`), también para una clase futura. *Eliminar* (`eliminar_justificativo`) borra lo vinculado por error: si estaba aprobado, la asistencia vuelve a ausente. Cada cambio queda en la auditoría.
- **Justificativo por adelantado (US-16 escenario 2):** el justificativo se vincula a la clase y a la inscripción, no a la fila de asistencia. Al pasar lista, la alumna con un justificativo aprobado entra como justificada aunque la lista la traiga presente, y la tutora no puede cambiarla: para hacerlo, Gestión elimina el justificativo.
- **Tutoras, solo lectura (US-38):** en el pase de lista ven el estado del justificativo de cada alumna y, al tocarlo, el motivo general. No ven la explicación, y las RPC de resolución les responden `403`.
- **Privacidad (US-17, RB-8):** no hay campo de diagnóstico. La explicación es obligatoria, admite hasta 500 caracteres y lleva un aviso para no incluir datos de salud sensibles. Solo la leen la propia alumna, Gestión de la sede y la Directiva.
- **Foto de la clase (US-18, US-19):** después del pase de lista, *Fotos* abre la cámara o la galería del celular (`accept="image/*"`). La foto se comprime en el navegador con un canvas a JPEG de máximo 1920 px y menos de 1,5 MB (`services/compresion_imagen.dart`; el paquete `image` es el respaldo y lo usan las pruebas). Se sube al bucket privado `evidencias` (`<clase_id>/<archivo>`) y se registra con la fecha, la hora, el peso real del archivo y la tutora. Si hay presentes sin autorización de imagen, se listan, y para marcarla **apta** hay que confirmar que no son reconocibles o que sus rostros se cubrieron. Sin esa confirmación, la foto queda como respaldo interno (`apta_para_evidencia = false`). La base aplica la misma regla. Las fotos registradas no se borran (RB-10).
- **Evidencias pendientes (US-20):** la vista `evidencias_pendientes` lista las clases realizadas sin foto cuyo término (hora de Chile) fue hace más de 48 horas, con las tutoras del curso. Gestión las ve en su pantalla, solo las de su sede, y la clase sale de la lista al subir su foto.
- **Umbral del 70 % (US-37 escenario 2):** con un justificativo aprobado, el portal de la alumna baja su meta al 70 % (ver *Portal de la alumna*).

---

## 🤝 Voluntariado y roles de las tutoras

El voluntariado (`VoluntariadoRepository`) y los roles (`RolesRepository`) ya usan Supabase (migración 19). **Las fichas del voluntariado y la asignación a cursos son solo de la Directiva**; el Equipo de Gestión reparte los roles de cada clase de su sede.

- **Ficha antes que la cuenta (US-30):** la ficha (`voluntarios_detalle`) guarda RUT, nombre, correo institucional `@ninaspro.cl`, teléfono, institución u ocupación, rol (Tutora o Equipo de Gestión), sede e ingreso. Al crear la ficha se autoriza su correo por 30 días; cuando la voluntaria crea su cuenta, la ficha queda vinculada por el RUT. Si la autorización vence, *Renovar autorización* la vuelve a dar. La consola muestra si cada voluntaria ya tiene cuenta, tiene el correo autorizado o la autorización venció.
- **Carga masiva y alta individual (US-30 escenarios 1 y 3):** *Voluntariado → Carga masiva* acepta CSV UTF-8 y XLSX con las columnas de la plantilla (*Descargar plantilla*: `rut, nombres, apellidos, correo, telefono, institucion, rol, fecha_ingreso`). La RPC `importar_voluntarias` con `p_solo_validar` revisa cada fila sin guardar: RUT con módulo 11, RUT o correo repetidos en la planilla, correo de otra persona, rol desconocido o fecha futura. Al confirmar se cargan las válidas y las rechazadas se descargan con su motivo. *Nueva voluntaria* usa la misma RPC con una fila.
- **Ficha única por RUT en varias sedes (US-30 escenario 2):** un RUT que ya tiene ficha la conserva; la carga en otra sede le suma esa sede, y si estaba retirada la reincorpora. Una cuenta del voluntariado creada desde *Accesos* sin ficha recibe la suya al cargarla.
- **Adhesión y asignación a cursos (US-31):** en la ficha se registra la *Declaración de Conocimiento y Adhesión* con su fecha (`registrar_adhesion_voluntaria`). Solo una voluntaria activa, con la adhesión firmada y con su cuenta creada se asigna a un curso (`asignar_voluntaria_curso`); si el curso es de otra sede, su cuenta suma esa sede. Una asignación hecha por error se quita mientras no tenga clases ni roles registrados. Gestión ya no escribe en `tutores_instancia`.
- **Rol, salida y trayectoria (US-32):** el rol se cambia en la ficha y se aplica a la cuenta o a su autorización pendiente. *Registrar salida* (fecha entre el ingreso y hoy) desactiva la cuenta, anula la autorización pendiente y quita sus roles de las clases posteriores; la ficha y sus cursos se conservan (RB-10) y *Reincorporar* la devuelve. La vista `voluntariado` filtra por sede (la de su ficha, su cuenta y sus cursos), rol, curso y estado, y *Exportar* descarga lo filtrado como CSV (UTF-8 con BOM) o XLSX (`utils/exportacion.dart`).
- **Catálogo de roles (US-43 escenario 1):** la Directiva los administra en *Ajustes → Roles de tutoras* con nombre (único sin tildes ni mayúsculas), descripción, color, si es **obligatorio** en cada clase y si **pasa la lista de tutoras** (RF-24). Un rol que ya se asignó no se borra: se desactiva y deja de ofrecerse, y se puede reactivar.
- **Roles de cada clase (US-43 escenarios 2 a 4):** Gestión abre *Roles de Tutoras* desde el menú ☰ (*Equipo de tutoras*) o desde su tarjeta de inicio. Por defecto ve la **próxima clase** del curso (hoy incluida) y navega entre las demás. Cada tutora del curso, incluidas las de Gestión, puede tener **0, 1, 2 o más roles** en la misma clase (`guardar_roles_tutora`); al cambiarlos, los que siguen conservan su cumplimiento. La vista avisa qué roles obligatorios quedan sin cubrir. Las clases suspendidas no llevan roles.
- **Cumplimiento (US-44):** la tutora ve en su inicio *Tus roles · Clase N* con una casilla por rol y marca los suyos (`marcar_rol_cumplido`); Gestión de la sede puede marcar los de cualquiera. *Ver los roles del equipo* muestra a la tutora los roles y el cumplimiento de sus compañeras, sin poder editarlos. Su historial (*Mi asistencia*) muestra los roles de cada clase.
- **Auditoría:** los cambios de fichas, asignaciones a cursos, catálogo y roles de cada clase quedan en `auditoria_cambios_datos`.

---

## 📊 Dashboard, exportación, auditoría, portal y alertas

Estas vistas usan `ReportesRepository`, `PortalRepository` y `AlertasRepository` sobre la migración 20. Con ellas la app ya no tiene datos del mockup: `MockHubRepository` y `HubRepository` se retiraron.

- **Dashboard de la Directiva:** `resumen_sedes()` entrega por sede los cursos activos, las alumnas activas, la asistencia (presentes sobre los registros de las clases realizadas) y las voluntarias activas. `asistencia_por_clase()` alimenta el gráfico clase a clase.
- **Exportar (US-21, US-22):** la Directiva elige el reporte (asistencia con una fila por alumna y clase, nómina o participación), la sede, el curso, el rango de fechas y el formato. `exportar_reporte()` arma el reporte en la base, y en la misma llamada registra la descarga en `auditoria_accesos_descargas` con la usuaria, la sede, el curso, el formato y la cantidad de filas. La vista previa muestra 10 filas y no se registra. El **modo disociado** reemplaza RUT, nombres y apellidos por `ALUMNA-001`, `ALUMNA-002`…, con el mismo código en todo el archivo. Sin registros, el archivo trae solo los encabezados. Gestión exporta solo su sede: si pide otra, la base responde `403` y registra el intento. La nómina, con los consentimientos, la exporta solo la Directiva.
- **Auditoría (US-23, US-24):** además de la clase, los justificativos y el voluntariado, ahora se auditan las fichas de alumnas, los apoderados, las inscripciones, las autorizaciones y las alertas. Las tres bitácoras (cambios, descargas y seguridad) tienen triggers que rechazan `UPDATE`, `DELETE` y `TRUNCATE`, incluso para el administrador de la base. `consultar_auditoria()` las une y filtra por fechas, usuaria (nombre o correo), tipo (modificación, exportación, acceso denegado o seguridad) y RUT de la alumna. El filtro por RUT trae sus cambios, las descargas que la identificaban y los intentos de leer su portal (ARCO). Al tocar un evento se ven el valor anterior y el nuevo. Gestión ve solo lo ocurrido en su sede.
- **Lecturas denegadas (US-06 escenario 2, US-27 escenario 3):** `lista_asistencia_clase`, `lista_asistencia_tutores`, `roles_clase`, `portal_alumna`, `exportar_reporte` y `consultar_auditoria` responden `403` a quien no tiene acceso y registran el intento (`acceso_denegado`) en `auditoria_seguridad`, con la cuenta y el recurso pedido.
- **Portal de la alumna (US-25, US-26, US-27):** `portal_alumna()` arma el portal de la alumna autenticada, con su curso activo o, si se retiró, el último. Una clase **justificada sigue contando como ausente**: el justificativo aceptado solo baja la **meta** del mínimo del curso (80 %) al 70 %, una vez, tenga uno o varios. Las **asistidas** son las presentes más las justificadas que recupera con ejercicios (25 ejercicios recuperan 1 clase y 50, 2; nunca más que sus faltas justificadas). La nómina de la Directiva cuenta solo las presentes (migración 21). Bajo la meta, el portal le dice cuántas clases le faltan de las que quedan, siempre con mensajes de motivación y sin avisos de riesgo (US-40 escenario 4). El cronograma muestra la asistencia de cada sesión, las suspendidas y un *Ver recursos* con los enlaces HTTPS de la clase, que se abren en una pestaña externa. Con el id de otra alumna, la base responde `403` y registra el intento.
- **Historial del portal (RF-14 A4, E2, E3, migración 26):** `portal_alumna()` también trae `historial`, con los otros cursos de la alumna (activos, retirados o egresados) del más reciente al más antiguo. Cada uno trae su asistencia clase a clase, su porcentaje final con la meta de ese curso, los ejercicios y los podios, en solo lectura. Las preinscripciones no entran. El portal muestra *Mis cursos anteriores* solo si hay alguno. Si la matrícula vigente está retirada o el curso ya terminó, el portal es de solo lectura y no ofrece *Justificar Falta*.
- **Alertas de deserción (US-39, US-40):** un trigger sobre la asistencia detecta **3 inasistencias seguidas sin justificar** (las clases suspendidas no cuentan; una presente o justificada corta la racha) y mantiene **una sola alerta sin atender** por alumna: otra falta de la misma racha la actualiza y no crea otra. Si al justificar o corregir una falta ya no quedan 3 seguidas, la alerta sin atender se elimina (queda en la auditoría). Una alerta ya contactada no se repite para la misma racha. Gestión de la sede ve las alertas en su inicio y en *Alertas de deserción*, con el teléfono y el correo de la apoderada, y registra lo conversado (`registrar_contacto_alerta`, observación obligatoria). Las dos vistas llevan una nota metodológica: las alertas son para acompañar, no para clasificar. Las tutoras y las alumnas no ven las alertas.

---

## 🧭 Menú ☰ y Ajustes: acceso a todo lo de cada perfil

La pantalla principal de cada rol es un **resumen** y no cambió. En Gestión y Tutora, todas las **acciones** están en el **menú ☰** de la barra superior (arriba a la izquierda): las del antiguo Speed Dial (⚡) y las que antes se listaban en Ajustes, con su nombre y agrupadas por familia. El cambio responde a las pruebas con usuarias del 2026-12-07 (ver `docs/pruebas/feedback-usuarias.md`). **Ajustes** (el engranaje) queda para los ajustes: el perfil, la apariencia y la cuenta.

- **Las mismas vistas:** cada pantalla principal registra en `RegistroAccesos` (`screens/ajustes/accesos_rol.dart`) sus acciones por familia, y el menú ☰ (`screens/ajustes/menu_acciones.dart`) las dibuja. No hay copias de pantallas: si la tutora cambia de curso desde el menú, la pantalla principal cambia con ella. Si una vista necesita la conexión y no la hay, la acción lo explica en vez de esconderse.
- **Menú ☰:** cada familia se despliega al tocarla (parte abierta *La clase de hoy*) y todo el menú se desplaza junto. Lo pendiente aparece con un número en la acción, en su familia y junto al ☰ (pase de lista de hoy, justificativos por aprobar, consentimientos, alertas y clases sin foto). Tiene un buscador que no distingue tildes ni mayúsculas. Tocar una acción cierra el menú y abre la vista.
- **Tutora:** *La clase de hoy* (pasar lista con historial, correcciones y justificativos, ejercicios, fotos, podio Kahoot, el curso si opera más de uno y, si está designada, la asistencia de tutoras), *Mi curso* (cronograma, planificación y recursos) y *Mi trabajo como tutora* (mi asistencia y roles de la clase).
- **Equipo de Gestión:** *La clase de hoy* (lo mismo de la tutora, más la asistencia de tutoras y la planificación), *Alumnas* (bandeja de justificativos con filtros, ingresar justificativo, consentimientos pendientes RF-4 E1, alertas de deserción y accesos de alumnas), *Equipo de tutoras* (roles de la clase, voluntariado de la sede y mi asistencia) y *Sede y reportes* (calendario, evidencias pendientes > 48 h, encuestas, exportar y auditoría de su sede).
- **Alumna:** *Mi asistencia* (asistencia acumulada y cronograma clase a clase, *Justificar falta*, *Mis justificativos* y, si los tiene, *Mis cursos anteriores*), *Mi progreso* (ejercicios y podios Kahoot) y *Mi curso* (Classroom y Juez Virtual).
- **Directiva:** en *Ajustes → Inicio*, accesos directos a la consola (dashboard, exportar, auditoría, nómina, inscripción, carga masiva y conflictos de alumnas, fichas, alta y carga masiva del voluntariado), que cierran Ajustes y abren esa sección con su acción; el catálogo (sedes, cursos, instancias, calendario, roles de tutoras y accesos); y, aparte, **Gestión en todas las sedes**: la bandeja de justificativos (aprobar, rechazar o ingresar un aviso eligiendo el curso), las alertas y los roles de la clase de cualquier curso. Parten en *Todas las sedes* y se filtran dentro de la vista, con la sede de cada justificativo.
- **Permisos:** la base ya los daba (`gestiona_sede` incluye a la Directiva); `18_accesos_por_rol.test.sql` los fija: la Directiva opera lo de Gestión en todas las sedes, Gestión solo la suya y sin cambiar el voluntariado, y la tutora no lee la tabla de justificativos.

---

## 🔄 Estrategia de CI/CD y Calidad

Para garantizar estabilidad y seguridad, el repositorio implementa una política de **Pull Requests protegidos**:

**Ramas:**

`feature → premain` (beta/QA) → `main` (producción)

| Rama | Sitio | Base de datos |
|---|---|---|
| `premain` | `https://rhussu.github.io/NinasPro-Hub/beta/` | Proyecto Supabase **de prueba**, con `directiva@ninaspro.cl` y los datos ficticios de `seed.sql`, todas las cuentas con la clave de `BETA_CLAVE_CUENTAS` |
| `main` | `https://rhussu.github.io/NinasPro-Hub/` | Proyecto Supabase de producción |

En la beta se prueba y se miden los RNF antes de abrir el PR `premain → main`. Muestra la franja «BETA · datos de prueba».

1. **Pull Requests hacia `premain` o `main` (CI - Pruebas Selectivas):**
   - En cada PR se ejecutan solo los pipelines del código afectado, según filtros de ruta (`paths`):
     - **`CI - Flutter Web`**: se dispara si se modificó `frontend/**`. Valida el análisis estático estricto, que todos los tests pasen y la compilación web. Exige una **cobertura `>= 80%` global y en las reglas críticas** (`frontend/tool/cobertura.sh`) y publica el reporte de lcov como artefacto.
     - **`CI - Supabase Database`**: se dispara si se modificó `supabase/**`. Levanta una base efímera y corre las pruebas de integridad y de RLS con pgTAP.
     - **`CI - E2E`**: se dispara si se modificó `frontend/**` o `supabase/**`. Corre la app en Chrome headless contra un Supabase efímero con el seed (`flutter drive`).
   - **Bloqueo:** si algún test falla, GitHub bloquea el botón de Merge.
2. **Push a `premain` o `main` (CD - Despliegue Selectivo):**
   - **`CD - Deploy Supabase`**: se dispara si cambió `supabase/**`. `main` aplica las migraciones a producción y `premain` a la beta. En la beta, *Run workflow* con `crear_directiva=true` crea o actualiza la cuenta `directiva@ninaspro.cl` con la clave de `BETA_CLAVE_CUENTAS`. No borra nada (`supabase/beta/directiva.sql`). Con `cargar_datos_prueba=true` agrega una sola vez los datos ficticios de `seed.sql` (`supabase/beta/datos_prueba.sh`). Los casos que se agreguen después van como archivos `.sql` en `supabase/beta/casos/` (que se puedan ejecutar más de una vez) y se cargan con `cargar_casos_prueba=true`.
   - **`CD - Deploy GitHub Pages`**: se dispara si cambió `frontend/**` o `docs/pruebas/**`. Pages publica un solo sitio por repositorio, así que cada vez se compilan **las dos ramas**: `main` en la raíz y `premain` en `/beta/`. Junto con la beta se publican el informe de pruebas y la cobertura en `/beta/pruebas/`.
     - Hasta que este workflow llegue a `main`, un despliegue desde `main` con la versión anterior borraría `/beta/`.
3. **Medición de RNF (beta):** workflow manual sobre `premain`. Mide carga (k6), acceso cruzado, TLS y tiempos de despliegue contra la beta, guarda los resultados en `docs/pruebas/resultados/beta/` y vuelve a publicar el informe. Ver `docs/pruebas/plan-de-pruebas.md` y `pruebas-rnf/README.md`.

**Secretos para la beta** (Settings → Secrets and variables → Actions):
- `BETA_SUPABASE_URL`, `BETA_SUPABASE_ANON_KEY`, `BETA_SUPABASE_PROJECT_ID` y `BETA_SUPABASE_DB_PASSWORD`.
- `BETA_CLAVE_CUENTAS`: la contraseña de `directiva@ninaspro.cl` en la beta, y también la de las cuentas de prueba que use la medición.
- Variables (no secretas) para la medición: `BETA_CUENTAS_CARGA` y `BETA_CUENTAS_ACCESO` (ver `pruebas-rnf/README.md`).
- El proyecto beta se configura igual que el de producción (sección «Configuración manual en Supabase Cloud»), pero con *Site URL* y *Redirect URLs* = `https://rhussu.github.io/NinasPro-Hub/beta/`.
- En **Settings → Environments → github-pages** hay que permitir que `premain` despliegue.

---


## 🔒 Privacidad de Datos y Buenas Prácticas
> **IMPORTANTE:** NUNCA almacenar ni commitear datos reales de alumnas, tutores o voluntarias en el repositorio. Utilizar siempre datos sintéticos y mantener las credenciales privadas exclusivamente en variables de entorno locales (`.env`) o secretos de GitHub Actions.
