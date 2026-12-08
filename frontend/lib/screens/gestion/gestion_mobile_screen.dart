import 'package:flutter/material.dart';
import '../../config/ninaspro_colors.dart';
import '../../config/ninaspro_theme.dart';
import '../../models/hub_models.dart';
import '../../models/sesion_usuario.dart';
import '../../repositories/alertas_repository.dart';
import '../../repositories/catalogo_repository.dart';
import '../../repositories/clase_repository.dart';
import '../../repositories/encuestas_repository.dart' show EncuestasRepository;
import '../../repositories/evidencias_repository.dart';
import '../../repositories/justificativos_repository.dart';
import '../../repositories/planificacion_repository.dart';
import '../../repositories/roles_repository.dart';
import '../../repositories/reportes_repository.dart';
import '../../repositories/voluntariado_repository.dart';
import '../../widgets/ninaspro_recursos_curso.dart';
import '../../widgets/ninaspro_skeleton.dart';
import '../../widgets/ninaspro_speed_dial.dart';
import '../ajustes/accesos_rol.dart';
import '../calendario/calendario_screen.dart';
import '../directorio/directorio_voluntariado_view.dart';
import '../planificacion/planificacion_curso_view.dart';
import '../directorio/directorio_exportar_view.dart';
import '../directorio/directorio_auditoria_view.dart';
import '../tutora/accesos_clase.dart';
import '../tutora/clase_sesion_controller.dart';
import '../tutora/clase_sesion_views.dart';
import '../tutora/fotos_clase_view.dart';
import '../tutora/inicio_tutora_widgets.dart';
import 'alertas_desercion_view.dart';
import 'consentimientos_pendientes_view.dart';
import 'encuestas_resultados_view.dart';
import 'evidencias_pendientes_view.dart';
import 'gestion_tutoras_views.dart';
import 'justificativos_gestion.dart';
import '../../repositories/accesos_repository.dart';
import '../accesos/accesos_view.dart';

/// Pantalla móvil para el Equipo de Gestión de Sede en NiñasPro Hub.
///
/// Características clave:
/// - Todos los miembros del equipo de gestión son tutoras, pero tienen permisos extendidos de gestión de sede.
///   Por eso el Speed Dial da acceso a las mismas pantallas de clase que la Tutora
///   (asistencia, ejercicios, fotos y Kahoot), compartidas vía [ClaseSesionController].
/// - Pantalla principal con resumen de la sede, bandeja de justificativos, clases
///   sin foto tras 48 horas (US-20), consentimientos pendientes (RF-4 E1) y alertas activas.
/// - US-16/US-37: Aprobación, rechazo, registro y eliminación exclusiva de justificativos.
/// - US-39/US-40: Alertas de deserción de la sede y registro del contacto con la apoderada.
/// - Registra en [accesos] lo mismo que sus tarjetas y su Speed Dial, más el
///   calendario y el voluntariado de la sede, para que Ajustes llegue a todo.
class GestionMobileScreen extends StatefulWidget {
  /// La clase real: cursos de la sede, pase de lista de alumnas y de tutoras
  final ClaseRepository clase;

  /// Integrante del Equipo de Gestión autenticada
  final SesionUsuario sesion;

  /// Bandeja de justificativos de la sede (US-16, US-37)
  final JustificativosRepository? justificativos;

  /// Fotos de evidencia y clases sin foto tras 48 horas (US-18..US-20)
  final EvidenciasRepository? evidencias;

  /// Roles de cada clase del curso y su cumplimiento (US-43, US-44)
  final RolesRepository? roles;

  /// Alertas de deserción de la sede (US-39, US-40)
  final AlertasRepository? alertas;

  /// Calendario de clases de la sede (US-03)
  final CatalogoRepository? catalogo;

  /// Voluntariado de la sede (US-32, RF-1)
  final VoluntariadoRepository? voluntariado;

  /// Autorización de correos de alumnas de la sede (RF-2)
  final AccesosRepository? accesosRepository;

