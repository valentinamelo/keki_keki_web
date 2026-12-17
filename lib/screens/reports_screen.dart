// Reportes: qué se vendió en el mes o en el año, cuánto dejó cada producto
// (con el costo real: ingredientes, indirectos, empaque y mano de obra), por
// qué canal llegan los pedidos y qué días se entrega más.

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../logic/reports.dart';
import '../models/models.dart';
import '../web/browser.dart';
import '../widgets/common.dart';

const _weekdays = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  /// `true`: todo el año de [_month]; `false`: solo ese mes.
  bool _wholeYear = false;

  DateTime get _from => _wholeYear ? DateTime(_month.year) : _month;
  DateTime get _to =>
      _wholeYear ? DateTime(_month.year + 1) : DateTime(_month.year, _month.month + 1);
  String get _periodName => _wholeYear ? 'el año ${_month.year}' : monthName(_month);

  void _move(int step) => setState(() => _month = _wholeYear
      ? DateTime(_month.year + step, _month.month)
      : DateTime(_month.year, _month.month + step));

  /// Descarga el reporte por producto en CSV (se abre con Excel).
  void _exportCsv(SalesReport r) {
    String cell(String s) => '"${s.replaceAll('"', '""')}"';
    String num0(double? v) => v == null ? '' : v.round().toString();
    final b = StringBuffer('Producto;Unidades;Ventas;Costo;Ganancia;Margen %\n');
    for (final p in r.products) {
      b.writeln([
        cell(p.name),
        p.units,
        p.revenue,
        num0(p.cost),
        num0(p.profit),
        p.margin == null ? '' : (p.margin! * 100).round(),
      ].join(';'));
    }
    final stamp = _wholeYear
        ? '${_month.year}'
        : '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
    // El BOM hace que Excel lea bien las tildes.
    downloadText('ventas-por-producto-$stamp.csv', '﻿$b', mime: 'text/csv');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final r = salesReport(store.orders.values, _from, _to, store.costOfLine);

    return PageBody(
      title: 'Reportes',
      subtitle: 'Qué se vendió en $_periodName y cuánto dejó cada producto',
      actions: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Mes')),
            ButtonSegment(value: true, label: Text('Año')),
          ],
          selected: {_wholeYear},
          onSelectionChanged: (s) => setState(() => _wholeYear = s.first),
        ),
        IconButton(
          tooltip: 'Anterior',
          onPressed: () => _move(-1),
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          tooltip: 'Siguiente',
          onPressed: () => _move(1),
          icon: const Icon(Icons.chevron_right),
        ),
        OutlinedButton.icon(
          onPressed: r.products.isEmpty ? null : () => _exportCsv(r),
          icon: const Icon(Icons.download, size: 18),
          label: const Text('Excel (CSV)'),
        ),
      ],
      children: [
        if (r.orders == 0)
          Card(
            child: EmptyState(
              icon: Icons.bar_chart,
              title: 'No hay pedidos entregados en $_periodName',
              message: 'Los reportes cuentan los pedidos marcados como «Entregado» '
                  'con fecha de entrega en el periodo.',
            ),
          )
        else ...[
          ResponsiveGrid(
            children: [
              StatCard(
                label: 'Ventas',
                value: cop(r.revenue),
                hint: r.deliveryFees > 0
                    ? '${r.orders} pedidos · ${cop(r.deliveryFees)} en domicilios'
                    : '${r.orders} pedidos',
                icon: Icons.trending_up,
                color: KekiColors.green,
              ),
              StatCard(
                label: 'Costo de lo vendido',
                value: cop(r.cost),
                hint: 'Ingredientes, indirectos, empaque y mano de obra',
                icon: Icons.receipt_long_outlined,
                color: KekiColors.pinkDeep,
              ),
              StatCard(
                label: 'Ganancia de los productos',
                value: cop(r.profit),
                hint: r.margin == null ? 'Sin costos' : 'Margen ${(r.margin! * 100).round()} %',
                icon: Icons.savings_outlined,
                color: r.profit >= 0 ? KekiColors.blueDeep : KekiColors.red,
              ),
              StatCard(
                label: 'Pedido promedio',
                value: cop(r.averageTicket),
                hint: 'Valor de un pedido, con domicilio',
                icon: Icons.shopping_basket_outlined,
                color: KekiColors.amber,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _ProductsCard(report: r),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            final channels = _GroupCard(
              title: 'Por canal',
              total: r.revenue,
              rows: [
                for (final ch in OrderChannel.values)
                  if (r.byChannel[ch] case final g?) (ch.label, g),
              ]..sort((a, b) => b.$2.revenue.compareTo(a.$2.revenue)),
            );
            final days = _GroupCard(
              title: 'Por día de entrega',
              total: r.revenue,
              rows: [
                for (var d = 1; d <= 7; d++)
                  if (r.byWeekday[d] case final g?) (_weekdays[d - 1], g),
              ],
            );
            return c.maxWidth > 900
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: channels),
                      const SizedBox(width: 16),
                      Expanded(child: days),
                    ],
                  )
                : Column(children: [channels, const SizedBox(height: 16), days]);
          }),
          const SizedBox(height: 10),
          Text(
            'Cuenta los pedidos entregados con entrega en $_periodName. El costo se '
            'calcula con los precios de hoy de los ingredientes y con los costos de '
            'Ajustes (mano de obra e indirectos), no con los del día de la venta.'
            '${r.revenueWithoutCost > 0 ? ' Hay ${cop(r.revenueWithoutCost)} en ventas de productos sin receta: no entran en el margen.' : ''}',
            style: const TextStyle(fontSize: 12, color: KekiColors.text2),
          ),
        ],
      ],
    );
  }
}

