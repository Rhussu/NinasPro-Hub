import 'package:flutter/material.dart';
import '../../config/ninaspro_colors.dart';
import '../../config/ninaspro_theme.dart';
import '../../models/hub_models.dart';
import '../../models/sesion_usuario.dart';
import '../../repositories/catalogo_repository.dart';
import '../../repositories/clase_repository.dart';
import '../../repositories/evidencias_repository.dart';
import '../../repositories/planificacion_repository.dart';
import '../../repositories/roles_repository.dart';
import '../../widgets/ninaspro_recursos_curso.dart';
import '../../widgets/ninaspro_skeleton.dart';
import '../ajustes/accesos_rol.dart';
import '../calendario/calendario_screen.dart';
import '../planificacion/planificacion_curso_view.dart';
import 'accesos_clase.dart';
import 'clase_sesion_controller.dart';
import 'clase_sesion_views.dart';
import '../gestion/gestion_tutoras_views.dart' show AsistenciaTutorasView, RolesSemanalesView, claseParaRoles;
import 'fotos_clase_view.dart';
import 'inicio_tutora_widgets.dart';

/// Pantalla móvil de inicio de la Tutora en NiñasPro Hub.
///
/// Es la misma base que la pantalla de Gestión, sin las funciones exclusivas de gestión
/// (justificativos, alertas, asistencia y roles de otras tutoras):
/// - Resumen: alumnas presentes, mi asistencia como tutora y mi rol de la semana (solo lectura).
/// - Recursos del curso (Classroom y Juez Virtual).
/// - Menú ☰ de acciones (en la barra superior) con la operación de la clase: US-13
///   asistencia, US-28 ejercicios, US-18/US-19 fotos ([FotosClaseView]) y US-29
///   podio Kahoot (vistas en [clase_sesion_views.dart]), su curso y su trabajo.
/// - En el pase de lista ve el estado de los justificativos, sin resolverlos (US-38).
/// - Si tiene en la clase un rol que pasa la lista de tutoras, es la tutora designada y
///   registra la asistencia del equipo (RF-24, US-33): tarjeta y menú ☰.
/// - Registra en [accesos] sus acciones por familia (la clase de hoy, mi curso y
///   mi trabajo como tutora): el menú ☰ de la barra superior las dibuja (ver [AccesoRol]).
class TutoraMobileScreen extends StatefulWidget {
  /// La clase real: cursos, pase de lista, participación y podio
  final ClaseRepository clase;

  /// Tutora autenticada
  final SesionUsuario sesion;

  /// Fotos de evidencia de la clase (US-18, US-19)
  final EvidenciasRepository? evidencias;

  /// Roles de cada clase y su cumplimiento (US-43, US-44)
  final RolesRepository? roles;

  /// Cronograma del curso en solo lectura (US-03)
  final CatalogoRepository? catalogo;

  /// Editor de la planificación de las clases del curso (RF-13)
  final PlanificacionRepository? planificacion;

  /// Acciones del menú ☰ de la tutora
  final RegistroAccesos? accesos;

  const TutoraMobileScreen({
    super.key,
    required this.clase,
    required this.sesion,
    this.evidencias,
    this.roles,
    this.catalogo,
    this.planificacion,
    this.accesos,
  });

  @override
  State<TutoraMobileScreen> createState() => _TutoraMobileScreenState();
}

class _TutoraMobileScreenState extends State<TutoraMobileScreen> {
  bool _cargando = true;
  bool _recargando = false;

  List<ClaseTutoraResumen> _historial = [];

  // Clase en curso, compartida con las pantallas de Gestión
  late final ClaseSesionController _clase;

  @override
  void initState() {
    super.initState();
    _clase = ClaseSesionController(repository: widget.clase, tutoraId: widget.sesion.perfilId)
      // Guardar el pase de lista cambia lo pendiente del menú ☰
      ..addListener(_avisarAccesos);
    widget.accesos?.registrar(_construirAccesos);
    _cargarDatos();
  }