  /// Editor de la planificación de las clases de la sede (RF-13)
  final PlanificacionRepository? planificacion;

  /// Resultados de la encuesta mensual de los cursos de la sede (RF-21)
  final EncuestasRepository? encuestas;

  /// Reportes de una sede asignada (RF-11)
  final ReportesRepository? reportes;

  /// Entradas de Ajustes de Gestión
  final RegistroAccesos? accesos;

  const GestionMobileScreen({
    super.key,
    required this.clase,
    required this.sesion,
    this.justificativos,
    this.evidencias,
    this.roles,
    this.alertas,
    this.catalogo,
    this.voluntariado,
    this.accesosRepository,
    this.planificacion,
    this.encuestas,
    this.reportes,
    this.accesos,
  });

  @override
  State<GestionMobileScreen> createState() => _GestionMobileScreenState();
}

class _GestionMobileScreenState extends State<GestionMobileScreen> {
  bool _cargando = true;
  bool _recargando = false;

  /// Alertas de deserción de la sede (US-39)
  List<AlertaDesercionDetalle> _alertas = const [];

  /// Bandeja de justificativos; null sin conexión con la base
  BandejaJustificativosController? _bandeja;

  /// Clases realizadas hace más de 48 horas sin foto (US-20)
  List<EvidenciaPendiente> _evidenciasPendientes = const [];

  /// Preinscritas sin autorización de datos tras 2 sesiones (RF-4 E1)
  List<ConsentimientoPendiente> _consentimientos = const [];

  // Mi registro como tutora: asistencia y rol de cada clase del curso
  List<ClaseTutoraResumen> _miHistorial = [];

  // Clase en curso, compartida con las pantallas de Tutora
  late final ClaseSesionController _clase;

  @override
  void initState() {
    super.initState();
    _clase = ClaseSesionController(repository: widget.clase);
    final justificativos = widget.justificativos;
    if (justificativos != null) {
      // Aprobar, registrar o eliminar cambia la asistencia: se relee la clase
      _bandeja = BandejaJustificativosController(justificativos, alCambiarAsistencia: _clase.cargarCursoActual)
        ..fijarCurso(_delCurso);
    }
    widget.accesos?.registrar(_construirAccesos);
    _cargarDatos();
  }

  @override
  void dispose() {
    widget.accesos?.retirar(_construirAccesos);
    _clase.dispose();
    _bandeja?.dispose();
    super.dispose();
  }

