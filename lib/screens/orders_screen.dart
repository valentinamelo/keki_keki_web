// Pedidos: lista con filtros por estado y fecha, búsqueda y acciones rápidas.

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'order_form.dart';

enum _StatusFilter {
  abiertos('Abiertos'),
  pendiente('Pendientes'),
  enPreparacion('En preparación'),
  listo('Listos'),
  entregado('Entregados'),
  cancelado('Cancelados'),
  todos('Todos');

  const _StatusFilter(this.label);
  final String label;

  bool matches(Order o) => switch (this) {
        abiertos => o.status.isOpen,
        todos => true,
        pendiente => o.status == OrderStatus.pendiente,
        enPreparacion => o.status == OrderStatus.enPreparacion,
        listo => o.status == OrderStatus.listo,
        entregado => o.status == OrderStatus.entregado,
        cancelado => o.status == OrderStatus.cancelado,
      };
}

enum _DateFilter {
  todas('Cualquier fecha'),
  atrasados('Atrasados'),
  hoy('Hoy'),
  manana('Mañana'),
  semana('Próximos 7 días'),
  mes('Este mes');

  const _DateFilter(this.label);
  final String label;

  bool matches(Order o, DateTime now) {
    final d = dayOf(o.dueAt);
    final today = dayOf(now);
    return switch (this) {
      todas => true,
      atrasados => d.isBefore(today) && o.status.isOpen,
      hoy => sameDay(d, today),
      manana => sameDay(d, today.add(const Duration(days: 1))),
      semana => !d.isBefore(today) && d.isBefore(today.add(const Duration(days: 7))),
      mes => d.year == now.year && d.month == now.month,
    };
  }
}

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  _StatusFilter _status = _StatusFilter.abiertos;
  _DateFilter _date = _DateFilter.todas;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final now = DateTime.now();
    final q = _query.trim().toLowerCase();
    var list = store.orderList
        .where((o) => _status.matches(o) && _date.matches(o, now))
        .where((o) =>
            q.isEmpty ||
            o.client.toLowerCase().contains(q) ||
            o.phone.contains(q) ||
            '#${o.number}'.contains(q) ||
            o.items.any((i) => i.name.toLowerCase().contains(q)))
        .toList();
    // Los terminados se ven del más reciente al más antiguo.
    if (_status == _StatusFilter.entregado || _status == _StatusFilter.cancelado) {
      list = list.reversed.toList();
    }
    final total = list.fold(0, (s, o) => s + o.total);
    final balance = list
        .where((o) => o.status != OrderStatus.cancelado)
        .fold(0, (s, o) => s + o.balance);

    final dateFilter = DropdownButtonFormField<_DateFilter>(
      initialValue: _date,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Fecha de entrega'),
      items: [
        for (final f in _DateFilter.values) DropdownMenuItem(value: f, child: Text(f.label)),
      ],
      onChanged: (f) => setState(() => _date = f ?? _date),
    );
    final search = TextField(
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.search),
        hintText: 'Buscar por cliente, celular, número o producto',
      ),
      onChanged: (v) => setState(() => _query = v),
    );

    return PageBody(
      title: 'Pedidos',
      subtitle: '${list.length} pedidos · total ${cop(total)} · por cobrar ${cop(balance)}',
      actions: [
        FilledButton.icon(
          onPressed: () => showOrderForm(context),
          icon: const Icon(Icons.add),
          label: const Text('Nuevo pedido'),
        ),
      ],
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final f in _StatusFilter.values)
              ChoiceChip(
                label: Text(f.label),
                selected: f == _status,
                onSelected: (_) => setState(() => _status = f),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (isCompact(context))
          Column(children: [dateFilter, const SizedBox(height: 10), search])
        else
          Row(
            children: [
              SizedBox(width: 220, child: dateFilter),
              const SizedBox(width: 10),
              Expanded(child: search),
            ],
          ),
        const SizedBox(height: 14),
        Card(
          child: list.isEmpty
              ? EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No hay pedidos con estos filtros',
                  action: FilledButton.icon(
                    onPressed: () => showOrderForm(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Nuevo pedido'),
                  ),
                )
              : Column(
                  children: [
                    const TableHeader(
                      ['#', 'Entrega', 'Cliente', 'Productos', 'Total', 'Saldo', 'Estado', ''],
                      flex: [1, 3, 3, 5, 2, 2, 3, 3],
                    ),
                    const Divider(height: 1),
                    for (final o in list) _OrderRow(order: o, now: now),
                  ],
                ),
        ),
      ],
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, required this.now});

  final Order order;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final late = o.status.isOpen && o.dueAt.isBefore(now);
    final next = o.status.next;
    final canAdvance = next != null && o.status != OrderStatus.cancelado;
    if (isCompact(context)) {
      return MobileRow(
        onTap: () => showOrderDetail(context, o.id),
        title: Text('#${o.number} · ${o.client}', maxLines: 1, overflow: TextOverflow.ellipsis),
        lines: [
          Text(
            '${relativeDay(o.dueAt)} · ${shortDate(o.dueAt)} · ${clock(o.dueAt)} · '
            '${o.delivery ? 'Domicilio' : 'Recoge'}',
            style: TextStyle(
                color: late ? KekiColors.red : null,
                fontWeight: late ? FontWeight.w600 : null),
          ),
          Text(o.items.map((i) => '${i.qty}× ${i.name}').join(', '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: KekiColors.text, fontSize: 13.5)),
          Text.rich(TextSpan(children: [
            TextSpan(text: 'Total ${cop(o.total)} · '),
            TextSpan(
              text: o.paid ? 'Pagado' : 'Saldo ${cop(o.balance)}',
              style: TextStyle(
                  color: o.paid ? KekiColors.green : KekiColors.text,
                  fontWeight: FontWeight.w600),
            ),
          ])),
        ],
        trailing: StatusChip(o.status),
        bottom: canAdvance
            ? FilledButton.tonal(
                onPressed: () => StoreScope.read(context).setOrderStatus(o, next),
                child: Text(next.actionLabel),
              )
            : null,
        actions: [
          RowAction('Imprimir comanda', Icons.print_outlined, () => printComanda(context, o)),
        ],
      );
    }
    return InkWell(
      onTap: () => showOrderDetail(context, o.id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: KekiColors.border)),
        ),
        child: Row(
          children: [
            Expanded(
                flex: 1,
                child: Text('${o.number}',
                    style: const TextStyle(fontWeight: FontWeight.w700))),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(relativeDay(o.dueAt),
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: late ? KekiColors.red : KekiColors.text)),
                  Text('${shortDate(o.dueAt)} · ${clock(o.dueAt)}',
                      style: const TextStyle(fontSize: 12, color: KekiColors.text2)),
                ],
              ),
            ),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.client, overflow: TextOverflow.ellipsis),
                  Text(o.delivery ? 'Domicilio' : 'Recoge',
                      style: const TextStyle(fontSize: 12, color: KekiColors.text2)),
                ],
              ),
            ),
            Expanded(
              flex: 5,
              child: Text(
                o.items.map((i) => '${i.qty}× ${i.name}').join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(flex: 2, child: Text(cop(o.total))),
            Expanded(
              flex: 2,
              child: Text(
                o.paid ? 'Pagado' : cop(o.balance),
                style: TextStyle(
                    color: o.paid ? KekiColors.green : KekiColors.text,
                    fontWeight: o.paid ? FontWeight.w600 : FontWeight.normal),
              ),
            ),
            Expanded(
                flex: 3,
                child: Align(
                    alignment: Alignment.centerLeft, child: StatusChip(o.status))),
            Expanded(
              flex: 3,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Imprimir comanda',
                    onPressed: () => printComanda(context, o),
                    icon: const Icon(Icons.print_outlined, size: 20),
                  ),
                  if (canAdvance)
                    Flexible(
                      child: Tooltip(
                        message: 'Marcar como ${next.label}',
                        child: TextButton(
                          onPressed: () =>
                              StoreScope.read(context).setOrderStatus(o, next),
                          child: Text(next.actionLabel,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
