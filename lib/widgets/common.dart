// Componentes compartidos por las pantallas del panel.

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/store.dart';
import '../models/models.dart';

/// Hasta este ancho es «modo celular»: menú abajo, listas en tarjetas en vez
/// de tablas y formularios casi a pantalla completa.
const double kCompactWidth = 700;

/// `true` si la pantalla es angosta (celular).
bool isCompact(BuildContext context) => MediaQuery.sizeOf(context).width < kCompactWidth;

/// Comparte el [AppStore] con todas las pantallas y las redibuja cuando
/// cambia.
class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child})
      : super(notifier: store);

  static AppStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// Lee el store sin redibujar al cambiar (para acciones).
  static AppStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

/// Encabezado y contenido con scroll de cada sección.
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.children,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    return ListView(
      padding: compact
          ? const EdgeInsets.fromLTRB(14, 16, 14, 32)
          : const EdgeInsets.fromLTRB(28, 24, 28, 40),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 12,
          spacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: compact ? 21 : 24, fontWeight: FontWeight.w700)),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle!,
                        style: const TextStyle(
                            fontSize: 13, color: KekiColors.text2)),
                  ),
              ],
            ),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ),
        SizedBox(height: compact ? 14 : 20),
        ...children,
      ],
    );
  }
}

/// Tarjeta con título opcional.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: isCompact(context) && padding == const EdgeInsets.all(18)
            ? const EdgeInsets.all(14)
            : padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null && trailing != null && isCompact(context)) ...[
              Text(title!, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: trailing),
              const SizedBox(height: 12),
            ] else if (title != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(title!,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 12),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

/// Cifra grande del tablero.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.hint,
    required this.icon,
    this.color = KekiColors.blueDeep,
    this.onTap,
  });

  final String label;
  final String value;
  final String? hint;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(isCompact(context) ? 12 : 16),
          child: Row(
            crossAxisAlignment: isCompact(context)
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (!isCompact(context)) Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              if (!isCompact(context)) const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isCompact(context)) ...[
                      Icon(icon, color: color, size: 20),
                      const SizedBox(height: 6),
                    ],
                    Text(label,
                        style: const TextStyle(
                            fontSize: 12, color: KekiColors.text2)),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(value,
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w700)),
                    ),
                    if (hint != null)
                      Text(hint!,
                          style: const TextStyle(
                              fontSize: 11.5, color: KekiColors.text2)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cuadrícula que reparte [children] en columnas según el ancho.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.minWidth = 220,
    this.spacing = 14,
  });

  final List<Widget> children;
  final double minWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // En el celular las tarjetas pequeñas van de a dos.
      final min = isCompact(context) && minWidth <= 240 ? 150.0 : minWidth;
      final cols = (c.maxWidth / min).floor().clamp(1, children.length.clamp(1, 6));
      final w = (c.maxWidth - spacing * (cols - 1)) / cols;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
      );
    });
  }
}

/// Mensaje cuando una lista está vacía.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Icon(icon, size: 44, color: KekiColors.blue),
          const SizedBox(height: 10),
          Text(title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(message!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: KekiColors.text2, fontSize: 13)),
            ),
          if (action != null)
            Padding(padding: const EdgeInsets.only(top: 14), child: action),
        ],
      ),
    );
  }
}

/// Colores de cada estado del pedido.
Color statusColor(OrderStatus s) => switch (s) {
      OrderStatus.pendiente => KekiColors.amber,
      OrderStatus.enPreparacion => KekiColors.blueDeep,
      OrderStatus.listo => const Color(0xFF8E6CC9),
      OrderStatus.entregado => KekiColors.green,
      OrderStatus.cancelado => KekiColors.red,
    };

/// Etiqueta de color con el estado del pedido.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(status.label,
          style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// Etiqueta pequeña de color.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color = KekiColors.text2});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
      );
}

/// Aviso breve abajo de la pantalla.
void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Pregunta de confirmación; devuelve `true` si se acepta.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Borrar',
  bool danger = true,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar')),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(backgroundColor: KekiColors.red)
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Diálogo de formulario con ancho fijo, título y botones Guardar/Cancelar.
/// [onSave] devuelve `true` si se pudo guardar (entonces se cierra).
class FormDialog extends StatelessWidget {
  const FormDialog({
    super.key,
    required this.title,
    required this.child,
    required this.onSave,
    this.width = 520,
    this.saveLabel = 'Guardar',
    this.extraActions = const [],
  });

  final String title;
  final Widget child;
  final Future<bool> Function() onSave;
  final double width;
  final String saveLabel;
  final List<Widget> extraActions;

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    return AlertDialog(
      title: Text(title),
      titlePadding: compact ? const EdgeInsets.fromLTRB(18, 18, 18, 0) : null,
      contentPadding: compact ? const EdgeInsets.fromLTRB(18, 14, 18, 0) : null,
      actionsPadding: compact ? const EdgeInsets.fromLTRB(18, 12, 18, 16) : null,
      content: SizedBox(
        width: width,
        child: SingleChildScrollView(child: child),
      ),
      actions: [
        ...extraActions,
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        FilledButton(
          onPressed: () async {
            if (await onSave() && context.mounted) Navigator.pop(context);
          },
          child: Text(saveLabel),
        ),
      ],
    );
  }
}

