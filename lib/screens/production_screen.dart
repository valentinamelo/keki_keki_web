// Producción del día: comandas de los pedidos que se entregan ese día y los
// ingredientes que necesitan, comparados con el inventario.

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../logic/costing.dart';
import '../models/models.dart';
import '../print/print_html.dart';
import '../web/browser.dart';
import '../widgets/common.dart';
import 'order_form.dart';
import 'shopping_screen.dart';

class ProductionScreen extends StatefulWidget {
  const ProductionScreen({super.key});

  @override
  State<ProductionScreen> createState() => _ProductionScreenState();
}

class _ProductionScreenState extends State<ProductionScreen> {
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

  void _print(String html) {
    if (!printHtml(html)) {
      showSnack(context, 'El navegador bloqueó la ventana: permite ventanas emergentes.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final today = dayOf(DateTime.now());
    final orders = store.orderList
        .where((o) => o.status != OrderStatus.cancelado && sameDay(o.dueAt, _day))
        .toList();
    final active = orders.where((o) => o.status != OrderStatus.entregado).toList();
    final needsAll = ingredientNeeds(
        active, store.products, store.recipes, store.ingredients);
    // Lo que todavía no se ha descontado del inventario (pedidos sin empezar).
    final needsPending = ingredientNeeds(active.where((o) => !o.stockApplied),
        store.products, store.recipes, store.ingredients);
    final rows = needsAll.entries.toList()
      ..sort((a, b) => (store.ingredients[a.key]?.name ?? '')
          .compareTo(store.ingredients[b.key]?.name ?? ''));
    final withoutRecipe = {
      for (final o in active)
        for (final i in o.items)
          if (store.recipes[store.products[i.productId]?.recipeId] == null) i.name,
    };

    return PageBody(
      title: 'Producción',
      subtitle: 'Comandas e ingredientes para ${relativeDay(_day).toLowerCase()} · ${shortDate(_day)}',
      actions: [
        for (final (label, offset) in [('Hoy', 0), ('Mañana', 1), ('Pasado mañana', 2)])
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
        OutlinedButton.icon(
          onPressed: () => showShoppingList(context),
          icon: const Icon(Icons.shopping_cart_outlined, size: 18),
          label: const Text('Lista de compras'),
        ),
        OutlinedButton.icon(
          onPressed: active.isEmpty ? null : () => _print(comandasHtml(active, store)),
          icon: const Icon(Icons.print_outlined, size: 18),
          label: const Text('Imprimir comandas'),
        ),
        FilledButton.icon(
          onPressed: active.isEmpty
              ? null
              : () => _print(productionHtml(_day, active, store)),
          icon: const Icon(Icons.checklist, size: 18),
          label: const Text('Imprimir producción'),
        ),
      ],
      children: [
        if (orders.isEmpty)
          const Card(
            child: EmptyState(
              icon: Icons.soup_kitchen_outlined,
              title: 'No hay pedidos para este día',
              message: 'Elige otra fecha o crea un pedido desde Pedidos.',
            ),
          )
        else ...[
          const Text('Comandas',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          ResponsiveGrid(
            minWidth: 300,
            children: [for (final o in orders) _ComandaCard(order: o)],
          ),
          const SizedBox(height: 20),
          SectionCard(
            title: 'Ingredientes necesarios',
            trailing: Text(
              'De ${active.length} pedido${active.length == 1 ? '' : 's'} sin entregar',
              style: const TextStyle(fontSize: 12, color: KekiColors.text2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (rows.isEmpty)
                  const Text(
                      'Ningún producto de estos pedidos tiene receta, así que no '
                      'se pueden calcular ingredientes.',
                      style: TextStyle(color: KekiColors.text2))
                else ...[
                  const TableHeader(
                      ['Ingrediente', 'Necesario', 'Por descontar', 'En stock', 'Falta comprar'],
                      flex: [3, 2, 2, 2, 2]),
                  for (final e in rows)
                    _NeedRow(
                      ingredient: store.ingredients[e.key]!,
                      needed: e.value,
                      pending: needsPending[e.key] ?? 0,
                    ),
                ],
                if (withoutRecipe.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      'Sin receta (no se cuentan): ${withoutRecipe.join(', ')}',
                      style: const TextStyle(fontSize: 12, color: KekiColors.text2),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    '«Por descontar» es lo de los pedidos que aún no empiezan: '
                    'al marcarlos En preparación se restan del inventario.',
                    style: TextStyle(fontSize: 12, color: KekiColors.text2),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _NeedRow extends StatelessWidget {
  const _NeedRow({required this.ingredient, required this.needed, required this.pending});

  final Ingredient ingredient;
  final double needed;
  final double pending;

  @override
  Widget build(BuildContext context) {
    final u = ingredient.unit;
    final missing = pending - ingredient.stock;
    final missingText = missing > 0
        ? Text(friendlyQty(missing, u),
            style: const TextStyle(color: KekiColors.red, fontWeight: FontWeight.w700))
        : const Text('Alcanza ✓', style: TextStyle(color: KekiColors.green));
    if (isCompact(context)) {
      return MobileRow(
        title: Text(ingredient.name),
        lines: [
          Text('Necesario ${friendlyQty(needed, u)}'
              '${pending > 0 ? ' · por descontar ${friendlyQty(pending, u)}' : ''}'),
          Text('En stock ${friendlyQty(ingredient.stock, u)}'),
        ],
        trailing: missingText,
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: KekiColors.border)),
      ),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text(ingredient.name)),
          Expanded(flex: 2, child: Text(friendlyQty(needed, u))),
          Expanded(flex: 2, child: Text(pending > 0 ? friendlyQty(pending, u) : '—')),
          Expanded(flex: 2, child: Text(friendlyQty(ingredient.stock, u))),
          Expanded(flex: 2, child: missingText),
        ],
      ),
    );
  }
}

class _ComandaCard extends StatelessWidget {
  const _ComandaCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final next = o.status.next;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showOrderDetail(context, o.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('#${o.number}',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(clock(o.dueAt),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  StatusChip(o.status),
                ],
              ),
              const SizedBox(height: 4),
              Text('${o.client} · ${o.delivery ? 'Domicilio' : 'Recoge'}',
                  style: const TextStyle(color: KekiColors.text2, fontSize: 12.5)),
              const Divider(height: 18),
              for (final i in o.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${i.qty}× ${i.name}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      if (i.choices.isNotEmpty)
                        Text(i.choicesText,
                            style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: KekiColors.blueDeep)),
                      if (i.notes.isNotEmpty)
                        Text(i.notes,
                            style: const TextStyle(
                                fontSize: 12.5, fontStyle: FontStyle.italic)),
                    ],
                  ),
                ),
              if (o.notes.isNotEmpty)
                Text('Nota: ${o.notes}',
                    style: const TextStyle(fontSize: 12.5, color: KekiColors.text2)),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Imprimir comanda',
                    onPressed: () => printComanda(context, o),
                    icon: const Icon(Icons.print_outlined, size: 20),
                  ),
                  const Spacer(),
                  if (next != null)
                    FilledButton.tonal(
                      onPressed: () => StoreScope.read(context).setOrderStatus(o, next),
                      child: Text(next.actionLabel),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
