import 'package:flutter/material.dart';

import '../../config/ninaspro_colors.dart';
import 'accesos_rol.dart';

/// Menú ☰ de acciones de Gestión y Tutora.
///
/// Reemplaza al Speed Dial (⚡) según el feedback de las usuarias (T01–T03):
/// cada acción tiene su nombre, se agrupa por familia (la clase de hoy,
/// alumnas, equipo…) y lo pendiente se ve con un número. Las familias se
/// despliegan al tocarlas y todo el menú se desplaza junto. Dibuja las mismas
/// [SeccionAccesos] que la pantalla principal registra en [RegistroAccesos]
/// (las mismas de Ajustes), así que no repite pantallas.

/// Normaliza para buscar sin importar mayúsculas ni tildes
String _normalizar(String texto) {
  const tildes = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n'};
  final minusculas = texto.toLowerCase();
  final buffer = StringBuffer();
  for (final letra in minusculas.split('')) {
    buffer.write(tildes[letra] ?? letra);
  }
  return buffer.toString();
}

/// El ☰ de la barra superior, con el total de pendientes del rol
class BotonMenuAcciones extends StatelessWidget {
  final RegistroAccesos registro;

  const BotonMenuAcciones({super.key, required this.registro});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: registro,
      builder: (context, _) {
        final pendientes = registro.pendientes;
        return IconButton(
          tooltip: 'Menú de acciones',
          onPressed: () => Scaffold.of(context).openDrawer(),
          icon: Badge(
            isLabelVisible: pendientes > 0,
            backgroundColor: NinasProColors.error700,
            textColor: NinasProColors.white,
            label: Text(pendientes > 99 ? '99+' : '$pendientes'),
            child: const Icon(Icons.menu_rounded),
          ),
        );
      },
    );
  }
}

/// El menú lateral con las familias de acciones y un buscador
class MenuAcciones extends StatefulWidget {
  final RegistroAccesos registro;

  const MenuAcciones({super.key, required this.registro});

  @override
  State<MenuAcciones> createState() => _MenuAccionesState();
}

class _MenuAccionesState extends State<MenuAcciones> {
  final _buscador = TextEditingController();
  String _busqueda = '';

  /// Familias abiertas por título; la primera (la clase de hoy) parte abierta
  Set<String>? _abiertas;

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  // Cierra el menú y abre la vista con el contexto de la pantalla del rol
  void _abrir(AccesoRol acceso) {
    final abrir = acceso.abrir;
    if (abrir == null) return;
    Navigator.of(context).pop();
    abrir();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ancho = MediaQuery.sizeOf(context).width;

    return Drawer(
      width: ancho * 0.86 < 340 ? ancho * 0.86 : 340.0,
      shape: const RoundedRectangleBorder(),
      backgroundColor: isDark ? NinasProColors.dark900 : NinasProColors.neutral50,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: widget.registro,
          builder: (context, _) {
            final secciones = widget.registro.secciones.where((s) => s.accesos.isNotEmpty).toList();
            final abiertas = _abiertas ??= {if (secciones.isNotEmpty) secciones.first.titulo};
            final busqueda = _normalizar(_busqueda.trim());

            return ListView(
              key: const ValueKey('menu-acciones'),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('Acciones', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ),
                    IconButton(
                      tooltip: 'Cerrar menú',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _buscador,
                  onChanged: (texto) => setState(() => _busqueda = texto),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Buscar una acción…',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _busqueda.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Borrar búsqueda',
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () => setState(() {
                              _buscador.clear();
                              _busqueda = '';
                            }),
                          ),
                    filled: true,
                    fillColor: isDark ? NinasProColors.dark800 : NinasProColors.white,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide(color: isDark ? NinasProColors.dark700 : NinasProColors.neutral100),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide(color: isDark ? NinasProColors.dark700 : NinasProColors.neutral100),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (busqueda.isEmpty)
                  for (final seccion in secciones) ...[
                    _TarjetaFamilia(
                      seccion: seccion,
                      abierta: abiertas.contains(seccion.titulo),
                      onAlternar: () => setState(() {
                        if (!abiertas.remove(seccion.titulo)) abiertas.add(seccion.titulo);
                      }),
                      onAbrir: _abrir,
                    ),
                    const SizedBox(height: 12),
                  ]
                else
                  _Resultados(secciones: secciones, busqueda: busqueda, onAbrir: _abrir),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// El número ámbar de lo pendiente, igual al de los encabezados del inicio
class _Contador extends StatelessWidget {
  final int cantidad;

  const _Contador(this.cantidad);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: NinasProColors.warning700.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$cantidad',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: NinasProColors.warning700),
      ),
    );
  }
}

/// Una familia: su encabezado (se toca para desplegar) y sus acciones
class _TarjetaFamilia extends StatelessWidget {
  final SeccionAccesos seccion;
  final bool abierta;
  final VoidCallback onAlternar;
  final void Function(AccesoRol) onAbrir;

  const _TarjetaFamilia({
    required this.seccion,
    required this.abierta,
    required this.onAlternar,
    required this.onAbrir,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pendientes = seccion.pendientes;
    final secundario = isDark ? NinasProColors.neutral300 : NinasProColors.neutral500;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: isDark ? NinasProColors.dark800 : NinasProColors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: isDark ? NinasProColors.dark700 : NinasProColors.neutral100),
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: abierta,
              child: InkWell(
                onTap: onAlternar,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isDark ? NinasProColors.primary700 : NinasProColors.primary100,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            seccion.icono ?? Icons.folder_rounded,
                            size: 20,
                            color: isDark ? NinasProColors.primary100 : NinasProColors.primary700,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(seccion.titulo, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                              if (seccion.resumen != null) ...[
                                const SizedBox(height: 2),
                                Text(seccion.resumen!, style: TextStyle(fontSize: 12, color: secundario)),
                              ],
                            ],
                          ),
                        ),
                        if (pendientes > 0) ...[const SizedBox(width: 8), _Contador(pendientes)],
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: abierta ? 0.25 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(Icons.chevron_right_rounded, color: secundario),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (abierta)
              for (final acceso in seccion.accesos) ...[
                const SizedBox(height: 4),
                _FilaAccion(acceso: acceso, onAbrir: onAbrir),
              ],
          ],
        ),
      ),
    );
  }
}

