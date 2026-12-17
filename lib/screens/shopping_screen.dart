// Lista de compras: qué comprar para los pedidos de los próximos días,
// en paquetes de la presentación preferida y agrupado por lugar de compra.
// Se puede imprimir o mandar por WhatsApp.

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../logic/shopping.dart';
import '../print/print_html.dart';
import '../web/browser.dart';
import '../widgets/common.dart';

/// Abre la lista de compras.
Future<void> showShoppingList(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _ShoppingDialog());

class _ShoppingDialog extends StatefulWidget {
  const _ShoppingDialog();

  @override
  State<_ShoppingDialog> createState() => _ShoppingDialogState();
}

class _ShoppingDialogState extends State<_ShoppingDialog> {
  /// Días hacia adelante: 1 = hoy, 3, 7.
  int _days = 3;
  bool _keepMinimum = true;

  DateTime get _until {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + _days);
  }

  String get _period {
    final last = _until.subtract(const Duration(days: 1));
    return _days == 1
        ? 'Pedidos de hoy (y atrasados)'
        : 'Pedidos hasta el ${shortDate(last)} (y atrasados)';
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final list = shoppingList(
        store.orders.values, store.products, store.recipes, store.ingredients,
        until: _until, keepMinimum: _keepMinimum);
    final groups = byPlace(list);
    final total = list.fold(0.0, (s, i) => s + i.estimate);

    return AlertDialog(
      title: const Text('Lista de compras'),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final (label, d) in [('Hoy', 1), ('3 días', 3), ('7 días', 7)])
                    ChoiceChip(
                      label: Text(label),
                      selected: _days == d,
                      onSelected: (_) => setState(() => _days = d),
                    ),
                  FilterChip(
                    label: const Text('Reponer hasta el mínimo'),
                    selected: _keepMinimum,
                    onSelected: (v) => setState(() => _keepMinimum = v),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '$_period que todavía no se empiezan, contando las recetas usadas '
                'dentro de otras.${_keepMinimum ? ' Más lo necesario para no bajar del mínimo.' : ''}',
                style: const TextStyle(fontSize: 12.5, color: KekiColors.text2),
              ),
              const SizedBox(height: 12),
              if (list.isEmpty)
                const EmptyState(
                  icon: Icons.check_circle_outline,
                  title: 'No hace falta comprar nada',
                  message: 'Con el stock actual alcanza para esos pedidos.',
                )
              else ...[
                for (final e in groups.entries) ...[
                  Container(
                    color: KekiColors.blueTint,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(e.key,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, color: KekiColors.blueDeep)),
                        ),
                        Text(cop(e.value.fold(0.0, (s, i) => s + i.estimate)),
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  const TableHeader(['Ingrediente', 'Falta', 'Comprar', 'Valor aprox.'],
                      flex: [4, 2, 4, 2]),
                  for (final i in e.value)
                    if (isCompact(context))
                      MobileRow(
                        title: Text(i.ingredient.name),
                        lines: [
                          Text(i.buyText,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, color: KekiColors.text)),
                          Text('Falta ${friendlyQty(i.missing, i.ingredient.unit)} · hay '
                              '${friendlyQty(i.ingredient.stock, i.ingredient.unit)}'
                              '${i.needed > 0 ? ' · pedidos ${friendlyQty(i.needed, i.ingredient.unit)}' : ''}'),
                        ],
                        trailing: Text(cop(i.estimate)),
                      )
                    else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: const BoxDecoration(
                          border: Border(top: BorderSide(color: KekiColors.border))),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(i.ingredient.name,
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                                Text(
                                  'Hay ${friendlyQty(i.ingredient.stock, i.ingredient.unit)}'
                                  '${i.needed > 0 ? ' · pedidos ${friendlyQty(i.needed, i.ingredient.unit)}' : ''}',
                                  style: const TextStyle(fontSize: 12, color: KekiColors.text2),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                              flex: 2,
                              child: Text(friendlyQty(i.missing, i.ingredient.unit),
                                  style: const TextStyle(
                                      color: KekiColors.red, fontWeight: FontWeight.w600))),
                          Expanded(
                              flex: 4,
                              child: Text(i.buyText,
                                  style: const TextStyle(fontWeight: FontWeight.w700))),
                          Expanded(flex: 2, child: Text(cop(i.estimate))),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                ],
                Align(
                  alignment: Alignment.centerRight,
                  child: Text('Total estimado: ${cop(total)}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Los paquetes son de la presentación con ★ (o la más barata). Los '
                  'ingredientes sin presentación se piden en su unidad.',
                  style: TextStyle(fontSize: 12, color: KekiColors.text2),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
        OutlinedButton.icon(
          onPressed: list.isEmpty
              ? null
              : () {
                  final text = shoppingText(list, store.businessName, _period);
                  if (!openUrl('https://wa.me/?text=${Uri.encodeComponent(text)}')) {
                    showSnack(context, 'Permite ventanas emergentes para abrir WhatsApp.');
                  }
                },
          icon: const Icon(Icons.chat_outlined, size: 18),
          label: const Text('WhatsApp'),
        ),
        FilledButton.icon(
          onPressed: list.isEmpty
              ? null
              : () {
                  if (!printHtml(shoppingHtml(list, store.businessName, _period))) {
                    showSnack(context, 'Permite ventanas emergentes para imprimir.');
                  }
                },
          icon: const Icon(Icons.print_outlined, size: 18),
          label: const Text('Imprimir'),
        ),
      ],
    );
  }
}
