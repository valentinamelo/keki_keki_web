// Inventario: ingredientes e insumos con stock, mínimo, costo, compras,
// ajustes por conteo e historial de movimientos.

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'expenses_screen.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  bool _onlyLow = false;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final q = _query.trim().toLowerCase();
    final list = store.ingredientList
        .where((i) => !_onlyLow || i.low)
        .where((i) => q.isEmpty || i.name.toLowerCase().contains(q))
        .toList();
    final value = store.ingredients.values.fold(0.0, (s, i) => s + i.stockValue);

    return PageBody(
      title: 'Inventario',
      subtitle: '${store.ingredients.length} ingredientes · valor en bodega ${cop(value)} · '
          '${store.lowStock.length} por comprar',
      actions: [
        FilledButton.icon(
          onPressed: () => showIngredientForm(context),
          icon: const Icon(Icons.add),
          label: const Text('Nuevo ingrediente'),
        ),
      ],
      children: [
        Row(
          children: [
            FilterChip(
              label: Text('Solo por comprar (${store.lowStock.length})'),
              selected: _onlyLow,
              onSelected: (v) => setState(() => _onlyLow = v),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search), hintText: 'Buscar ingrediente'),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          child: list.isEmpty
              ? EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: store.ingredients.isEmpty
                      ? 'Aún no hay ingredientes'
                      : 'Nada coincide con el filtro',
                  message: store.ingredients.isEmpty
                      ? 'Registra cada insumo con la unidad en que lo compras y su precio.'
                      : null,
                )
              : Column(
                  children: [
                    const TableHeader(
                      ['Ingrediente', 'Stock', 'Mínimo', 'Costo', 'Valor', ''],
                      flex: [4, 2, 2, 2, 2, 4],
                    ),
                    for (final i in list) _IngredientRow(ingredient: i),
                  ],
                ),
        ),
      ],
    );
  }
}

class _IngredientRow extends StatelessWidget {
  const _IngredientRow({required this.ingredient});

  final Ingredient ingredient;