  // Cada cambio de la pantalla también actualiza sus entradas en Ajustes
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    widget.accesos?.avisar();
  }

  Future<void> _cargarDatos() async {
    await _clase.cargar();
    _bandeja?.fijarCurso(_delCurso);
    await _bandeja?.cargar();
    await _cargarEvidenciasPendientes();
    await _cargarAlertas();
    await _cargarConsentimientos();
    await _cargarMiAsistencia();

    if (!mounted) return;
    setState(() => _cargando = false);
  }

  Future<void> _cargarConsentimientos() async {
    try {
      _consentimientos = await widget.alertas?.consentimientosPendientes() ?? const [];
    } catch (_) {
      // Sin conexión se mantiene la lista anterior
    }
  }

  Future<void> _abrirConsentimientos() async {
    final repo = widget.alertas;
    if (repo == null) return;
    await _abrirPantallaClase('Consentimientos pendientes', ConsentimientosPendientesView(repository: repo));
    await _cargarConsentimientos();
    if (mounted) setState(() {});
  }

  Future<void> _cargarAlertas() async {
    try {
      _alertas = await widget.alertas?.alertas() ?? const [];
    } catch (_) {
      // Sin conexión se mantienen las alertas anteriores
    }
  }

  Future<void> _refrescarAlertas() async {
    await _cargarAlertas();
    if (mounted) setState(() {});
  }

  Future<void> _registrarContacto(AlertaDesercionDetalle alerta) async {
    final repo = widget.alertas;
    if (repo == null || !await mostrarModalContactoAlerta(context, repo, alerta) || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(backgroundColor: NinasProColors.success700, content: Text('📞 Contacto registrado.')),
    );
    await _refrescarAlertas();
  }

  Future<void> _abrirAlertas() async {
    final repo = widget.alertas;
    if (repo == null) return;
    await _abrirPantallaClase(
      'Alertas de deserción',
      AlertasDesercionView(
        repository: repo,
        alCambiar: _refrescarAlertas,
        delCurso: _delCurso,
        esDeOtroCurso: _deOtroCurso,
      ),
    );
    await _refrescarAlertas();
  }

  Future<void> _elegirCurso(String instanciaId) async {
    await _clase.elegirCurso(instanciaId);
    // Justificativos, evidencias, consentimientos y alertas pasan al curso elegido
    _bandeja?.fijarCurso(_delCurso);
    await _cargarMiAsistencia();
    if (!mounted) return;
    setState(() {});
  }

  // Recarga deslizando hacia abajo: descarga los datos de la nube (~1 s simulado) mostrando el esqueleto
  Future<void> _recargar() async {
    setState(() => _recargando = true);
    await widget.clase.sincronizar();
    await _cargarDatos();
    if (!mounted) return;
    setState(() => _recargando = false);
  }

  Future<void> _cargarEvidenciasPendientes() async {
    try {
      _evidenciasPendientes = await widget.evidencias?.pendientes() ?? const [];
    } catch (_) {
      // Sin conexión se mantiene la lista anterior
    }
  }

  Future<void> _abrirFotos() async {
    await _abrirPantallaClase('Fotos', FotosClaseView(controller: _clase, evidencias: widget.evidencias));
    // Una foto nueva saca la clase de las pendientes (US-20 escenario 2)
    await _cargarEvidenciasPendientes();
    if (!mounted) return;
    setState(() {});
  }

  void _ingresarJustificativo() {
    final bandeja = _bandeja;
    if (bandeja == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Los justificativos necesitan la conexión con la base de datos.')),
      );
      return;
    }
    mostrarModalRegistrarJustificativo(context, bandeja, _clase);
  }

  List<AlertaDesercionDetalle> get _alertasActivas =>
      _alertas.where((a) => !a.atendida && _delCurso(a.instanciaId)).toList();

  /// Lo de abajo del inicio sigue al curso elegido arriba. Lo de un curso que no
  /// está en el selector (por ejemplo, uno ya terminado) se muestra igual, para
  /// no esconder pendientes.
  bool _delCurso(String? instanciaId) {
    final curso = _clase.curso;
    if (curso == null || instanciaId == null || instanciaId == curso.id) return true;
    return !_clase.cursos.any((c) => c.id == instanciaId);
  }

  /// La tarjeta muestra su curso y sede solo si no es el elegido arriba
  bool _deOtroCurso(String? instanciaId) => instanciaId != null && instanciaId != _clase.curso?.id;

  List<EvidenciaPendiente> get _evidenciasDelCurso =>
      _evidenciasPendientes.where((e) => _delCurso(e.instanciaId)).toList();

  List<ConsentimientoPendiente> get _consentimientosDelCurso =>
      _consentimientos.where((c) => _delCurso(c.instanciaId)).toList();

  // Carga mi registro individual como tutora: asistencia y rol por clase (US-33)
  Future<void> _cargarMiAsistencia() async {
    try {
      _miHistorial = await cargarHistorialTutora(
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

  Iterable<ClaseTutoraResumen> get _misClasesRegistradas =>
      _miHistorial.where((c) => c.estado != EstadoAsistencia.pendiente);

  Future<void> _abrirAsistenciaTutoras() async {
    await _abrirPantallaClase(
      'Asistencia de Tutoras',
      AsistenciaTutorasView(controller: _clase),
    );
    // Refresca mi asistencia y mis roles al volver
    await _cargarMiAsistencia();
    if (!mounted) return;
    setState(() {});
  }

  // Próxima clase del curso: la de los roles que se muestran en el inicio (US-44 escenario 1)
  SesionClase? get _claseRoles => claseParaRoles(_clase.sesiones, _clase.hoy());

  List<RolEnClase> get _misRoles =>
      _miHistorial.where((c) => c.sesion.id == _claseRoles?.id).firstOrNull?.roles ?? const [];

  Future<void> _marcarMiRol(RolEnClase rol, bool completada) async {
    final roles = widget.roles;
    if (roles == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final r = await roles.marcarCumplido(rol.tarea.id, completada);
    if (!r.ok) messenger.showSnackBar(SnackBar(backgroundColor: NinasProColors.error700, content: Text(r.error!)));
    await _cargarMiAsistencia();
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _abrirRolesSemanales() async {
    final roles = widget.roles;
    if (roles == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Los roles necesitan la conexión con la base de datos.')),
      );
      return;
    }
    await _abrirPantallaClase(
      'Roles de Tutoras',
      RolesSemanalesView(controller: _clase, roles: roles, perfilId: widget.sesion.perfilId, editable: true),
    );
    // Refresca "Tus roles" al volver
    await _cargarMiAsistencia();
    if (!mounted) return;
    setState(() {});
  }

  // Planificación de los cursos de la sede: al volver se relee la clase de hoy (RF-13)
  Future<void> _abrirPlanificacion(PlanificacionRepository repo) async {
    await _abrirPantallaClase(
      'Planificación del curso',
      PlanificacionCursoView(repository: repo, cursos: _clase.cursos, cursoInicialId: _clase.curso?.id),
    );
    await _clase.cargarCursoActual();
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _abrirEncuestas(EncuestasRepository repo) => _abrirPantallaClase(
    'Encuestas mensuales',
    EncuestasResultadosView(repository: repo, cursos: _clase.cursos, cursoInicialId: _clase.curso?.id),
  );

  // Abre una pantalla de la clase o de tutoras
  Future<void> _abrirPantallaClase(String titulo, Widget vista) =>
      abrirPantallaSecundaria(context, titulo, vista);

  Future<void> _abrirAsistencia() => _abrirPantallaClase('Asistencia', AsistenciaClaseView(controller: _clase));

  Future<void> _abrirEjercicios() => _abrirPantallaClase('Ejercicios', EjerciciosClaseView(controller: _clase));

  Future<void> _abrirMiAsistencia() => _abrirPantallaClase(
    'Mi Asistencia',
    MiHistorialTutoraView(historial: _miHistorial, sesionActualId: _clase.sesionId),
  );

  // La bandeja completa, la misma de la pantalla principal (US-37)
  Future<void> _abrirJustificativos(BandejaJustificativosController bandeja) async {
    await _abrirPantallaClase(
      'Justificativos',
      BandejaJustificativosView(controller: bandeja, onIngresar: _ingresarJustificativo),
    );
    if (mounted) setState(() {});
  }

  Future<void> _abrirEvidenciasPendientes() async {
    await _cargarEvidenciasPendientes();
    if (!mounted) return;
    await _abrirPantallaClase(
      'Evidencias pendientes (> 48 h)',
      EvidenciasPendientesView(pendientes: _evidenciasDelCurso, esDeOtroCurso: (e) => _deOtroCurso(e.instanciaId)),
    );
  }

  Future<void> _abrirExportar() async {
    final reportes = widget.reportes;
    final catalogo = widget.catalogo;
    final sedes = widget.sesion.sedes;
    if (reportes == null || catalogo == null || sedes.isEmpty) return;

    // Cada exportación corresponde a una sede; no se ofrecen sedes ajenas.
    final sede = sedes.length == 1
        ? sedes.single
        : await showDialog<SedeAsignada>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: const Text('Elige la sede'),
              children: [
                for (final s in sedes)
                  SimpleDialogOption(onPressed: () => Navigator.pop(ctx, s), child: Text(s.nombre)),
              ],
            ),
          );
    if (!mounted || sede == null) return;
    await _abrirPantallaClase(
      'Exportar reportes',
      DirectorioExportarView(
        repository: reportes,
        catalogo: catalogo,
        sedeFijaId: sede.id,
        permiteNomina: true,
      ),
    );
  }

  /// Entradas de Ajustes: las mismas acciones de las tarjetas y el Speed Dial
  List<SeccionAccesos> _construirAccesos() {
    final bandeja = _bandeja;
    final catalogo = widget.catalogo;
    final voluntariado = widget.voluntariado;
    final planificacion = widget.planificacion;
    final encuestas = widget.encuestas;
    final alertas = _alertasActivas.length;
    final pendientes = bandeja?.cantidad(EstadoJustificativo.pendiente) ?? 0;
    final registradas = _misClasesRegistradas;
    return [
      SeccionAccesos(
        'La clase de hoy',
        accesosClaseDeHoy(
          context,
          _clase,
          onElegirCurso: _elegirCurso,
          abrirAsistencia: _abrirAsistencia,
          abrirEjercicios: _abrirEjercicios,
          abrirFotos: _abrirFotos,
        ),
      ),
      SeccionAccesos('Gestión de la sede', [
        AccesoRol(
          icono: Icons.assignment_turned_in_rounded,
          titulo: 'Justificativos',
          subtitulo: pendientes == 1 ? '1 por aprobar · filtros por estado' : '$pendientes por aprobar · filtros por estado',
          abrir: bandeja == null ? null : () => _abrirJustificativos(bandeja),
        ),
        AccesoRol(
          icono: Icons.note_add_rounded,
          titulo: 'Ingresar justificativo',
          subtitulo: 'El aviso de la apoderada: queda aprobado',
          abrir: bandeja == null ? null : _ingresarJustificativo,
        ),
        AccesoRol(
          icono: Icons.notifications_active_rounded,
          titulo: 'Alertas de deserción',
          subtitulo: alertas == 1 ? '1 por contactar' : '$alertas por contactar',
          abrir: widget.alertas == null ? null : _abrirAlertas,
        ),
        AccesoRol(
          icono: Icons.verified_user_rounded,
          titulo: 'Consentimientos pendientes',
          subtitulo: _consentimientosDelCurso.isEmpty
              ? 'Autorizaciones de datos al día'
              : _consentimientosDelCurso.length == 1
              ? '1 alumna sin autorización tras 2 sesiones'
              : '${_consentimientosDelCurso.length} alumnas sin autorización tras 2 sesiones',
          abrir: widget.alertas == null ? null : _abrirConsentimientos,
        ),
        AccesoRol(
          icono: Icons.no_photography_rounded,
          titulo: 'Evidencias pendientes (> 48 h)',
          subtitulo: _evidenciasDelCurso.isEmpty
              ? 'Fotos al día'
              : '${_evidenciasDelCurso.length} clases sin foto',
          abrir: widget.evidencias == null ? null : _abrirEvidenciasPendientes,
        ),
        AccesoRol(
          icono: Icons.groups_rounded,
          titulo: 'Asistencia de tutoras',
          subtitulo: 'El pase de lista del equipo, con su historial',
          abrir: _abrirAsistenciaTutoras,
        ),
        AccesoRol(
          icono: Icons.assignment_ind_rounded,
          titulo: 'Roles de la clase',
          subtitulo: 'Asigna varios por tutora, también los tuyos, y marca su cumplimiento',
          abrir: widget.roles == null ? null : _abrirRolesSemanales,
        ),
        AccesoRol(
          icono: Icons.calendar_month_rounded,
          titulo: 'Calendario de clases',
          subtitulo: 'Suspende sesiones o agrega clases de recuperación',
          abrir: catalogo == null
              ? null
              : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CalendarioScreen(repository: catalogo))),
        ),
        AccesoRol(
          icono: Icons.rate_review_rounded,
          titulo: 'Encuestas mensuales',
          subtitulo: 'Participación, resultados y comentarios anónimos de cada curso',
          abrir: encuestas == null ? null : () => _abrirEncuestas(encuestas),
        ),
        AccesoRol(
          icono: Icons.file_download_rounded,
          titulo: 'Exportar reportes',
          subtitulo: 'Asistencia, nómina y participación de tu sede',
          abrir: widget.reportes == null || catalogo == null || widget.sesion.sedes.isEmpty ? null : _abrirExportar,
          sinConexion: 'Necesitas conexión y una sede asignada.',
        ),
        AccesoRol(
          icono: Icons.policy_rounded,
          titulo: 'Auditoría',
          subtitulo: 'Registro de acciones de tus sedes asignadas',
          abrir: widget.reportes == null || widget.sesion.sedes.isEmpty
              ? null
              : () => _abrirPantallaClase(
                  'Auditoría',
                  DirectorioAuditoriaView(repository: widget.reportes!, soloSedesAsignadas: true),
                ),
          sinConexion: 'Necesitas conexión y una sede asignada.',
        ),
        AccesoRol(
          icono: Icons.volunteer_activism_rounded,
          titulo: 'Voluntariado de la sede',
          subtitulo: 'Asigna o quita tutoras en los cursos de tu sede',
          abrir: voluntariado == null || catalogo == null
              ? null
              : () => _abrirPantallaClase(
                  'Voluntariado',
                  DirectorioVoluntariadoView(
                    repository: voluntariado,
                    catalogo: catalogo,
                    soloLectura: true,
                    puedeAsignarCursos: true,
                  ),
                ),
        ),
        AccesoRol(
          icono: Icons.vpn_key_rounded,
          titulo: 'Accesos de alumnas',
          subtitulo: 'Autoriza correos de alumnas de tu sede para crear su cuenta',
          abrir: widget.accesosRepository == null
              ? null
              : () => _abrirPantallaClase(
                  'Accesos de alumnas',
                  AccesosView(repository: widget.accesosRepository!, sesion: widget.sesion),
                ),
        ),
      ]),
      SeccionAccesos('Mi trabajo como tutora', [
        AccesoRol(
          icono: Icons.how_to_reg_rounded,
          titulo: 'Mi asistencia',
          subtitulo: '${registradas.where((c) => c.estado == EstadoAsistencia.presente).length} de '
              '${registradas.length} clases, con tus roles',
          abrir: _abrirMiAsistencia,
        ),
        AccesoRol(
          icono: Icons.edit_note_rounded,
          titulo: 'Planificación del curso',
          subtitulo: 'Tema, descripción y recursos de cada clase',
          abrir: planificacion == null ? null : () => _abrirPlanificacion(planificacion),
        ),
        ?accesoRecursosCurso(context, _clase.curso),
      ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      // Deslizar hacia abajo recarga; mientras tanto se muestra el esqueleto de la pantalla
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: _cargando || _recargando ? const NinasProSkeletonInicio() : _buildPantallaPrincipal(isDark),
      ),
      // Speed Dial: el primer elemento de la lista queda arriba y el último junto al rayito
      floatingActionButton: NinasProSpeedDial(
        acciones: [
          AccionRapida(
            icon: Icons.note_add_rounded,
            tooltip: 'Ingresar justificativo',
            backgroundColor: NinasProColors.neutral100,
            foregroundColor: NinasProColors.neutral900,
            onTap: _ingresarJustificativo,
          ),
          AccionRapida(
            icon: Icons.assignment_ind_rounded,
            tooltip: 'Asignar roles a tutoras',
            backgroundColor: NinasProColors.secondary100,
            foregroundColor: NinasProColors.secondary900,
            onTap: _abrirRolesSemanales,
          ),
          AccionRapida(
            icon: Icons.groups_rounded,
            tooltip: 'Asistencia de tutoras',
            backgroundColor: NinasProColors.info100,
            foregroundColor: NinasProColors.info900,
            onTap: _abrirAsistenciaTutoras,
          ),
          AccionRapida(
            icon: Icons.emoji_events_rounded,
            tooltip: 'Registrar Kahoot',
            backgroundColor: NinasProColors.warning100,
            foregroundColor: NinasProColors.warning900,
            onTap: () => mostrarModalRegistroKahoot(context, _clase),
          ),
          AccionRapida(
            icon: Icons.camera_alt_rounded,
            tooltip: 'Fotos',
            backgroundColor: NinasProColors.accent100,
            foregroundColor: NinasProColors.accent900,
            onTap: _abrirFotos,
          ),
          AccionRapida(
            icon: Icons.code_rounded,
            tooltip: 'Ejercicios',
            backgroundColor: NinasProColors.success100,
            foregroundColor: NinasProColors.success900,
            onTap: _abrirEjercicios,
          ),
          AccionRapida(
            icon: Icons.fact_check_rounded,
            tooltip: 'Asistencia',
            backgroundColor: NinasProColors.primary100,
            foregroundColor: NinasProColors.primary900,
            onTap: _abrirAsistencia,
          ),
        ],
      ),
    );
  }

  // Pantalla principal: resumen de la sede + justificativos + evidencias pendientes + alertas activas
  Widget _buildPantallaPrincipal(bool isDark) {
    final bandeja = _bandeja;
    final alertas = _alertasActivas;
    final curso = _clase.curso;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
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

        // Resumen rápido de la clase y la sede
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
              // Abre mi registro individual; la de todas las tutoras está en el Speed Dial
              child: TarjetaMiAsistencia(
                asistidas: _misClasesRegistradas.where((c) => c.estado == EstadoAsistencia.presente).length,
                registradas: _misClasesRegistradas.length,
                onTap: _abrirMiAsistencia,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TarjetaMisRoles(
          roles: _misRoles,
          numeroSesion: _claseRoles?.numeroSesion,
          mensajeSinRol: 'Asígnate uno o varios roles en Roles de Tutoras.',
          onMarcar: widget.roles == null ? null : _marcarMiRol,
          onVerEquipo: _abrirRolesSemanales,
          etiquetaVerEquipo: 'Asignar roles del equipo',
        ),

        const SizedBox(height: 10),
        // Recursos del curso de la sede (Classroom y Juez Virtual, US-26)
        if (curso != null && (curso.classroomUrl != null || curso.juezVirtualUrl != null)) ...[
          NinasProRecursosCursoCard(curso: curso),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 20),

        // Bandeja de justificativos con filtros por estado (US-37)
        if (bandeja == null)
          _buildEstadoVacio(
            isDark,
            icon: Icons.cloud_off_rounded,
            titulo: 'Justificativos sin conexión',
            mensaje: 'La bandeja de justificativos necesita la conexión con la base de datos.',
          )
        else ...[
          ListenableBuilder(
            listenable: bandeja,
            builder: (context, _) => _buildEncabezadoSeccion(
              isDark,
              icon: Icons.assignment_turned_in_outlined,
              titulo: 'Justificativos',
              cantidad: bandeja.cantidad(EstadoJustificativo.pendiente),
              color: NinasProColors.warning700,
            ),
          ),
          const SizedBox(height: 10),
          SeccionJustificativos(controller: bandeja),
        ],
        const SizedBox(height: 20),

        // Clases realizadas hace más de 48 horas sin foto (US-20)
        _buildEncabezadoSeccion(
          isDark,
          icon: Icons.no_photography_outlined,
          titulo: 'Evidencias pendientes (> 48 h)',
          cantidad: _evidenciasDelCurso.length,
          color: NinasProColors.accent700,
        ),
        const SizedBox(height: 10),
        if (_evidenciasDelCurso.isEmpty)
          _buildEstadoVacio(
            isDark,
            icon: Icons.photo_library_rounded,
            titulo: 'Fotos al día',
            mensaje: 'Todas las clases realizadas tienen su foto de evidencia.',
          )
        else
          ..._evidenciasDelCurso.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TarjetaEvidenciaPendiente(evidencia: e, conCurso: _deOtroCurso(e.instanciaId)),
              )),
        const SizedBox(height: 20),

        // Preinscritas sin autorización de datos tras 2 sesiones (RF-4 E1): solo si hay
        if (_consentimientosDelCurso.isNotEmpty) ...[
          _buildEncabezadoSeccion(
            isDark,
            icon: Icons.verified_user_outlined,
            titulo: 'Consentimientos pendientes',
            cantidad: _consentimientosDelCurso.length,
            color: NinasProColors.warning700,
          ),
          const SizedBox(height: 10),
          const NotaConsentimientosPendientes(),
          const SizedBox(height: 10),
          ..._consentimientosDelCurso.take(3).map((p) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TarjetaConsentimientoPendiente(pendiente: p),
              )),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _abrirConsentimientos,
              icon: const Icon(Icons.list_alt_rounded, size: 18),
              label: Text(
                _consentimientosDelCurso.length > 3 ? 'Ver las ${_consentimientosDelCurso.length} pendientes' : 'Ver los pendientes',
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],

        // Alertas de deserción: 3 inasistencias seguidas sin justificar (US-39, US-40)
        if (widget.alertas != null) ...[
          _buildEncabezadoSeccion(
            isDark,
            icon: Icons.notifications_active_outlined,
            titulo: 'Alertas de deserción',
            cantidad: alertas.length,
            color: NinasProColors.warning700,
            // La nota metodológica, a pantalla completa al tocar la (i) (US-40 E3)
            info: const BotonNotaAlertas(),
          ),
          const SizedBox(height: 10),
          if (alertas.isEmpty)
            _buildEstadoVacio(
              isDark,
              icon: Icons.favorite_rounded,
              titulo: 'Sin alertas por atender',
              mensaje: 'Ninguna alumna acumula inasistencias seguidas. ¡Sigan así!',
            )
          else ...[
            ...alertas.take(3).map((a) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TarjetaAlertaDesercion(
                    alerta: a,
                    onRegistrarContacto: () => _registrarContacto(a),
                    conCurso: _deOtroCurso(a.instanciaId),
                  ),
                )),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _abrirAlertas,
              icon: const Icon(Icons.list_alt_rounded, size: 18),
              label: Text(alertas.length > 3 ? 'Ver las ${alertas.length} alertas' : 'Ver todas las alertas'),
            ),
          ),
          const SizedBox(height: 20),
        ],

        const TarjetaConsejo(
          texto: 'Tip: toca ⚡ para pasar lista, registrar ejercicios, subir la foto de la clase '
              'o guardar el podio Kahoot, igual que una tutora en el aula.',
        ),
      ],
    );
  }

  Widget _buildEncabezadoSeccion(
    bool isDark, {
    required IconData icon,
    required String titulo,
    required int cantidad,
    required Color color,
    Widget? info,
  }) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  titulo,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              ?info,
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: cantidad > 0
                ? color.withValues(alpha: 0.15)
                : (isDark ? NinasProColors.dark700 : NinasProColors.neutral100),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '$cantidad',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: cantidad > 0 ? color : NinasProColors.neutral500,
            ),
          ),
        ),
      ],
    );
  }

  // Relleno amigable cuando una sección no tiene elementos
  Widget _buildEstadoVacio(
    bool isDark, {
    required IconData icon,
    required String titulo,
    required String mensaje,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: isDark ? NinasProColors.dark800 : NinasProColors.neutral50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? NinasProColors.dark700 : NinasProColors.neutral100,
        ),
      ),
      child: Column(
        children: [
          Icon(icon, size: 36, color: NinasProColors.success700),
          const SizedBox(height: 8),
          Text(titulo, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            mensaje,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? NinasProColors.neutral300 : NinasProColors.neutral500,
            ),
          ),
        ],
      ),
    );
  }
}