Color _marginColor(double? m) => m == null
    ? KekiColors.text2
    : m >= 0.5
        ? KekiColors.green
        : m >= 0.3
            ? KekiColors.amber
            : KekiColors.red;

/// Tabla por producto con una barra de la ganancia.
class _ProductsCard extends StatelessWidget {
  const _ProductsCard({required this.report});

  final SalesReport report;

  @override
  Widget build(BuildContext context) {
    final maxProfit = report.products
        .map((p) => p.profit ?? 0)
        .fold(0.0, (m, v) => v > m ? v : m);
    return SectionCard(
      title: 'Por producto (de más a menos ganancia)',
      child: Column(
        children: [
          const TableHeader(
            ['Producto', 'Unid.', 'Ventas', 'Costo', 'Ganancia', 'Margen'],
            flex: [5, 1, 2, 2, 3, 1],
          ),
          for (final p in report.products)
            if (isCompact(context))
              MobileRow(
                title: Text(p.name),
                lines: [
                  Text('${p.units} unid. · ventas ${cop(p.revenue)} · costo '
                      '${p.cost == null ? '—' : cop(p.cost!)}'),
                  Text.rich(TextSpan(children: [
                    const TextSpan(text: 'Ganancia '),
                    TextSpan(
                      text: p.profit == null ? '—' : cop(p.profit!),
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: (p.profit ?? 0) < 0 ? KekiColors.red : KekiColors.text),
                    ),
                  ])),
                ],
                trailing: Text(
                  p.margin == null ? '—' : '${(p.margin! * 100).round()} %',
                  style: TextStyle(fontWeight: FontWeight.w700, color: _marginColor(p.margin)),
                ),
                bottom: _Bar(
                  fraction: maxProfit <= 0 || p.profit == null
                      ? 0
                      : (p.profit! / maxProfit).clamp(0, 1).toDouble(),
                  color: KekiColors.blue,
                ),
              )
            else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: KekiColors.border))),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Expanded(flex: 1, child: Text('${p.units}')),
                  Expanded(flex: 2, child: Text(cop(p.revenue))),
                  Expanded(
                    flex: 2,
                    child: p.cost == null
                        ? const Tooltip(
                            message: 'Producto sin receta: no se sabe su costo',
                            child: Text('—'),
                          )
                        : Text(cop(p.cost!)),
                  ),
                  Expanded(
                    flex: 3,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 80,
                          child: Text(p.profit == null ? '—' : cop(p.profit!),
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: (p.profit ?? 0) < 0 ? KekiColors.red : KekiColors.text)),
                        ),
                        Expanded(
                          child: _Bar(
                            fraction: maxProfit <= 0 || p.profit == null
                                ? 0
                                : (p.profit! / maxProfit).clamp(0, 1).toDouble(),
                            color: KekiColors.blue,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 1,
                    child: Text(
                      p.margin == null ? '—' : '${(p.margin! * 100).round()} %',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: _marginColor(p.margin)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Lista de grupos (canal, día) con pedidos, ventas y una barra del
/// porcentaje de las ventas.
class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.title, required this.total, required this.rows});

  final String title;
  final int total;
  final List<(String, GroupSales)> rows;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: title,
      child: Column(
        children: [
          for (final (name, g) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                          child: Text(name, style: const TextStyle(fontWeight: FontWeight.w600))),
                      Text('${g.orders} pedido${g.orders == 1 ? '' : 's'} · ${cop(g.revenue)}'
                          '${total > 0 ? ' · ${(g.revenue / total * 100).round()} %' : ''}',
                          style: const TextStyle(fontSize: 12.5, color: KekiColors.text2)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _Bar(
                    fraction: total <= 0 ? 0 : g.revenue / total,
                    color: KekiColors.pinkDeep,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Barra horizontal simple: [fraction] entre 0 y 1.
class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: Stack(
          children: [
            Container(color: KekiColors.border),
            FractionallySizedBox(
              widthFactor: fraction.clamp(0, 1).toDouble(),
              child: Container(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
