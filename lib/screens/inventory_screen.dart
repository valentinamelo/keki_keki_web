// Ingredientes: el catálogo de insumos (como la hoja de ingredientes del
// Excel) con categoría, marcas y presentaciones con su precio, y el
// inventario: stock, mínimo, compras, ajustes por conteo e historial.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'expenses_screen.dart';

/// Nombre que se muestra para un ingrediente sin categoría.
const String kNoCategory = 'Sin categoría';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  bool _onlyLow = false;
  String _query = '';

  /// Categoría elegida en el filtro (`null` = todas).
  String? _category;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final q = _query.trim().toLowerCase();
    String cat(Ingredient i) => i.category.isEmpty ? kNoCategory : i.category;
    final categories = {for (final i in store.ingredients.values) cat(i)}.toList()
      ..sort();
    final list = store.ingredientList
        .where((i) => !_onlyLow || i.low)
        .where((i) => _category == null || cat(i) == _category)
        .where((i) =>
            q.isEmpty ||
            i.name.toLowerCase().contains(q) ||
            i.presentations.any((p) =>
                p.brand.toLowerCase().contains(q) || p.store.toLowerCase().contains(q)))
        .toList()
      ..sort((a, b) {
        final c = cat(a).compareTo(cat(b));
        return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final value = store.ingredients.values.fold(0.0, (s, i) => s + i.stockValue);

    return PageBody(
      title: 'Ingredientes',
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
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Buscar por ingrediente, marca o lugar de compra'),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          ],
        ),
        if (categories.length > 1) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Todas'),
                selected: _category == null,
                onSelected: (_) => setState(() => _category = null),
              ),
              for (final c in categories)
                ChoiceChip(
                  label: Text(c),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Card(
          child: list.isEmpty
              ? EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: store.ingredients.isEmpty
                      ? 'Aún no hay ingredientes'
                      : 'Nada coincide con el filtro',
                  message: store.ingredients.isEmpty
                      ? 'Registra cada insumo con su categoría y las marcas o '
                          'presentaciones en que lo compras.'
                      : null,
                )
              : Column(
                  children: [
                    const TableHeader(
                      ['Ingrediente', 'Stock', 'Mínimo', 'Costo', 'Valor', ''],
                      flex: [4, 2, 2, 2, 2, 4],
                    ),
                    for (var k = 0; k < list.length; k++) ...[
                      if (k == 0 || cat(list[k]) != cat(list[k - 1]))
                        Container(
                          width: double.infinity,
                          color: KekiColors.blueTint,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Text(cat(list[k]),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, color: KekiColors.blueDeep)),
                        ),
                      _IngredientRow(ingredient: list[k]),
                    ],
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
    final p = i.costPresentation;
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
                    if (p != null) presentationLabel(p),
                    if (i.presentations.length > 1) '${i.presentations.length} presentaciones',
                    if (p == null && i.supplier.isNotEmpty) i.supplier,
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
              child: Text(i.unitCost > 0 ? '${unitPrice(i.unitCost)}/${i.unit.symbol}' : '—')),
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
                            ? 'Se borra de los ingredientes.'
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

/// «Nariño · 2.500 g · $8.800 · Insumos».
String presentationLabel(Presentation p) => [
      if (p.brand.isNotEmpty) p.brand,
      '${number(p.qty)} ${p.unit.symbol}',
      cop(p.price),
      if (p.store.isNotEmpty) p.store,
    ].join(' · ');

/// Precio por unidad con decimales cuando es menor a $100 (harina a $3,5/g).
String unitPrice(double v) => v < 100 ? '\$${number(v, decimals: 1)}' : cop(v);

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

/// Fila editable de una marca o presentación.
class _PresentationDraft {
  _PresentationDraft([Presentation? p])
      : id = p?.id ?? newId(),
        brand = TextEditingController(text: p?.brand),
        qty = TextEditingController(text: p == null ? '' : number(p.qty, decimals: 3)),
        price = TextEditingController(text: p == null || p.price == 0 ? '' : '${p.price}'),
        store = TextEditingController(text: p?.store),
        unit = p?.unit,
        preferred = p?.preferred ?? false;

  final String id;
  final TextEditingController brand, qty, price, store;
  Unit? unit;
  bool preferred;

  /// `null` si la fila está incompleta (sin cantidad o sin precio).
  Presentation? build(Unit fallback) {
    final q = parseNumber(qty.text) ?? 0;
    final p = int.tryParse(price.text) ?? 0;
    if (q <= 0 || p <= 0) return null;
    return Presentation(
      id: id,
      brand: brand.text.trim(),
      qty: q,
      unit: unit ?? fallback,
      price: p,
      store: store.text.trim(),
      preferred: preferred,
    );
  }

  void dispose() {
    for (final c in [brand, qty, price, store]) {
      c.dispose();
    }
  }
}

class _IngredientFormState extends State<_IngredientForm> {
  final _formKey = GlobalKey<FormState>();
  late final Ingredient? _i = widget.ingredient;
  late final _name = TextEditingController(text: _i?.name);
  late final _category = TextEditingController(text: _i?.category);
  late final _stock = TextEditingController(text: _i == null ? '' : number(_i.stock, decimals: 3));
  late final _min = TextEditingController(text: _i == null ? '' : number(_i.minStock, decimals: 3));
  late final _cost = TextEditingController(
      text: _i == null || _i.costPerUnit == 0 ? '' : number(_i.costPerUnit, decimals: 2));
  late final _cup = TextEditingController(
      text: _i == null || _i.gramsPerCup == 0 ? '' : number(_i.gramsPerCup));
  late final _supplier = TextEditingController(text: _i?.supplier);
  late Unit _unit = _i?.unit ?? Unit.g;
  late final List<_PresentationDraft> _presentations = [
    for (final p in _i?.presentations ?? const <Presentation>[]) _PresentationDraft(p),
  ];

  /// Filas quitadas: sus campos se liberan al cerrar el formulario.
  final List<_PresentationDraft> _removed = [];

  @override
  void dispose() {
    for (final c in [_name, _category, _stock, _min, _cost, _cup, _supplier]) {
      c.dispose();
    }
    for (final p in [..._presentations, ..._removed]) {
      p.dispose();
    }
    super.dispose();
  }

  List<Presentation> get _builtPresentations => [
        for (final d in _presentations) ?d.build(_unit),
      ];

  /// Ingrediente con lo que hay escrito (para calcular el costo en vivo).
  Ingredient _draft() => (_i ?? Ingredient(id: newId(), name: '', unit: _unit)).copyWith(
        name: _name.text.trim(),
        unit: _unit,
        category: _category.text.trim(),
        minStock: parseNumber(_min.text) ?? 0,
        costPerUnit: parseNumber(_cost.text) ?? 0,
        gramsPerCup: parseNumber(_cup.text) ?? 0,
        supplier: _supplier.text.trim(),
        presentations: _builtPresentations,
      );

  Future<bool> _save() async {
    if (!_formKey.currentState!.validate()) return false;
    final incomplete = _presentations.where((d) => d.build(_unit) == null).length;
    if (incomplete > 0) {
      showSnack(context, 'Completa la cantidad y el precio de cada presentación, o bórrala');
      return false;
    }
    final store = StoreScope.read(context);
    final updated = _draft();
    final stock = parseNumber(_stock.text) ?? 0;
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
    final store = StoreScope.of(context);
    final cupApplies = _unit.dimension == Dimension.masa;
    final draft = _draft();
    final costFrom = draft.costPresentation;
    final categories = {
      ...kIngredientCategories,
      for (final i in store.ingredients.values)
        if (i.category.isNotEmpty) i.category,
    }.toList();

    return FormDialog(
      title: _i == null ? 'Nuevo ingrediente' : 'Editar ${_i.name}',
      width: 820,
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
                Expanded(
                  flex: 3,
                  child: Autocomplete<String>(
                    initialValue: TextEditingValue(text: _category.text),
                    optionsBuilder: (v) => categories.where(
                        (c) => c.toLowerCase().contains(v.text.toLowerCase())),
                    onSelected: (c) => setState(() => _category.text = c),
                    fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextFormField(
                      controller: ctrl,
                      focusNode: focus,
                      decoration: const InputDecoration(
                          labelText: 'Categoría', hintText: 'Lácteos, Empaques…'),
                      onChanged: (v) => _category.text = v,
                    ),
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
                    controller: _cup,
                    enabled: cupApplies,
                    decoration: InputDecoration(
                      labelText: 'Gramos por taza',
                      helperText: cupApplies ? 'Opcional · harina ≈ 125' : 'Solo si se pesa',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(
                  child: Text('Marcas y presentaciones',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ),
                TextButton.icon(
                  onPressed: () => setState(
                      () => _presentations.add(_PresentationDraft()..unit = _unit)),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Agregar presentación'),
                ),
              ],
            ),
            if (_presentations.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Agrega cada marca o tamaño en que lo compras (ej. Nariño, 2.500 g, '
                  '\$8.800, Insumos). La marca con ★ fija el costo en las recetas; '
                  'si no marcas ninguna, se usa la más barata.',
                  style: TextStyle(fontSize: 12.5, color: KekiColors.text2),
                ),
              ),
            for (final d in _presentations) _presentationRow(d, draft),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _cost,
                    enabled: costFrom == null,
                    decoration: InputDecoration(
                      labelText: 'Precio por ${_unit.symbol} (sin presentaciones)',
                      prefixText: '\$ ',
                      helperText: costFrom == null
                          ? 'Se actualiza con cada compra'
                          : 'Lo fija la presentación ★',
                    ),
                    onChanged: (_) => setState(() {}),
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
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: KekiColors.blueTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                draft.unitCost <= 0
                    ? 'Sin precio todavía: las recetas que lo usen avisarán.'
                    : 'Costo en recetas: ${unitPrice(draft.unitCost)} por ${_unit.symbol}'
                        '${costFrom == null ? ' (precio de la última compra)' : ' · ${presentationLabel(costFrom)}'}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _presentationRow(_PresentationDraft d, Ingredient draft) {
    final built = d.build(_unit);
    final perUnit = built == null ? null : draft.priceFrom(built);
    final convertible = built == null || perUnit != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            tooltip: d.preferred ? 'Marca preferida' : 'Marcar como preferida',
            onPressed: () => setState(() {
              final was = d.preferred;
              for (final o in _presentations) {
                o.preferred = false;
              }
              d.preferred = !was;
            }),
            icon: Icon(d.preferred ? Icons.star : Icons.star_border,
                color: d.preferred ? KekiColors.amber : KekiColors.text2),
          ),
          Expanded(
            flex: 3,
            child: TextField(
              controller: d.brand,
              decoration: const InputDecoration(labelText: 'Marca'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: d.qty,
              decoration: const InputDecoration(labelText: 'Contenido'),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 88,
            child: DropdownButtonFormField<Unit>(
              isExpanded: true,
              initialValue: d.unit ?? _unit,
              decoration: const InputDecoration(labelText: 'Unidad'),
              items: [
                for (final u in Unit.values) DropdownMenuItem(value: u, child: Text(u.symbol)),
              ],
              onChanged: (u) => setState(() => d.unit = u),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: d.price,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Precio',
                prefixText: '\$ ',
                helperText: perUnit == null
                    ? (convertible ? null : 'Falta gramos por taza')
                    : '${unitPrice(perUnit)}/${_unit.symbol}',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: d.store,
              decoration: const InputDecoration(labelText: 'Dónde comprar'),
            ),
          ),
          IconButton(
            tooltip: 'Quitar presentación',
            onPressed: () => setState(() {
              _presentations.remove(d);
              _removed.add(d);
            }),
            icon: const Icon(Icons.close, size: 18, color: KekiColors.text2),
          ),
        ],
      ),
    );
  }
}
