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
import 'invoice_import.dart';
import 'shopping_screen.dart';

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
    final repeated = store.repeatedIngredientIds;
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

    final lowFilter = FilterChip(
      label: Text('Solo por comprar (${store.lowStock.length})'),
      selected: _onlyLow,
      onSelected: (v) => setState(() => _onlyLow = v),
    );
    final search = TextField(
      decoration: const InputDecoration(
          prefixIcon: Icon(Icons.search),
          hintText: 'Buscar por ingrediente, marca o lugar de compra'),
      onChanged: (v) => setState(() => _query = v),
    );
    return PageBody(
      title: 'Ingredientes',
      subtitle: '${store.ingredients.length} ingredientes · valor en bodega ${cop(value)} · '
          '${store.lowStock.length} por comprar',
      actions: [
        OutlinedButton.icon(
          onPressed: () => showInvoiceImport(context),
          icon: const Icon(Icons.receipt_long_outlined, size: 18),
          label: const Text('Importar factura'),
        ),
        OutlinedButton.icon(
          onPressed: () => showShoppingList(context),
          icon: const Icon(Icons.shopping_cart_outlined, size: 18),
          label: const Text('Lista de compras'),
        ),
        FilledButton.icon(
          onPressed: () => showIngredientForm(context),
          icon: const Icon(Icons.add),
          label: const Text('Nuevo ingrediente'),
        ),
      ],
      children: [
        if (isCompact(context))
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [lowFilter, const SizedBox(height: 10), search],
          )
        else
          Row(
            children: [lowFilter, const SizedBox(width: 10), Expanded(child: search)],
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
                      _IngredientRow(
                          ingredient: list[k], repeated: repeated.contains(list[k].id)),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _IngredientRow extends StatelessWidget {
  const _IngredientRow({required this.ingredient, this.repeated = false});

  final Ingredient ingredient;

  /// Hay otro ingrediente con el mismo nombre.
  final bool repeated;

  @override
  Widget build(BuildContext context) {
    final i = ingredient;
    final color = i.stock <= 0
        ? KekiColors.red
        : i.low
            ? KekiColors.amber
            : KekiColors.green;
    final p = i.costPresentation;
    final detail = [
      if (p != null) presentationLabel(p),
      if (i.presentations.length > 1) '${i.presentations.length} presentaciones',
      if (p == null && i.supplier.isNotEmpty) i.supplier,
      if (i.gramsPerCup > 0) '1 taza ≈ ${number(i.gramsPerCup)} g',
    ].join(' · ');
    final cost = i.unitCost > 0 ? '${unitPrice(i.unitCost)}/${i.unit.symbol}' : '—';
    if (isCompact(context)) {
      return MobileRow(
        onTap: () => showIngredientForm(context, ingredient: i),
        title: Text(i.name),
        lines: [
          if (repeated) const _RepeatedTag(),
          if (detail.isNotEmpty) Text(detail),
          Text('Mínimo ${friendlyQty(i.minStock, i.unit)} · $cost · ${cop(i.stockValue)}'),
        ],
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 9, color: color),
            const SizedBox(width: 6),
            Text(friendlyQty(i.stock, i.unit),
                style: TextStyle(fontWeight: FontWeight.w700, color: color)),
          ],
        ),
        actions: [
          RowAction('Registrar compra', Icons.add_shopping_cart,
              () => showExpenseForm(context, purchaseOf: i)),
          RowAction('Ajustar (conteo)', Icons.tune, () => _adjust(context, i)),
          RowAction('Historial', Icons.history, () => _history(context, i)),
          RowAction('Editar', Icons.edit_outlined,
              () => showIngredientForm(context, ingredient: i)),
          RowAction('Borrar', Icons.delete_outline, () => _delete(context, i),
              color: KekiColors.red),
        ],
      );
    }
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
                if (repeated) const _RepeatedTag(),
                Text(detail, style: const TextStyle(fontSize: 12, color: KekiColors.text2)),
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
          Expanded(flex: 2, child: Text(cost)),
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
                  onPressed: () => _delete(context, i),
                  icon: const Icon(Icons.delete_outline, size: 20, color: KekiColors.red),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, Ingredient i) async {
    final store = StoreScope.read(context);
    final used = store.recipesUsing(i.id);
    final inProducts = store.productsWithComponent(i.id);
    final ok = await confirm(context,
        title: '¿Borrar ${i.name}?',
        message: used.isEmpty && inProducts.isEmpty
            ? 'Se borra de los ingredientes.'
            : [
                if (used.isNotEmpty)
                  'Lo usan ${used.length} receta(s): '
                      '${used.map((r) => r.name).join(', ')}.',
                if (inProducts.isNotEmpty)
                  'Lo llevan ${inProducts.length} producto(s): '
                      '${inProducts.map((p) => p.name).join(', ')}.',
                'Quedarán con un ingrediente borrado.',
              ].join(' '));
    if (ok) await store.deleteIngredient(i.id);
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

/// Aviso de que otro ingrediente se llama igual.
class _RepeatedTag extends StatelessWidget {
  const _RepeatedTag();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 2),
        child: Tooltip(
          message: 'Hay otro ingrediente con este nombre. En las recetas se '
              'distinguen por la marca, la categoría y la unidad. Si es el '
              'mismo, deja uno solo (o cámbiale el nombre a uno: «Margarina '
              'de hojaldre»).',
          child: Tag('Nombre repetido', color: KekiColors.amber),
        ),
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
/// Con [initialName] e [initialPresentation] un ingrediente nuevo arranca
/// lleno (por ejemplo, desde una factura).
Future<Ingredient?> showIngredientForm(BuildContext context,
        {Ingredient? ingredient, String? initialName, Presentation? initialPresentation}) =>
    showDialog<Ingredient>(
        context: context,
        builder: (_) => _IngredientForm(
            ingredient: ingredient,
            initialName: initialName,
            initialPresentation: initialPresentation));

class _IngredientForm extends StatefulWidget {
  const _IngredientForm({this.ingredient, this.initialName, this.initialPresentation});

  final Ingredient? ingredient;
  final String? initialName;
  final Presentation? initialPresentation;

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

  /// `true` si no se ha escrito nada (se ignora al guardar).
  bool get isBlank => [brand, qty, price, store].every((c) => c.text.trim().isEmpty);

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

/// Unidad en que conviene llevar el inventario según cómo se compra:
/// gramos si se pesa, mililitros si es líquido, unidades o metros.
Unit baseUnitFor(Unit u) => switch (u.dimension) {
      Dimension.masa => Unit.g,
      Dimension.volumen => Unit.ml,
      Dimension.unidades => Unit.unidad,
      Dimension.longitud => Unit.m,
    };

class _IngredientFormState extends State<_IngredientForm> {
  final _formKey = GlobalKey<FormState>();
  late final Ingredient? _i = widget.ingredient;
  late final _name = TextEditingController(text: _i?.name ?? widget.initialName);
  late final _category = TextEditingController(text: _i?.category);
  late final _stock = TextEditingController(text: _i == null ? '' : number(_i.stock, decimals: 3));
  late final _min = TextEditingController(text: _i == null ? '' : number(_i.minStock, decimals: 3));
  late final _cost = TextEditingController(
      text: _i == null || _i.costPerUnit == 0 ? '' : number(_i.costPerUnit, decimals: 2));
  late final _cup = TextEditingController(
      text: _i == null || _i.gramsPerCup == 0 ? '' : number(_i.gramsPerCup));
  late Unit _unit = _i?.unit ??
      (widget.initialPresentation == null ? Unit.g : baseUnitFor(widget.initialPresentation!.unit));

  /// Si se cambió a mano «Se lleva en»; si no, sigue a la presentación.
  late bool _unitChosen = _i != null;

  /// Un ingrediente nuevo arranca con una presentación en blanco para llenar.
  late final List<_PresentationDraft> _presentations = [
    for (final p in _i?.presentations ?? const <Presentation>[]) _PresentationDraft(p),
    if (_i == null && widget.initialPresentation != null)
      _PresentationDraft(widget.initialPresentation)
    else if ((_i?.presentations ?? const []).isEmpty && (_i?.costPerUnit ?? 0) == 0)
      _PresentationDraft()..unit = Unit.g,
  ];

  /// Filas quitadas: sus campos se liberan al cerrar el formulario.
  final List<_PresentationDraft> _removed = [];

  @override
  void dispose() {
    for (final c in [_name, _category, _stock, _min, _cost, _cup]) {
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
        presentations: _builtPresentations,
      );

  /// Al cambiar la unidad de una presentación, el inventario la sigue
  /// (solo en ingredientes nuevos y si no se eligió a mano).
  void _followUnit(Unit u) {
    if (_i == null && !_unitChosen) _unit = baseUnitFor(u);
  }

  Future<bool> _save() async {
    if (!_formKey.currentState!.validate()) return false;
    final incomplete =
        _presentations.where((d) => !d.isBlank && d.build(_unit) == null).length;
    if (incomplete > 0) {
      showSnack(context, 'Escribe la cantidad y el precio de cada presentación, o quítala');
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
    final several = _presentations.length > 1;
    final categories = {
      ...kIngredientCategories,
      for (final i in store.ingredients.values)
        if (i.category.isNotEmpty) i.category,
    }.toList();
    const section = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);

    return FormDialog(
      title: _i == null ? 'Nuevo ingrediente' : 'Editar ${_i.name}',
      width: 820,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FieldRow([
              FieldCell(
                TextFormField(
                  controller: _name,
                  autofocus: _i == null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Nombre',
                    hintText: 'Harina de trigo',
                  ),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el nombre' : null,
                ),
              ),
              FieldCell(
                Autocomplete<String>(
                  initialValue: TextEditingValue(text: _category.text),
                  optionsBuilder: (v) =>
                      categories.where((c) => c.toLowerCase().contains(v.text.toLowerCase())),
                  onSelected: (c) => setState(() => _category.text = c),
                  fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextFormField(
                    controller: ctrl,
                    focusNode: focus,
                    decoration: const InputDecoration(
                      labelText: 'Categoría',
                      hintText: 'Harinas y almidones',
                    ),
                    onChanged: (v) => _category.text = v,
                  ),
                ),
              ),
            ], crossAxisAlignment: CrossAxisAlignment.center),
            const SizedBox(height: 18),
            Text(several ? 'Marcas y presentaciones' : 'Marca y presentación', style: section),
            const SizedBox(height: 4),
            Text(
              several
                  ? 'La que tenga ★ fija el costo en las recetas; si ninguna la tiene, '
                      'se usa la más barata.'
                  : 'Cómo lo compras: marca, cuánto trae el paquete y cuánto cuesta.',
              style: const TextStyle(fontSize: 12.5, color: KekiColors.text2),
            ),
            const SizedBox(height: 10),
            for (final d in _presentations) _presentationCard(d, draft, several),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _presentations.add(_PresentationDraft()
                  ..unit = _presentations.isEmpty
                      ? _unit
                      : _presentations.last.unit ?? _unit)),
                icon: const Icon(Icons.add, size: 18),
                label: Text(_presentations.isEmpty
                    ? 'Agregar marca y presentación'
                    : 'Otra marca o presentación'),
              ),
            ),
            if (_presentations.isEmpty) ...[
              const SizedBox(height: 4),
              SizedBox(
                width: 320,
                child: TextFormField(
                  controller: _cost,
                  decoration: InputDecoration(
                    labelText: 'Precio por ${_unit.symbol}',
                    prefixText: '\$ ',
                    helperText: 'Solo si no registras presentación',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: KekiColors.blueTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                draft.unitCost <= 0
                    ? 'Escribe la presentación y su precio para calcular el valor unitario.'
                    : 'Costo en recetas: ${unitPrice(draft.unitCost)} por ${_unit.symbol}'
                        '${costFrom == null ? '' : ' · ${presentationLabel(costFrom)}'}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 18),
            const Text('Inventario', style: section),
            const SizedBox(height: 10),
            FieldRow([
              FieldCell(
                DropdownButtonFormField<Unit>(
                  // Se redibuja cuando la presentación cambia la unidad.
                  key: ValueKey(_unit),
                  isExpanded: true,
                  initialValue: _unit,
                  decoration: const InputDecoration(
                    labelText: 'Se lleva en',
                    helperText: 'Para stock y recetas',
                  ),
                  items: [
                    for (final u in Unit.values)
                      DropdownMenuItem(value: u, child: Text('${u.plural} (${u.symbol})')),
                  ],
                  onChanged: (u) => setState(() {
                    _unit = u ?? _unit;
                    _unitChosen = true;
                  }),
                ),
                width: 170,
                half: true,
              ),
              FieldCell(
                TextFormField(
                  controller: _stock,
                  decoration: InputDecoration(
                    labelText: _i == null ? 'Stock inicial' : 'Stock actual',
                    suffixText: _unit.symbol,
                  ),
                ),
                half: true,
              ),
              FieldCell(
                TextFormField(
                  controller: _min,
                  decoration: InputDecoration(
                    labelText: 'Avisar cuando quede',
                    suffixText: _unit.symbol,
                  ),
                ),
                half: true,
              ),
              FieldCell(
                TextFormField(
                  controller: _cup,
                  enabled: cupApplies,
                  decoration: InputDecoration(
                    labelText: 'Gramos por taza',
                    helperText: cupApplies ? 'Opcional · harina ≈ 125' : 'Solo si se pesa',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                half: true,
              ),
            ]),
          ],
        ),
      ),
    );
  }

  /// Tarjeta de una presentación: marca, cantidad + unidad, precio, dónde
  /// comprar y el valor unitario que resulta.
  Widget _presentationCard(_PresentationDraft d, Ingredient draft, bool several) {
    final built = d.build(_unit);
    final perUnit = built == null ? null : draft.priceFrom(built);
    final String valueText;
    if (built == null) {
      valueText = '—';
    } else if (perUnit == null) {
      valueText = 'Falta gramos por taza';
    } else {
      valueText = '${unitPrice(perUnit)} por ${_unit.symbol}';
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      decoration: BoxDecoration(
        border: Border.all(
            color: d.preferred && several ? KekiColors.amber : KekiColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          FieldRow([
            FieldCell(
              TextField(
                controller: d.brand,
                decoration: const InputDecoration(labelText: 'Marca', hintText: 'Nariño'),
              ),
              flex: 3,
            ),
            FieldCell(
              TextField(
                controller: d.qty,
                decoration: const InputDecoration(labelText: 'Cantidad', hintText: '1000'),
                onChanged: (_) => setState(() {}),
              ),
              flex: 2,
              half: true,
            ),
            FieldCell(
              DropdownButtonFormField<Unit>(
                isExpanded: true,
                initialValue: d.unit ?? _unit,
                decoration: const InputDecoration(labelText: 'Unidad'),
                items: [
                  for (final u in Unit.values)
                    DropdownMenuItem(value: u, child: Text('${u.plural} (${u.symbol})')),
                ],
                onChanged: (u) => setState(() {
                  d.unit = u;
                  if (u != null) _followUnit(u);
                }),
              ),
              width: 130,
              half: true,
            ),
            FieldCell(
              TextField(
                controller: d.price,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Precio',
                  prefixText: '\$ ',
                  hintText: '3700',
                ),
                onChanged: (_) => setState(() {}),
              ),
              flex: 2,
              half: true,
            ),
            FieldCell(
              IconButton(
                tooltip: 'Quitar presentación',
                onPressed: () => setState(() {
                  _presentations.remove(d);
                  _removed.add(d);
                }),
                icon: const Icon(Icons.close, size: 18, color: KekiColors.text2),
              ),
              width: 40,
            ),
          ]),
          const SizedBox(height: 10),
          FieldRow([
            FieldCell(
              TextField(
                controller: d.store,
                decoration: const InputDecoration(
                  labelText: 'Dónde comprar (opcional)',
                  hintText: 'Insumos, D1…',
                ),
              ),
              flex: 3,
            ),
            FieldCell(
              Row(
                children: [
                  const Text('Valor unitario: ', style: TextStyle(color: KekiColors.text2)),
                  Flexible(
                    child: Text(
                      valueText,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: perUnit == null && built != null
                            ? KekiColors.amber
                            : KekiColors.blueDeep,
                      ),
                    ),
                  ),
                ],
              ),
              flex: 4,
            ),
            if (several)
              FieldCell(
                IconButton(
                  tooltip: d.preferred ? 'Marca preferida' : 'Marcar como preferida',
                  onPressed: () => setState(() {
                    final was = d.preferred;
                    for (final o in _presentations) {
                      o.preferred = false;
                    }
                    d.preferred = !was;
                  }),
                  icon: Icon(
                    d.preferred ? Icons.star : Icons.star_border,
                    color: d.preferred ? KekiColors.amber : KekiColors.text2,
                  ),
                ),
                fit: true,
              )
            else
              const FieldCell(SizedBox(), width: 40),
          ], crossAxisAlignment: CrossAxisAlignment.center),
        ],
      ),
    );
  }
}