  @override
  void dispose() {
    widget.accesos?.retirar(_construirAccesos);
    _clase
      ..removeListener(_avisarAccesos)
      ..dispose();
    super.dispose();
  }

  void _avisarAccesos() => widget.accesos?.avisar();

  // Cada cambio de la pantalla también actualiza las acciones del menú ☰
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    widget.accesos?.avisar();
  }

  Future<void> _cargarDatos() async {
    await _clase.cargar();
    await _cargarHistorial();
    if (!mounted) return;
    setState(() => _cargando = false);
  }

  Future<void> _cargarHistorial() async {
    try {
      _historial = await cargarHistorialTutora(
        clase: widget.clase,
        instanciaId: _clase.curso?.id,
        tutoraId: widget.sesion.perfilId,
        sesiones: _clase.sesiones,
        roles: widget.roles,
      );
    } catch (_) {
      // Sin conexión se mantiene el historial anterior
    }
  }

  Future<void> _elegirCurso(String instanciaId) async {
    await _clase.elegirCurso(instanciaId);
    await _cargarHistorial();
    if (!mounted) return;
    setState(() {});
  }

  // Recarga deslizando hacia abajo: sube lo pendiente y descarga los datos de la nube con el esqueleto
  Future<void> _recargar() async {
    setState(() => _recargando = true);
    await widget.clase.sincronizar();
    await _cargarDatos();
    if (!mounted) return;
    setState(() => _recargando = false);
  }

  // Próxima clase del curso: la de los roles que se muestran en el inicio (US-44 escenario 1)
  SesionClase? get _claseRoles => claseParaRoles(_clase.sesiones, _clase.hoy());

  List<RolEnClase> get _misRoles =>
      _historial.where((c) => c.sesion.id == _claseRoles?.id).firstOrNull?.roles ?? const [];

  Future<void> _marcarMiRol(RolEnClase rol, bool completada) async {
    final roles = widget.roles;
    if (roles == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final r = await roles.marcarCumplido(rol.tarea.id, completada);
    if (!r.ok) messenger.showSnackBar(SnackBar(backgroundColor: NinasProColors.error700, content: Text(r.error!)));
    await _cargarHistorial();
    if (!mounted) return;
    setState(() {});
  }

  // Los roles de todo el equipo, en solo lectura salvo los propios (US-44 escenario 3)
  Future<void> _abrirRolesEquipo() async {
    final roles = widget.roles;
    if (roles == null) return;
    await _abrirPantallaClase(
      'Roles del equipo',
      RolesSemanalesView(controller: _clase, roles: roles, perfilId: widget.sesion.perfilId),
    );
    await _cargarHistorial();
    if (!mounted) return;
    setState(() {});
  }

  // Planificación del curso: al volver se relee la clase de hoy, por si cambió su tema (RF-13)
  Future<void> _abrirPlanificacion(PlanificacionRepository repo) async {
    await _abrirPantallaClase(
      'Planificación del curso',
      PlanificacionCursoView(repository: repo, cursos: _clase.cursos, cursoInicialId: _clase.curso?.id),
    );
    await _clase.cargarCursoActual();
    if (!mounted) return;
    setState(() {});
  }

  Iterable<ClaseTutoraResumen> get _clasesRegistradas =>
      _historial.where((c) => c.estado != EstadoAsistencia.pendiente);

  /// Tiene en la clase un rol que pasa la lista de tutoras (RF-24). La base
  /// aplica la misma regla en `guardar_asistencia_tutores`.
  bool _designadaEn(String sesionId) => _historial.any(
    (c) => c.sesion.id == sesionId && c.roles.any((r) => r.rol.pasaListaTutoras),
  );

  /// Designada en la clase actual: ve la tarjeta en el inicio y la acción en la clase de hoy
  bool get _designadaHoy => _clase.sesionId.isNotEmpty && _designadaEn(_clase.sesionId);

  /// Designada en alguna clase del curso: puede abrir la lista desde el menú ☰ para corregirla
  bool get _designadaEnAlguna => _historial.any((c) => c.roles.any((r) => r.rol.pasaListaTutoras));

  Future<void> _abrirAsistenciaTutoras() async {
    await _abrirPantallaClase(
      'Asistencia de Tutoras',
      AsistenciaTutorasView(controller: _clase, puedeRegistrar: _designadaEn),
    );
    // Refresca mi asistencia al volver: puede haber marcado la propia
    await _cargarHistorial();
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _abrirPantallaClase(String titulo, Widget vista) =>
      abrirPantallaSecundaria(context, titulo, vista);

  Future<void> _abrirAsistencia() => _abrirPantallaClase('Asistencia', AsistenciaClaseView(controller: _clase));

  Future<void> _abrirEjercicios() => _abrirPantallaClase('Ejercicios', EjerciciosClaseView(controller: _clase));

  Future<void> _abrirFotos() =>
      _abrirPantallaClase('Fotos', FotosClaseView(controller: _clase, evidencias: widget.evidencias));

  Future<void> _abrirMiAsistencia() => _abrirPantallaClase(
    'Mi Asistencia',
    MiHistorialTutoraView(historial: _historial, sesionActualId: _clase.sesionId),
  );

  /// Acciones del menú ☰, por familia (antes en el ⚡ y en Ajustes)
  List<SeccionAccesos> _construirAccesos() {
    final curso = _clase.curso;
    final registradas = _clasesRegistradas;
    final catalogo = widget.catalogo;
    final planificacion = widget.planificacion;
    return [
      SeccionAccesos(
        'La clase de hoy',
        icono: Icons.co_present_rounded,
        resumen: 'Lista, ejercicios, fotos y Kahoot',
        [
          ...accesosClaseDeHoy(
            context,
            _clase,
            onElegirCurso: _elegirCurso,
            abrirAsistencia: _abrirAsistencia,
            abrirEjercicios: _abrirEjercicios,
            abrirFotos: _abrirFotos,
          ),
          // Solo la tutora designada (RF-24)
          if (_designadaEnAlguna)
            AccesoRol(
              icono: Icons.groups_rounded,
              titulo: 'Asistencia de tutoras',
              subtitulo: _designadaHoy
                  ? 'Hoy te toca pasar la lista del equipo'
                  : 'Las clases en que estás designada, para corregirlas',
              abrir: _abrirAsistenciaTutoras,
            ),
        ],
      ),
      SeccionAccesos(
        'Mi curso',
        icono: Icons.menu_book_rounded,
        resumen: 'Cronograma, planificación y recursos',
        [
          AccesoRol(
            icono: Icons.calendar_month_rounded,
            titulo: 'Cronograma',
            subtitulo: 'Las clases del curso, en solo lectura',
            abrir: catalogo == null || curso == null
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => CalendarioScreen(repository: catalogo, instanciaInicial: curso, soloLectura: true),
                    ),
                  ),
          ),
          AccesoRol(
            icono: Icons.edit_note_rounded,
            titulo: 'Planificación del curso',
            subtitulo: 'Tema, descripción y recursos de cada clase',
            abrir: planificacion == null ? null : () => _abrirPlanificacion(planificacion),
          ),
          ?accesoRecursosCurso(context, curso),
        ],
      ),
      SeccionAccesos(
        'Mi trabajo como tutora',
        icono: Icons.volunteer_activism_rounded,
        resumen: 'Tu asistencia y tus roles',
        [
          AccesoRol(
            icono: Icons.how_to_reg_rounded,
            titulo: 'Mi asistencia',
            subtitulo: '${registradas.where((c) => c.estado == EstadoAsistencia.presente).length} de '
                '${registradas.length} clases, con tus roles',
            abrir: _abrirMiAsistencia,
          ),
          AccesoRol(
            icono: Icons.assignment_ind_rounded,
            titulo: 'Roles de la clase',
            subtitulo: 'Marca los tuyos y mira los del equipo',
            abrir: widget.roles == null ? null : _abrirRolesEquipo,
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Deslizar hacia abajo recarga; mientras tanto se muestra el esqueleto de la pantalla
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: _cargando || _recargando ? const NinasProSkeletonInicio() : _buildPantallaPrincipal(),
      ),
    );
  }

  // Pantalla principal: resumen de la clase, mi asistencia, mi rol y recursos del curso
  Widget _buildPantallaPrincipal() {
    final registradas = _clasesRegistradas;
    final curso = _clase.curso;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        if (_clase.error != null) ...[
          AvisoErrorClase(mensaje: _clase.error!),
          const SizedBox(height: 14),
        ],
        if (_clase.cursos.length > 1) ...[
          SelectorCursoClase(cursos: _clase.cursos, cursoId: curso?.id, onCambiar: _elegirCurso),
          const SizedBox(height: 10),
        ],

        // Planificación de la clase de hoy, curso y sede
        BannerBienvenidaTutora(
          nombre: widget.sesion.nombres,
          sesion: claseDelBanner(_clase.sesiones, _clase.hoy()),
          hoy: _clase.hoy(),
          cursoNombre: curso?.nombre,
          sedeNombre: curso?.sedeNombre ?? widget.sesion.sedePrincipal?.nombre,
        ),
        const SizedBox(height: 14),

        if (curso == null && _clase.error == null) ...[
          const TarjetaConsejo(texto: 'Aún no tienes cursos asignados. El Equipo de Gestión te asigna a un curso de tu sede.'),
          const SizedBox(height: 10),
        ],

        Row(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: _clase,
                builder: (context, _) => TarjetaPresentesClase(
                  controller: _clase,
                  onTap: _abrirAsistencia,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              // Abre mi registro individual de clases y roles
              child: TarjetaMiAsistencia(
                asistidas: registradas.where((c) => c.estado == EstadoAsistencia.presente).length,
                registradas: registradas.length,
                onTap: _abrirMiAsistencia,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // RF-24: hoy es la tutora designada para pasar la lista del equipo
        if (_designadaHoy) ...[
          Card(
            key: const ValueKey('tarjeta-lista-tutoras'),
            elevation: 0,
            margin: EdgeInsets.zero,
            color: NinasProColors.accent100,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              leading: const Icon(Icons.groups_rounded, color: NinasProColors.accent900),
              title: const Text(
                'Hoy pasas la lista de tutoras',
                style: TextStyle(fontWeight: FontWeight.w800, color: NinasProColors.accent900),
              ),
              subtitle: const Text(
                'Tienes el rol designado: registra quién del equipo vino a la clase.',
                style: TextStyle(color: NinasProColors.accent900),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, color: NinasProColors.accent900),
              onTap: _abrirAsistenciaTutoras,
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Los roles los asigna el Equipo de Gestión; la tutora marca su cumplimiento
        TarjetaMisRoles(
          roles: _misRoles,
          numeroSesion: _claseRoles?.numeroSesion,
          mensajeSinRol: 'El Equipo de Gestión aún no te asigna roles para esta clase.',
          onMarcar: widget.roles == null ? null : _marcarMiRol,
          onVerEquipo: widget.roles == null ? null : _abrirRolesEquipo,
        ),
        const SizedBox(height: 10),

        // Recursos del curso (Classroom y Juez Virtual, US-26)
        if (curso != null && (curso.classroomUrl != null || curso.juezVirtualUrl != null)) ...[
          NinasProRecursosCursoCard(curso: curso),
          const SizedBox(height: 20),
        ],

        const TarjetaConsejo(
          texto: 'Tip: toca ☰ (arriba a la izquierda) para pasar lista, registrar ejercicios, '
              'subir la foto de la clase o guardar el podio Kahoot. Lo pendiente aparece con un número.',
        ),
      ],
    );
  }
}
