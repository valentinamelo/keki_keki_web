// Productos: lo que se vende, con su receta, costo calculado, margen y
// precio sugerido.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../data/store.dart';
import '../logic/costing.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Detalle del costo para un aviso: «Ingredientes $8.000 + …».
String costBreakdown(ProductCost c) => [
      'Ingredientes ${cop(c.ingredients)}',
      if (c.overhead > 0) 'Indirectos ${cop(c.overhead)}',
      if (c.fixed > 0) 'Lleva además ${cop(c.fixed)}',
      if (c.extra > 0) 'Otros ${cop(c.extra)}',
      if (c.labor > 0) 'Mano de obra ${cop(c.labor)}',
    ].join(' + ');

/// Margen que se usa para el precio sugerido.
const double kTargetMargin = 0.6;

Color _marginColor(double? m) => m == null
    ? KekiColors.text2
    : m >= 0.5
        ? KekiColors.green
        : m >= 0.3
            ? KekiColors.amber
            : KekiColors.red;

class ProductsScreen extends StatelessWidget {
  const ProductsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final list = store.productList;
    return PageBody(
      title: 'Productos',
      subtitle: 'Precio, costo según la receta y margen de cada producto',
      actions: [
        FilledButton.icon(
          onPressed: () => showProductForm(context),
          icon: const Icon(Icons.add),
          label: const Text('Nuevo producto'),
        ),
      ],
      children: [
        Card(
          child: list.isEmpty
              ? EmptyState(
                  icon: Icons.cake_outlined,
                  title: 'Aún no hay productos',
                  message: 'Un producto puede usar una receta: así el panel calcula '
                      'su costo y descuenta los ingredientes al prepararlo.',
                  action: FilledButton.icon(
                    onPressed: () => showProductForm(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Nuevo producto'),
                  ),
                )
              : Column(
                  children: [
                    const TableHeader(
                      ['Producto', 'Receta', 'Precio', 'Costo', 'Margen', 'Activo', ''],
                      flex: [4, 4, 2, 2, 2, 1, 2],
                    ),
                    for (final p in list) _ProductRow(product: p),
                  ],
                ),
        ),
        const SizedBox(height: 10),
        Text(
          'Margen = (precio − costo) ÷ precio. Verde desde 50 %, ámbar desde 30 %. '
          'El precio sugerido busca un margen de ${(kTargetMargin * 100).round()} %. '
          'El costo incluye ingredientes, empaque y, si los configuras en Ajustes › '
          'Costos, indirectos y mano de obra (pasa el cursor sobre el costo para '
          'ver el detalle). En productos con opciones (relleno, cubierta…), el '
          'costo es sin ellas: se suman en cada pedido según lo que se escoja, y '
          'Reportes las cuenta.',
          style: const TextStyle(fontSize: 12, color: KekiColors.text2),
        ),
      ],
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = product;
    final recipe = store.recipes[p.recipeId];
    final detail = store.costDetailOf(p);
    final cost = detail?.total;
    final m = margin(p.price, cost);
    final recipeText = [
      recipe == null ? 'Sin receta' : '${recipe.name} · ${number(p.portions)} porc.',
      if (p.components.isNotEmpty) '+ ${p.components.length} fijo(s)',
    ].join(' ');
    final marginText = Text(m == null ? '—' : '${(m * 100).round()} %',
        style: TextStyle(color: _marginColor(m), fontWeight: FontWeight.w700));
    if (isCompact(context)) {
      return Opacity(
        opacity: p.active ? 1 : 0.55,
        child: MobileRow(
          onTap: () => showProductForm(context, product: p),
          title: Text(p.name),
          lines: [
            Text([if (p.category.isNotEmpty) p.category, recipeText].join(' · ')),
            Text('Precio ${cop(p.price)} · costo ${cost == null ? '—' : cop(cost)}',
                style: const TextStyle(color: KekiColors.text)),
            if (!p.active) const Text('Inactivo'),
          ],
          trailing: marginText,
          actions: [
            RowAction('Editar', Icons.edit_outlined, () => showProductForm(context, product: p)),
            RowAction(p.active ? 'Desactivar' : 'Activar',
                p.active ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                () => StoreScope.read(context).saveProduct(p.copyWith(active: !p.active))),
            RowAction('Borrar', Icons.delete_outline, () => _delete(context),
                color: KekiColors.red),
          ],
        ),
      );
    }
    return Opacity(
      opacity: p.active ? 1 : 0.55,
      child: Container(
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
                  Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (p.category.isNotEmpty)
                    Text(p.category,
                        style: const TextStyle(fontSize: 12, color: KekiColors.text2)),
                ],
              ),
            ),
            Expanded(
              flex: 4,
              child: Text(
                recipeText,
                style: TextStyle(color: recipe == null ? KekiColors.text2 : KekiColors.text),
              ),
            ),
            Expanded(flex: 2, child: Text(cop(p.price))),
            Expanded(
              flex: 2,
              child: Tooltip(
                message: detail == null
                    ? 'Asigna una receta para calcular el costo'
                    : '${costBreakdown(detail)}\n'
                        'Precio sugerido: ${cop(suggestedPrice(detail.total, kTargetMargin))}',
                child: Text(cost == null ? '—' : cop(cost)),
              ),
            ),
            Expanded(flex: 2, child: marginText),
            Expanded(
              flex: 1,
              child: Switch(
                value: p.active,
                onChanged: (v) => StoreScope.read(context).saveProduct(p.copyWith(active: v)),
              ),
            ),
            Expanded(
              flex: 2,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Editar',
                    onPressed: () => showProductForm(context, product: p),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Borrar',
                    onPressed: () => _delete(context),
                    icon: const Icon(Icons.delete_outline, size: 20, color: KekiColors.red),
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

extension on _ProductRow {
  Future<void> _delete(BuildContext context) async {
    final p = product;
    final ok = await confirm(context,
        title: '¿Borrar ${p.name}?',
        message: 'Los pedidos que ya lo tienen no cambian. '
            'Si solo dejas de venderlo, mejor desactívalo.');
    if (ok && context.mounted) {
      await StoreScope.read(context).deleteProduct(p.id);
    }
  }
}

/// Formulario de producto (nuevo si [product] es `null`).
Future<void> showProductForm(BuildContext context, {Product? product}) =>
    showDialog<void>(context: context, builder: (_) => _ProductForm(product: product));

class _ProductForm extends StatefulWidget {
  const _ProductForm({this.product});

  final Product? product;

  @override
  State<_ProductForm> createState() => _ProductFormState();
}

/// Opción editable: [ref] es `r:id` (receta), `i:id` (ingrediente) o nada.
class _OptionDraft {
  _OptionDraft([ProductOption? o])
      : id = o?.id ?? newId(),
        name = TextEditingController(text: o?.name),
        extra = TextEditingController(
            text: o == null || o.extraPrice == 0 ? '' : '${o.extraPrice}'),
        ref = o?.recipeId != null
            ? 'r:${o!.recipeId}'
            : o?.ingredientId != null
                ? 'i:${o!.ingredientId}'
                : null;

  final String id;
  final TextEditingController name, extra;
  String? ref;

  ProductOption build() => ProductOption(
        id: id,
        name: name.text.trim(),
        recipeId: ref != null && ref!.startsWith('r:') ? ref!.substring(2) : null,
        ingredientId: ref != null && ref!.startsWith('i:') ? ref!.substring(2) : null,
        extraPrice: int.tryParse(extra.text) ?? 0,
      );

  void dispose() {
    name.dispose();
    extra.dispose();
  }
}

/// Línea editable de «lleva además»: [ref] es `i:id` o `r:id`.
class _ComponentDraft {
  _ComponentDraft([RecipeItem? c])
      : ref = c == null
            ? null
            : c.isRecipe
                ? 'r:${c.recipeId}'
                : 'i:${c.ingredientId}',
        qty = TextEditingController(text: c == null ? '1' : number(c.qty, decimals: 3)),
        unit = c?.unit ?? Unit.unidad;

  String? ref;
  final TextEditingController qty;
  Unit unit;

  bool get isRecipe => ref?.startsWith('r:') ?? false;
  String? get id => ref?.substring(2);

  /// `null` si falta el ingrediente o la cantidad.
  RecipeItem? build() {
    final q = parseNumber(qty.text) ?? 0;
    if (id == null || q <= 0) return null;
    return RecipeItem(
      ingredientId: isRecipe ? '' : id!,
      recipeId: isRecipe ? id : null,
      qty: q,
      unit: unit,
    );
  }
}

/// Grupo de opciones editable (Relleno, Cubierta…).
class _GroupDraft {
  _GroupDraft([OptionGroup? g, bool copy = false])
      : id = g == null || copy ? newId() : g.id,
        name = TextEditingController(text: g?.name),
        qty = TextEditingController(
            text: g == null || g.qty == 0 ? '' : number(g.qty, decimals: 3)),
        unit = g?.unit ?? Unit.g,
        required = g?.required ?? false,
        options = [
          for (final o in g?.options ?? const <ProductOption>[])
            _OptionDraft(copy ? ProductOption(
                id: newId(),
                name: o.name,
                recipeId: o.recipeId,
                ingredientId: o.ingredientId,
                extraPrice: o.extraPrice) : o),
        ];

  final String id;
  final TextEditingController name, qty;
  Unit unit;
  bool required;
  final List<_OptionDraft> options;

  OptionGroup build() => OptionGroup(
        id: id,
        name: name.text.trim(),
        required: required,
        qty: parseNumber(qty.text) ?? 0,
        unit: unit,
        options: [
          for (final o in options)
            if (o.name.text.trim().isNotEmpty) o.build(),
        ],
      );

  void dispose() {
    name.dispose();
    qty.dispose();
    for (final o in options) {
      o.dispose();
    }
  }
}

class _ProductFormState extends State<_ProductForm> {
  final _formKey = GlobalKey<FormState>();
  late final Product? _p = widget.product;
  late final _name = TextEditingController(text: _p?.name);
  late final _category = TextEditingController(text: _p?.category);
  late final _price = TextEditingController(text: _p == null ? '' : '${_p.price}');
  late final _portions =
      TextEditingController(text: _p == null ? '12' : number(_p.portions, decimals: 2));
  late final _extra = TextEditingController(text: _p == null ? '0' : '${_p.extraCost}');
  late final _minutes = TextEditingController(
      text: _p == null || _p.laborMinutes == 0 ? '' : number(_p.laborMinutes));
  late String? _recipeId = _p?.recipeId;
  late bool _active = _p?.active ?? true;
  late final String _id = _p?.id ?? newId();
  late final List<_GroupDraft> _groups = [
    for (final g in _p?.optionGroups ?? const <OptionGroup>[]) _GroupDraft(g),
  ];
  late final List<_ComponentDraft> _components = [
    for (final c in _p?.components ?? const <RecipeItem>[]) _ComponentDraft(c),
  ];

  /// Filas quitadas: se liberan al cerrar el formulario.
  final List<Object> _removed = [];

  @override
  void dispose() {
    for (final c in [_name, _category, _price, _portions, _extra, _minutes]) {
      c.dispose();
    }
    for (final g in _groups) {
      g.dispose();
    }
    for (final c in _components) {
      c.qty.dispose();
    }
    for (final r in _removed) {
      if (r is _GroupDraft) r.dispose();
      if (r is _OptionDraft) r.dispose();
      if (r is _ComponentDraft) r.qty.dispose();
    }
    super.dispose();
  }

  Product _build() => Product(
        id: _id,
        name: _name.text.trim(),
        price: int.tryParse(_price.text) ?? 0,
        category: _category.text.trim(),
        recipeId: _recipeId,
        portions: parseNumber(_portions.text) ?? 1,
        extraCost: int.tryParse(_extra.text) ?? 0,
        laborMinutes: parseNumber(_minutes.text) ?? 0,
        active: _active,
        optionGroups: [
          for (final g in _groups)
            if (g.name.text.trim().isNotEmpty) g.build(),
        ],
        components: [
          for (final c in _components) ?c.build(),
        ],
      );

  Future<bool> _save() async {
    if (!_formKey.currentState!.validate()) return false;
    if (_components.any((c) => c.ref != null && c.build() == null)) {
      showSnack(context, 'Escribe la cantidad de cada cosa que lleva además, o quítala');
      return false;
    }
    for (final g in _groups) {
      final name = g.name.text.trim();
      final hasOptions = g.options.any((o) => o.name.text.trim().isNotEmpty);
      if (name.isEmpty && hasOptions) {
        showSnack(context, 'Ponle nombre al grupo de opciones (Relleno, Cubierta…)');
        return false;
      }
      if (name.isNotEmpty && !hasOptions) {
        showSnack(context, 'Agrega al menos una opción a «$name», o quita el grupo');
        return false;
      }
    }
    await StoreScope.read(context).saveProduct(_build());
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final draft = _build();
    final detail = store.costDetailOf(draft);
    final cost = detail?.total;
    final m = margin(draft.price, cost);
    final hourly = store.costSettings.hourlyRate;
    final categories = {for (final p in store.products.values) p.category}
      ..removeWhere((c) => c.isEmpty);
    final digits = [FilteringTextInputFormatter.digitsOnly];

    return FormDialog(
      title: _p == null ? 'Nuevo producto' : 'Editar producto',
      width: 820,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              autofocus: _p == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  labelText: 'Nombre', hintText: 'Torta de chocolate 18-20 pers.'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el nombre' : null,
            ),
            const SizedBox(height: 12),
            FieldRow([
              FieldCell(
                Autocomplete<String>(
                  initialValue: TextEditingValue(text: _category.text),
                  optionsBuilder: (v) =>
                      categories.where((c) => c.toLowerCase().contains(v.text.toLowerCase())),
                  onSelected: (c) => _category.text = c,
                  fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextFormField(
                    controller: ctrl,
                    focusNode: focus,
                    decoration: const InputDecoration(
                      labelText: 'Categoría',
                      hintText: 'Tortas, Cupcakes…',
                    ),
                    onChanged: (v) => _category.text = v,
                  ),
                ),
                half: true,
              ),
              FieldCell(
                TextFormField(
                  controller: _price,
                  inputFormatters: digits,
                  decoration: const InputDecoration(
                    labelText: 'Precio de venta',
                    prefixText: '\$ ',
                  ),
                  validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0 ? 'Escribe el precio' : null,
                  onChanged: (_) => setState(() {}),
                ),
                half: true,
              ),
            ], crossAxisAlignment: CrossAxisAlignment.center),
            const SizedBox(height: 12),
            FieldRow([
              FieldCell(
                DropdownButtonFormField<String?>(
                  initialValue: store.recipes.containsKey(_recipeId) ? _recipeId : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Receta'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Sin receta')),
                    for (final r in store.recipeList)
                      DropdownMenuItem<String?>(
                        value: r.id,
                        child: Text('${r.name} (rinde ${r.portions})'),
                      ),
                  ],
                  onChanged: (id) => setState(() => _recipeId = id),
                ),
                flex: 3,
              ),
              FieldCell(
                TextFormField(
                  controller: _portions,
                  enabled: _recipeId != null,
                  decoration: const InputDecoration(
                    labelText: 'Porciones que usa',
                    helperText: 'Torta de 20 pers. = 20',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                half: true,
              ),
              FieldCell(
                TextFormField(
                  controller: _extra,
                  inputFormatters: digits,
                  decoration: const InputDecoration(
                    labelText: 'Otros costos',
                    prefixText: '\$ ',
                    helperText: 'Topper, cinta… (no descuenta inventario)',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                half: true,
              ),
            ], crossAxisAlignment: CrossAxisAlignment.center),
            const SizedBox(height: 12),
            TextFormField(
              controller: _minutes,
              decoration: InputDecoration(
                labelText: 'Minutos de trabajo por unidad',
                hintText: '45',
                helperText: hourly == 0
                    ? 'Hornear, rellenar, decorar y empacar. Pon el valor de tu hora '
                        'en Ajustes › Costos para que se sume.'
                    : 'Hornear, rellenar, decorar y empacar · tu hora vale ${cop(hourly)}',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            _componentsEditor(store),
            const SizedBox(height: 16),
            _optionsEditor(store),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _active,
              onChanged: (v) => setState(() => _active = v),
              title: const Text('Activo (aparece al crear pedidos)'),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: KekiColors.blueTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: detail == null || cost == null
                  ? const Text('Elige una receta (o agrega lo que lleva) para calcular '
                      'el costo y el margen.')
                  : Wrap(
                      spacing: 20,
                      runSpacing: 6,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Text(costBreakdown(detail),
                              style: const TextStyle(fontSize: 12.5, color: KekiColors.text2)),
                        ),
                        Text('Costo: ${cop(cost)}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('Margen: ${m == null ? '—' : '${(m * 100).round()} %'}',
                            style: TextStyle(color: _marginColor(m), fontWeight: FontWeight.w700)),
                        Text('Ganancia: ${cop(draft.price - cost)}'),
                        Text('Sugerido (${(kTargetMargin * 100).round()} %): '
                            '${cop(suggestedPrice(cost, kTargetMargin))}'),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// «Lleva además»: ingredientes o recetas en cantidad fija por unidad.
  Widget _componentsEditor(AppStore store) {
    final labels = store.ingredientLabels();
    final refs = <String, String>{
      for (final r in store.recipeList)
        if (r.id != _recipeId) 'r:${r.id}': '📖 ${r.name}',
      for (final i in store.ingredientList) 'i:${i.id}': labels[i.id]!,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Lleva además (cantidad fija por unidad)',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text(
          'Lo que no crece con las porciones: la caja y la base de este tamaño, '
          'el chantilly que lleva siempre… Se suma al costo con su precio y se '
          'descuenta del inventario al preparar.',
          style: TextStyle(fontSize: 12.5, color: KekiColors.text2),
        ),
        const SizedBox(height: 10),
        for (final c in _components)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FieldRow([
              FieldCell(
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: refs.containsKey(c.ref) ? c.ref : null,
                  decoration: InputDecoration(
                    labelText: 'Ingrediente o receta',
                    helperText: _componentCostText(c, store),
                  ),
                  items: [
                    for (final e in refs.entries)
                      DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    c.ref = v;
                    // Unidad por defecto: la del ingrediente, o lo que rinde la receta.
                    if (c.isRecipe) {
                      final r = store.recipes[c.id];
                      c.unit = r != null && r.yieldQty > 0 ? r.yieldUnit : Unit.unidad;
                    } else {
                      final i = store.ingredients[c.id];
                      if (i != null && i.toStockUnit(1, c.unit) == null) c.unit = i.unit;
                    }
                  }),
                ),
                flex: 4,
              ),
              FieldCell(
                TextField(
                  controller: c.qty,
                  decoration: const InputDecoration(labelText: 'Cantidad'),
                  onChanged: (_) => setState(() {}),
                ),
                width: 100,
              ),
              FieldCell(
                DropdownButtonFormField<Unit>(
                  key: ValueKey('${c.ref}-${c.unit}'),
                  isExpanded: true,
                  initialValue: c.unit,
                  decoration: const InputDecoration(labelText: 'Unidad'),
                  items: [
                    for (final u in Unit.values)
                      DropdownMenuItem(
                        value: u,
                        child: Text(c.isRecipe && u == Unit.unidad ? 'receta' : u.symbol),
                      ),
                  ],
                  onChanged: (u) => setState(() => c.unit = u ?? c.unit),
                ),
                width: 110,
              ),
              FieldCell(
                IconButton(
                  tooltip: 'Quitar',
                  onPressed: () => setState(() {
                    _components.remove(c);
                    _removed.add(c);
                  }),
                  icon: const Icon(Icons.close, size: 18, color: KekiColors.text2),
                ),
                fit: true,
              ),
            ]),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _components.add(_ComponentDraft())),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Agregar caja, base, chantilly…'),
          ),
        ),
      ],
    );
  }