/// Encabezados de una tabla simple.
class TableHeader extends StatelessWidget {
  const TableHeader(this.cells, {super.key, this.flex});

  final List<String> cells;
  final List<int>? flex;

  @override
  Widget build(BuildContext context) {
    // En el celular cada fila es una tarjeta ([MobileRow]): sin encabezados.
    if (isCompact(context)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(
              flex: flex?[i] ?? 1,
              child: Text(cells[i].toUpperCase(),
                  style: const TextStyle(
                      fontSize: 11,
                      letterSpacing: .4,
                      fontWeight: FontWeight.w600,
                      color: KekiColors.text2)),
            ),
        ],
      ),
    );
  }
}

/// Ícono y texto para botones; el texto se corta con «…» si no cabe.
class IconLabel extends StatelessWidget {
  const IconLabel(this.icon, this.text, {super.key});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      );
}

/// Una acción de una fila (editar, borrar…).
class RowAction {
  const RowAction(this.label, this.icon, this.onPressed, {this.color});

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final Color? color;
}

/// Fila de una lista en el celular, en vez de una fila de tabla: título,
/// líneas de detalle, un valor o estado a la derecha y las acciones en el
/// menú «⋮».
class MobileRow extends StatelessWidget {
  const MobileRow({
    super.key,
    required this.title,
    this.lines = const [],
    this.trailing,
    this.bottom,
    this.actions = const [],
    this.onTap,
  });

  final Widget title;

  /// Líneas debajo del título (texto pequeño y gris si no traen estilo).
  final List<Widget> lines;

  /// A la derecha del título: un valor, un estado…
  final Widget? trailing;

  /// Debajo de todo, a lo ancho: por ejemplo, el botón del siguiente paso.
  final Widget? bottom;

  final List<RowAction> actions;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.fromLTRB(14, 10, actions.isEmpty ? 14 : 0, 10),
        decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: KekiColors.border))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DefaultTextStyle.merge(
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                    child: title,
                  ),
                  for (final l in lines)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: DefaultTextStyle.merge(
                        style: const TextStyle(fontSize: 12.5, color: KekiColors.text2),
                        child: l,
                      ),
                    ),
                  if (bottom != null)
                    Padding(padding: const EdgeInsets.only(top: 8), child: bottom),
                ],
              ),
            ),
            if (trailing != null)
              Padding(padding: const EdgeInsets.only(left: 10), child: trailing),
            if (actions.isNotEmpty)
              PopupMenuButton<int>(
                tooltip: 'Más acciones',
                icon: const Icon(Icons.more_vert, color: KekiColors.text2),
                onSelected: (i) => actions[i].onPressed(),
                itemBuilder: (_) => [
                  for (var i = 0; i < actions.length; i++)
                    PopupMenuItem(
                      value: i,
                      child: Row(
                        children: [
                          Icon(actions[i].icon, size: 20, color: actions[i].color),
                          const SizedBox(width: 12),
                          Text(actions[i].label,
                              style: TextStyle(color: actions[i].color)),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Un campo de [FieldRow].
class FieldCell {
  const FieldCell(this.child, {this.flex = 1, this.width, this.half = false, this.fit = false});

  final Widget child;

  /// Parte del ancho en el computador (como [Expanded]).
  final int flex;

  /// Ancho fijo (en el computador y en el celular).
  final double? width;

  /// En el celular ocupa media línea (para campos cortos: cantidad, unidad).
  final bool half;

  /// Toma solo lo que necesita (un botón, un ícono).
  final bool fit;
}

/// Campos de un formulario en una fila en el computador. En el celular se
/// acomodan en varias líneas: cada campo a lo ancho, salvo los de ancho fijo,
/// los de media línea y los botones, que se juntan si caben.
class FieldRow extends StatelessWidget {
  const FieldRow(this.cells,
      {super.key, this.spacing = 10, this.crossAxisAlignment = CrossAxisAlignment.start});

  final List<FieldCell> cells;
  final double spacing;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    if (!isCompact(context)) {
      return Row(
        crossAxisAlignment: crossAxisAlignment,
        children: [
          for (var i = 0; i < cells.length; i++) ...[
            if (i > 0) SizedBox(width: spacing),
            if (cells[i].width != null)
              SizedBox(width: cells[i].width, child: cells[i].child)
            else if (cells[i].fit)
              cells[i].child
            else
              Expanded(flex: cells[i].flex, child: cells[i].child),
          ],
        ],
      );
    }
    return LayoutBuilder(builder: (context, c) {
      final full = c.maxWidth;
      return Wrap(
        spacing: spacing,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final cell in cells)
            if (cell.fit)
              cell.child
            else
              SizedBox(
                width: cell.half
                    ? (full - spacing) / 2
                    : (cell.width != null && cell.width! < full ? cell.width : full),
                child: cell.child,
              ),
        ],
      );
    });
  }
}