/// Una acción: ícono, nombre, para qué sirve y, si hay, cuánto espera
class _FilaAccion extends StatelessWidget {
  final AccesoRol acceso;
  final void Function(AccesoRol) onAbrir;

  /// En los resultados de la búsqueda se nombra la familia
  final String? familia;

  const _FilaAccion({required this.acceso, required this.onAbrir, this.familia});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secundario = isDark ? NinasProColors.neutral300 : NinasProColors.neutral500;
    final disponible = acceso.abrir != null;
    final detalle = disponible ? (familia ?? acceso.subtitulo) : acceso.sinConexion;

    return Material(
      color: isDark ? NinasProColors.dark700 : NinasProColors.neutral50,
      child: InkWell(
        onTap: disponible ? () => onAbrir(acceso) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(acceso.icono, size: 20, color: disponible ? NinasProColors.primary700 : secundario),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        acceso.titulo,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: disponible ? null : secundario,
                        ),
                      ),
                      if (detalle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          detalle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: secundario),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!disponible)
                  Icon(Icons.cloud_off_rounded, size: 18, color: secundario)
                else if (acceso.pendientes > 0) ...[
                  const SizedBox(width: 8),
                  _Contador(acceso.pendientes),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Las acciones cuyo nombre o descripción coincide con la búsqueda
class _Resultados extends StatelessWidget {
  final List<SeccionAccesos> secciones;
  final String busqueda;
  final void Function(AccesoRol) onAbrir;

  const _Resultados({required this.secciones, required this.busqueda, required this.onAbrir});

  @override
  Widget build(BuildContext context) {
    final encontradas = [
      for (final s in secciones)
        for (final a in s.accesos)
          if (_normalizar('${a.titulo} ${a.subtitulo ?? ''}').contains(busqueda)) (s.titulo, a),
    ];
    if (encontradas.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'No hay acciones con ese nombre.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).brightness == Brightness.dark ? NinasProColors.neutral300 : NinasProColors.neutral500),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (familia, acceso) in encontradas) ...[
          _FilaAccion(acceso: acceso, onAbrir: onAbrir, familia: familia),
          const SizedBox(height: 4),
        ],
      ],
    );
  }
}