  /// «Costo $2.500» de una línea de «lleva además», o qué le falta.
  String? _componentCostText(_ComponentDraft c, AppStore store) {
    final item = c.build();
    if (item == null) return null;
    final cost = componentCost(item, store.recipes, store.ingredients);
    if (cost != null) return 'Costo ${cop(cost)}';
    return c.isRecipe
        ? 'Esa receta no dice cuánto rinde en ${c.unit.plural}: úsala en «receta»'
        : 'No se puede pasar a la unidad del ingrediente';
  }

  /// Grupos de opciones (relleno, cubierta…) con sus opciones.
  Widget _optionsEditor(AppStore store) {
    final labels = store.ingredientLabels();
    final refs = <String, String>{
      for (final r in store.recipeList) 'r:${r.id}': '📖 ${r.name}',
      for (final i in store.ingredientList) 'i:${i.id}': labels[i.id]!,
    };
    final others = store.productList
        .where((p) => p.id != _id && p.optionGroups.isNotEmpty)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Opciones que se escogen en el pedido',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
            if (others.isNotEmpty)
              PopupMenuButton<Product>(
                tooltip: 'Copiar opciones de otro producto',
                onSelected: (p) => setState(() {
                  for (final g in p.optionGroups) {
                    _groups.add(_GroupDraft(g, true));
                  }
                }),
                itemBuilder: (_) => [
                  for (final p in others) PopupMenuItem(value: p, child: Text(p.name)),
                ],
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.copy_outlined, size: 16, color: KekiColors.blueDeep),
                      SizedBox(width: 6),
                      Text('Copiar de…', style: TextStyle(color: KekiColors.blueDeep)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Ej.: Relleno (opcional) con Arequipe, Frutos rojos…; Cubierta '
          '(obligatoria) con Chantilly, Ganache… Indica cuánto lleva una unidad '
          'de este producto; la receta o el ingrediente de cada opción se suma '
          'al costo y se descuenta del inventario.',
          style: TextStyle(fontSize: 12.5, color: KekiColors.text2),
        ),
        const SizedBox(height: 10),
        for (final g in _groups) _groupCard(g, refs, store),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _groups.add(_GroupDraft()..options.add(_OptionDraft()))),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Agregar grupo (Relleno, Cubierta…)'),
          ),
        ),
      ],
    );
  }

  Widget _groupCard(_GroupDraft g, Map<String, String> refs, AppStore store) {
    final group = g.build();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
      decoration: BoxDecoration(
        border: Border.all(color: KekiColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldRow([
            FieldCell(
              TextField(
                controller: g.name,
                decoration: const InputDecoration(labelText: 'Grupo', hintText: 'Relleno'),
                onChanged: (_) => setState(() {}),
              ),
              flex: 3,
            ),
            FieldCell(
              TextField(
                controller: g.qty,
                decoration: const InputDecoration(labelText: 'Lleva por unidad', hintText: '300'),
                onChanged: (_) => setState(() {}),
              ),
              flex: 2,
              half: true,
            ),
            FieldCell(
              DropdownButtonFormField<Unit>(
                isExpanded: true,
                initialValue: g.unit,
                decoration: const InputDecoration(labelText: 'Unidad'),
                items: [
                  for (final u in Unit.values)
                    DropdownMenuItem(
                      value: u,
                      child: Text(u == Unit.unidad ? 'und / receta' : u.symbol),
                    ),
                ],
                onChanged: (u) => setState(() => g.unit = u ?? g.unit),
              ),
              width: 110,
            ),
            FieldCell(
              Column(
                children: [
                  Switch(value: g.required, onChanged: (v) => setState(() => g.required = v)),
                  const Text('Obligatorio', style: TextStyle(fontSize: 11)),
                ],
              ),
              fit: true,
            ),
            FieldCell(
              IconButton(
                tooltip: 'Quitar grupo',
                onPressed: () => setState(() {
                  _groups.remove(g);
                  _removed.add(g);
                }),
                icon: const Icon(Icons.delete_outline, size: 20, color: KekiColors.red),
              ),
              fit: true,
            ),
          ]),
          const SizedBox(height: 8),
          for (final o in g.options)
            Padding(
              padding: const EdgeInsets.only(bottom: 6, left: 16),
              child: FieldRow([
                FieldCell(
                  TextField(
                    controller: o.name,
                    decoration: const InputDecoration(labelText: 'Opción', hintText: 'Arequipe'),
                    onChanged: (_) => setState(() {}),
                  ),
                  flex: 3,
                ),
                FieldCell(
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: refs.containsKey(o.ref) ? o.ref : null,
                    decoration: InputDecoration(
                      labelText: 'Sale de (receta o ingrediente)',
                      helperText: _optionCostText(group, o, store),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Nada (sin costo)')),
                      for (final e in refs.entries)
                        DropdownMenuItem<String?>(
                          value: e.key,
                          child: Text(e.value, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => o.ref = v),
                  ),
                  flex: 4,
                ),
                FieldCell(
                  TextField(
                    controller: o.extra,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Adicional',
                      prefixText: '+\$ ',
                      hintText: '0',
                    ),
                  ),
                  width: 120,
                ),
                FieldCell(
                  IconButton(
                    tooltip: 'Quitar opción',
                    onPressed: () => setState(() {
                      g.options.remove(o);
                      _removed.add(o);
                    }),
                    icon: const Icon(Icons.close, size: 18, color: KekiColors.text2),
                  ),
                  fit: true,
                ),
              ]),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => g.options.add(_OptionDraft())),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Opción'),
            ),
          ),
        ],
      ),
    );
  }

  /// «Costo $2.100 por unidad» de una opción, o el problema si no se puede.
  String? _optionCostText(OptionGroup g, _OptionDraft o, AppStore store) {
    if (o.ref == null) return null;
    if (g.qty <= 0) return 'Escribe cuánto lleva por unidad';
    final c = choiceCost(OrderChoice.of(g, o.build()), store.recipes, store.ingredients);
    return c == null ? 'No se puede calcular (revisa la unidad)' : 'Costo ${cop(c)} por unidad';
  }
}