  @override
  Widget build(BuildContext context) {
    final i = ingredient;
    final color = i.stock <= 0
        ? KekiColors.red
        : i.low
            ? KekiColors.amber
            : KekiColors.green;
    return Container(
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
                Text(i.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  [
                    if (i.supplier.isNotEmpty) i.supplier,
                    if (i.gramsPerCup > 0) '1 taza ≈ ${number(i.gramsPerCup)} g',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12, color: KekiColors.text2),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Row(
              children: [
                Icon(Icons.circle, size: 9, color: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(friendlyQty(i.stock, i.unit),
                      style: TextStyle(fontWeight: FontWeight.w600, color: color)),
                ),
              ],
            ),
          ),
          Expanded(flex: 2, child: Text(friendlyQty(i.minStock, i.unit))),
          Expanded(
              flex: 2,
              child: Text(i.costPerUnit > 0 ? '${cop(i.costPerUnit)}/${i.unit.symbol}' : '—')),
          Expanded(flex: 2, child: Text(cop(i.stockValue))),
          Expanded(
            flex: 4,
            child: Wrap(
              alignment: WrapAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => showExpenseForm(context, purchaseOf: i),
                  icon: const Icon(Icons.add_shopping_cart, size: 18),
                  label: const Text('Compra'),
                ),
                IconButton(
                  tooltip: 'Ajustar (conteo)',
                  onPressed: () => _adjust(context, i),
                  icon: const Icon(Icons.tune, size: 20),
                ),
                IconButton(
                  tooltip: 'Historial',
                  onPressed: () => _history(context, i),
                  icon: const Icon(Icons.history, size: 20),
                ),
                IconButton(
                  tooltip: 'Editar',
                  onPressed: () => showIngredientForm(context, ingredient: i),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                IconButton(
                  tooltip: 'Borrar',
                  onPressed: () async {
                    final store = StoreScope.read(context);
                    final used = store.recipesUsing(i.id);
                    final ok = await confirm(context,
                        title: '¿Borrar ${i.name}?',
                        message: used.isEmpty
                            ? 'Se borra del inventario.'
                            : 'Lo usan ${used.length} receta(s): '
                                '${used.map((r) => r.name).join(', ')}. '
                                'Quedarán con un ingrediente borrado.');
                    if (ok) await store.deleteIngredient(i.id);
                  },
                  icon: const Icon(Icons.delete_outline, size: 20, color: KekiColors.red),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _adjust(BuildContext context, Ingredient i) async {
    final qty = TextEditingController(text: number(i.stock, decimals: 3));
    final reason = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (context) => FormDialog(
        title: 'Ajustar ${i.name}',
        width: 380,
        saveLabel: 'Ajustar',
        onSave: () async {
          final v = parseNumber(qty.text);
          if (v == null) {
            showSnack(context, 'Escribe la cantidad que hay');
            return false;
          }
          await StoreScope.read(context).setStock(i.id, v, reason.text);
          return true;
        },
        child: Column(
          children: [
            TextField(
              controller: qty,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Cantidad que hay ahora',
                suffixText: i.unit.symbol,
                helperText: 'El sistema tiene ${friendlyQty(i.stock, i.unit)}',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              decoration: const InputDecoration(
                  labelText: 'Motivo (opcional)', hintText: 'Conteo, se dañó, regalo…'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _history(BuildContext context, Ingredient i) => showDialog<void>(
        context: context,
        builder: (context) {
          final moves = StoreScope.of(context).movementsOf(i.id);
          return AlertDialog(
            title: Text('Movimientos de ${i.name}'),
            content: SizedBox(
              width: 520,
              child: moves.isEmpty
                  ? const Text('Todavía no hay movimientos.')
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final m in moves)
                          ListTile(
                            dense: true,
                            leading: Icon(
                              m.delta >= 0 ? Icons.arrow_downward : Icons.arrow_upward,
                              color: m.delta >= 0 ? KekiColors.green : KekiColors.red,
                            ),
                            title: Text(m.reason),
                            subtitle: Text('${dateWithYear(m.date)} · ${clock(m.date)}'),
                            trailing: Text(
                              '${m.delta >= 0 ? '+' : '−'}${friendlyQty(m.delta.abs(), i.unit)}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                    ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
            ],
          );
        },
      );
}

/// Formulario de ingrediente (nuevo si [ingredient] es `null`).
Future<Ingredient?> showIngredientForm(BuildContext context, {Ingredient? ingredient}) =>
    showDialog<Ingredient>(
        context: context, builder: (_) => _IngredientForm(ingredient: ingredient));

class _IngredientForm extends StatefulWidget {
  const _IngredientForm({this.ingredient});

  final Ingredient? ingredient;

  @override
  State<_IngredientForm> createState() => _IngredientFormState();
}

class _IngredientFormState extends State<_IngredientForm> {
  final _formKey = GlobalKey<FormState>();
  late final Ingredient? _i = widget.ingredient;
  late final _name = TextEditingController(text: _i?.name);
  late final _stock = TextEditingController(text: _i == null ? '' : number(_i.stock, decimals: 3));
  late final _min = TextEditingController(text: _i == null ? '' : number(_i.minStock, decimals: 3));
  late final _cost = TextEditingController(
      text: _i == null || _i.costPerUnit == 0 ? '' : number(_i.costPerUnit, decimals: 2));
  late final _cup = TextEditingController(
      text: _i == null || _i.gramsPerCup == 0 ? '' : number(_i.gramsPerCup));
  late final _supplier = TextEditingController(text: _i?.supplier);
  late Unit _unit = _i?.unit ?? Unit.kg;

  @override
  void dispose() {
    for (final c in [_name, _stock, _min, _cost, _cup, _supplier]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<bool> _save() async {
    if (!_formKey.currentState!.validate()) return false;
    final store = StoreScope.read(context);
    final base = _i ?? Ingredient(id: newId(), name: '', unit: _unit);
    final stock = parseNumber(_stock.text) ?? 0;
    final updated = base.copyWith(
      name: _name.text.trim(),
      unit: _unit,
      minStock: parseNumber(_min.text) ?? 0,
      costPerUnit: parseNumber(_cost.text) ?? 0,
      gramsPerCup: parseNumber(_cup.text) ?? 0,
      supplier: _supplier.text.trim(),
    );
    if (_i == null) {
      // El stock inicial queda como movimiento para tener historial.
      await store.saveIngredient(updated.copyWith(stock: 0));
      if (stock != 0) await store.setStock(updated.id, stock, 'Stock inicial');
    } else {
      await store.saveIngredient(updated);
      if (stock != _i.stock) await store.setStock(_i.id, stock, 'Corrección al editar');
    }
    if (mounted) Navigator.pop(context, store.ingredients[updated.id]);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final cupApplies = _unit.dimension == Dimension.masa;
    return FormDialog(
      title: _i == null ? 'Nuevo ingrediente' : 'Editar ${_i.name}',
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    controller: _name,
                    autofocus: _i == null,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Nombre'),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el nombre' : null,
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 170,
                  child: DropdownButtonFormField<Unit>(
                    isExpanded: true,
                    initialValue: _unit,
                    decoration: const InputDecoration(labelText: 'Se lleva en'),
                    items: [
                      for (final u in Unit.values)
                        DropdownMenuItem(value: u, child: Text('${u.plural} (${u.symbol})')),
                    ],
                    onChanged: (u) => setState(() => _unit = u ?? _unit),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _stock,
                    decoration: InputDecoration(
                        labelText: _i == null ? 'Stock inicial' : 'Stock actual',
                        suffixText: _unit.symbol),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _min,
                    decoration: InputDecoration(
                        labelText: 'Avisar cuando quede', suffixText: _unit.symbol),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _cost,
                    decoration: InputDecoration(
                        labelText: 'Precio por ${_unit.symbol}', prefixText: '\$ '),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _cup,
                    enabled: cupApplies,
                    decoration: InputDecoration(
                      labelText: 'Gramos por taza (opcional)',
                      helperText: cupApplies
                          ? 'Para usar tazas o cucharadas en recetas. Harina ≈ 125, azúcar ≈ 200.'
                          : 'Solo para ingredientes que se pesan.',
                      helperMaxLines: 2,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _supplier,
                    decoration: const InputDecoration(labelText: 'Proveedor (opcional)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'El precio se actualiza solo cada vez que registras una compra.',
              style: TextStyle(fontSize: 12, color: KekiColors.text2),
            ),
          ],
        ),
      ),
    );
  }
}
