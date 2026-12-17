// Inicio: resumen del mes (ventas, gastos, utilidad), lo que falta por
// cobrar, próximos pedidos e ingredientes por comprar.

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'order_form.dart';
import 'settings_screen.dart';
import 'shopping_screen.dart';
import 'shell.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  bool _inMonth(DateTime d) => d.year == _month.year && d.month == _month.month;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final now = DateTime.now();

    // Ventas: pedidos entregados cuya entrega fue en el mes.
    final delivered = store.orders.values
        .where((o) => o.status == OrderStatus.entregado && _inMonth(o.dueAt));
    final sales = delivered.fold(0, (s, o) => s + o.total);
    final monthExpenses = store.expenses.values.where((e) => _inMonth(e.date));
    final spent = monthExpenses.fold(0, (s, e) => s + e.amount);
    final profit = sales - spent;
    final receivable = store.orders.values
        .where((o) => o.status != OrderStatus.cancelado)
        .fold(0, (s, o) => s + o.balance);

    final open = store.orderList.where((o) => o.status.isOpen).toList();
    final overdue = open.where((o) => dayOf(o.dueAt).isBefore(dayOf(now))).toList();
    final today = open.where((o) => sameDay(o.dueAt, now)).length;
    final upcoming = open
        .where((o) => !dayOf(o.dueAt).isAfter(dayOf(now).add(const Duration(days: 7))))
        .toList();

    final byCategory = <String, int>{};
    for (final e in monthExpenses) {
      byCategory[e.category] = (byCategory[e.category] ?? 0) + e.amount;
    }
    final categories = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return PageBody(
      title: 'Hola 👋',
      subtitle: 'Así va ${store.businessName} en ${monthName(_month)}',
      actions: [
        IconButton(
          tooltip: 'Mes anterior',
          onPressed: () => setState(
              () => _month = DateTime(_month.year, _month.month - 1)),
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          tooltip: 'Mes siguiente',
          onPressed: () => setState(
              () => _month = DateTime(_month.year, _month.month + 1)),
          icon: const Icon(Icons.chevron_right),
        ),
        FilledButton.icon(
          onPressed: () => showOrderForm(context),
          icon: const Icon(Icons.add),
          label: const Text('Nuevo pedido'),
        ),
      ],
      children: [
        if (store.orders.isEmpty && store.ingredients.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _Notice(
              icon: const Icon(Icons.lightbulb_outline, color: KekiColors.amber),
              text: const Text(
                  'Todavía no hay datos. Puedes empezar a registrar tus '
                  'ingredientes y recetas, o cargar datos de ejemplo para '
                  'ver cómo funciona.'),
              action: TextButton(
                onPressed: () => ShellNav.goTo(context, Section.ajustes),
                child: const Text('Ir a Ajustes'),
              ),
            ),
          ),
        if (store.backupDue())
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _Notice(
              icon: const Icon(Icons.cloud_download_outlined, color: KekiColors.red),
              text: Text(
                  '${backupStatus(store.lastBackup)} Lo que se borra por error '
                  'se borra en todos tus dispositivos: descarga una copia y '
                  'guárdala en Drive o en una memoria.'),
              action: FilledButton.icon(
                onPressed: () => downloadBackup(context),
                icon: const Icon(Icons.download),
                label: const Text('Descargar respaldo'),
              ),
            ),
          ),
        ResponsiveGrid(
          children: [
            StatCard(
              label: 'Ventas del mes',
              value: cop(sales),
              hint: '${delivered.length} pedidos entregados',
              icon: Icons.trending_up,
              color: KekiColors.green,
            ),
            StatCard(
              label: 'Gastos del mes',
              value: cop(spent),
              hint: '${monthExpenses.length} registros',
              icon: Icons.payments_outlined,
              color: KekiColors.pinkDeep,
              onTap: () => ShellNav.goTo(context, Section.gastos),
            ),
            StatCard(
              label: 'Utilidad (ventas − gastos)',
              value: cop(profit),
              hint: sales == 0
                  ? 'Sin ventas aún'
                  : profit < 0
                      ? 'Los gastos superan las ventas'
                      : 'Margen ${(profit / sales * 100).round()} %',
              icon: Icons.savings_outlined,
              color: profit >= 0 ? KekiColors.blueDeep : KekiColors.red,
            ),
            StatCard(
              label: 'Por cobrar',
              value: cop(receivable),
              hint: 'Saldos de pedidos',
              icon: Icons.account_balance_wallet_outlined,
              color: KekiColors.amber,
              onTap: () => ShellNav.goTo(context, Section.pedidos),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, c) {
          final twoCols = c.maxWidth > 900;
          final left = SectionCard(
            title: 'Próximos pedidos',
            trailing: Text(
              '$today para hoy · ${overdue.length} atrasados',
              style: const TextStyle(fontSize: 12, color: KekiColors.text2),
            ),
            child: upcoming.isEmpty
                ? const EmptyState(
                    icon: Icons.event_available,
                    title: 'Nada pendiente esta semana')
                : Column(
                    children: [
                      for (final o in upcoming.take(10))
                        _UpcomingTile(order: o, overdue: overdue.contains(o)),
                    ],
                  ),
          );
          final right = Column(
            children: [
              SectionCard(
                title: 'Por comprar',
                trailing: TextButton(
                  onPressed: () => showShoppingList(context),
                  child: const Text('Lista de compras'),
                ),
                child: store.lowStock.isEmpty
                    ? const Text('Todo el inventario está sobre el mínimo.',
                        style: TextStyle(color: KekiColors.text2))
                    : Column(
                        children: [
                          for (final i in store.lowStock.take(8))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Icon(Icons.circle,
                                      size: 8,
                                      color: i.stock <= 0
                                          ? KekiColors.red
                                          : KekiColors.amber),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(i.name)),
                                  Text(
                                    '${friendlyQty(i.stock, i.unit)} / mín. '
                                    '${friendlyQty(i.minStock, i.unit)}',
                                    style: const TextStyle(
                                        fontSize: 12, color: KekiColors.text2),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Gastos por categoría',
                child: categories.isEmpty
                    ? const Text('Sin gastos este mes.',
                        style: TextStyle(color: KekiColors.text2))
                    : Column(
                        children: [
                          for (final e in categories)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(child: Text(e.key)),
                                      Text(cop(e.value),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: e.value / categories.first.value,
                                      minHeight: 6,
                                      color: KekiColors.pinkDeep,
                                      backgroundColor: KekiColors.pinkTint,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          );
          if (!twoCols) {
            return Column(children: [left, const SizedBox(height: 16), right]);
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: left),
              const SizedBox(width: 16),
              Expanded(flex: 2, child: right),
            ],
          );
        }),
      ],
    );
  }
}

/// Aviso con ícono, texto y un botón (en el celular, el botón va debajo).
class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, required this.action});

  final Widget icon;
  final Widget text;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final message = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [icon, const SizedBox(width: 12), Expanded(child: text)],
    );
    return SectionCard(
      child: isCompact(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [message, const SizedBox(height: 10), action],
            )
          : Row(
              children: [Expanded(child: message), const SizedBox(width: 12), action],
            ),
    );
  }
}

class _UpcomingTile extends StatelessWidget {
  const _UpcomingTile({required this.order, required this.overdue});

  final Order order;
  final bool overdue;

  @override
  Widget build(BuildContext context) {
    final o = order;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => showOrderDetail(context, o.id),
      leading: CircleAvatar(
        backgroundColor: KekiColors.blueTint,
        child: Text('#${o.number}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      ),
      title: Text(o.client, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(o.items.map((i) => '${i.qty}× ${i.name}').join(', '),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('${relativeDay(o.dueAt)} · ${clock(o.dueAt)}',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: overdue ? KekiColors.red : KekiColors.text)),
          const SizedBox(height: 4),
          StatusChip(o.status),
        ],
      ),
    );
  }
}
