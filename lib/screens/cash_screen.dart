// Caja: lo que entró en un día (pagos de pedidos), separado por medio de
// pago, y los gastos registrados ese mismo día. Sirve para cuadrar el
// efectivo y revisar lo que llegó a Nequi, Daviplata o al banco.

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'order_form.dart';

class CashScreen extends StatefulWidget {
  const CashScreen({super.key});

  @override
  State<CashScreen> createState() => _CashScreenState();
}

class _CashScreenState extends State<CashScreen> {
  DateTime _day = dayOf(DateTime.now());

  Future<void> _pickDay() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _day = d);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final today = dayOf(DateTime.now());
    final next = _day.add(const Duration(days: 1));
    final payments = store.paymentsBetween(_day, next);
    final received = payments.fold(0, (s, e) => s + e.$2.amount);
    final expenses =
        store.expenseList.where((e) => sameDay(e.date, _day)).toList();
    final spent = expenses.fold(0, (s, e) => s + e.amount);
    final month = DateTime(_day.year, _day.month);
    final monthReceived = store
        .paymentsBetween(month, DateTime(month.year, month.month + 1))
        .fold(0, (s, e) => s + e.$2.amount);

    final byMethod = <PaymentMethod, (int, int)>{};
    for (final (_, p) in payments) {
      final (sum, count) = byMethod[p.method] ?? (0, 0);
      byMethod[p.method] = (sum + p.amount, count + 1);
    }

    return PageBody(
      title: 'Caja',
      subtitle: '${relativeDay(_day)} · ${shortDate(_day)} · '
          'cobrado en ${monthName(_day)}: ${cop(monthReceived)}',
      actions: [
        for (final (label, offset) in [('Hoy', 0), ('Ayer', -1)])
          ChoiceChip(
            label: Text(label),
            selected: sameDay(_day, today.add(Duration(days: offset))),
            onSelected: (_) =>
                setState(() => _day = today.add(Duration(days: offset))),
          ),
        OutlinedButton.icon(
          onPressed: _pickDay,
          icon: const Icon(Icons.event, size: 18),
          label: const Text('Otro día'),
        ),
      ],
      children: [
        ResponsiveGrid(
          children: [
            StatCard(
              label: 'Cobrado',
              value: cop(received),
              hint: '${payments.length} pago(s)',
              icon: Icons.point_of_sale,
              color: KekiColors.green,
            ),
            StatCard(
              label: 'Efectivo recibido',
              value: cop(byMethod[PaymentMethod.efectivo]?.$1 ?? 0),
              hint: 'Lo que debería haber en la caja',
              icon: Icons.payments_outlined,
              color: KekiColors.amber,
            ),
            StatCard(
              label: 'Gastos del día',
              value: cop(spent),
              hint: '${expenses.length} registro(s)',
              icon: Icons.shopping_bag_outlined,
              color: KekiColors.pinkDeep,
            ),
            StatCard(
              label: 'Cobrado − gastos',
              value: cop(received - spent),
              icon: Icons.savings_outlined,
              color: received >= spent ? KekiColors.blueDeep : KekiColors.red,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (payments.isEmpty)
          const Card(
            child: EmptyState(
              icon: Icons.point_of_sale,
              title: 'No hay pagos este día',
              message: 'Los pagos se registran en el detalle de cada pedido '
                  '(«Registrar pago») o como abono al crearlo.',
            ),
          )
        else
          LayoutBuilder(builder: (context, c) {
            final methods = SectionCard(
              title: 'Por medio de pago',
              child: Column(
                children: [
                  for (final m in PaymentMethod.values)
                    if (byMethod[m] case (final sum, final count))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Expanded(child: Text(m.label)),
                            Text('$count  ·  ',
                                style: const TextStyle(color: KekiColors.text2)),
                            Text(cop(sum),
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                  const Divider(height: 18),
                  Row(
                    children: [
                      const Expanded(
                          child: Text('Total',
                              style: TextStyle(fontWeight: FontWeight.w700))),
                      Text(cop(received),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ],
                  ),
                ],
              ),
            );
            final list = SectionCard(
              title: 'Pagos',
              child: Column(
                children: [
                  for (final (o, p) in payments)
                    InkWell(
                      onTap: () => showOrderDetail(context, o.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: isCompact(context)
                            ? Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '#${o.number} · ${o.client}'
                                          '${o.status == OrderStatus.cancelado ? ' (cancelado)' : ''}',
                                        ),
                                        Text('${clock(p.date)} · ${p.method.label}',
                                            style: const TextStyle(
                                                fontSize: 12.5, color: KekiColors.text2)),
                                      ],
                                    ),
                                  ),
                                  Text(cop(p.amount),
                                      style: const TextStyle(fontWeight: FontWeight.w600)),
                                ],
                              )
                            : Row(
                          children: [
                            SizedBox(
                                width: 80,
                                child: Text(clock(p.date),
                                    style: const TextStyle(color: KekiColors.text2))),
                            Expanded(
                              child: Text(
                                '#${o.number} · ${o.client}'
                                '${o.status == OrderStatus.cancelado ? ' (cancelado)' : ''}',
                              ),
                            ),
                            SizedBox(width: 130, child: Text(p.method.label)),
                            Text(cop(p.amount),
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
            return c.maxWidth > 900
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: methods),
                      const SizedBox(width: 16),
                      Expanded(flex: 3, child: list),
                    ],
                  )
                : Column(children: [methods, const SizedBox(height: 16), list]);
          }),
      ],
    );
  }
}
