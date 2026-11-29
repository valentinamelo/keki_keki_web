// Productos: lo que se vende, con su receta, costo calculado, margen y
// precio sugerido.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../logic/costing.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Detalle del costo para un aviso: «Ingredientes $8.000 + …».
String costBreakdown(ProductCost c) => [
      'Ingredientes ${cop(c.ingredients)}',
      if (c.overhead > 0) 'Indirectos ${cop(c.overhead)}',
      if (c.extra > 0) 'Empaque y extras ${cop(c.extra)}',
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
          'ver el detalle).',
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
                recipe == null
                    ? 'Sin receta'
                    : '${recipe.name} · ${number(p.portions)} porc.',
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
            Expanded(
              flex: 2,
              child: Text(m == null ? '—' : '${(m * 100).round()} %',
                  style: TextStyle(color: _marginColor(m), fontWeight: FontWeight.w700)),
            ),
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
                    onPressed: () async {
                      final ok = await confirm(context,
                          title: '¿Borrar ${p.name}?',
                          message: 'Los pedidos que ya lo tienen no cambian. '
                              'Si solo dejas de venderlo, mejor desactívalo.');
                      if (ok && context.mounted) {
                        await StoreScope.read(context).deleteProduct(p.id);
                      }
                    },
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

/// Formulario de producto (nuevo si [product] es `null`).
Future<void> showProductForm(BuildContext context, {Product? product}) =>
    showDialog<void>(context: context, builder: (_) => _ProductForm(product: product));

class _ProductForm extends StatefulWidget {
  const _ProductForm({this.product});

  final Product? product;

  @override
  State<_ProductForm> createState() => _ProductFormState();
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

  @override
  void dispose() {
    for (final c in [_name, _category, _price, _portions, _extra, _minutes]) {
      c.dispose();
    }
    super.dispose();
  }

  Product _build() => Product(
        id: _p?.id ?? newId(),
        name: _name.text.trim(),
        price: int.tryParse(_price.text) ?? 0,
        category: _category.text.trim(),
        recipeId: _recipeId,
        portions: parseNumber(_portions.text) ?? 1,
        extraCost: int.tryParse(_extra.text) ?? 0,
        laborMinutes: parseNumber(_minutes.text) ?? 0,
        active: _active,
      );

  Future<bool> _save() async {
    if (!_formKey.currentState!.validate()) return false;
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
            Row(
              children: [
                Expanded(
                  child: Autocomplete<String>(
                    initialValue: TextEditingValue(text: _category.text),
                    optionsBuilder: (v) => categories.where(
                        (c) => c.toLowerCase().contains(v.text.toLowerCase())),
                    onSelected: (c) => _category.text = c,
                    fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextFormField(
                      controller: ctrl,
                      focusNode: focus,
                      decoration: const InputDecoration(
                          labelText: 'Categoría', hintText: 'Tortas, Cupcakes…'),
                      onChanged: (v) => _category.text = v,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _price,
                    inputFormatters: digits,
                    decoration: const InputDecoration(labelText: 'Precio de venta', prefixText: '\$ '),
                    validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0 ? 'Escribe el precio' : null,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String?>(
                    initialValue: store.recipes.containsKey(_recipeId) ? _recipeId : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Receta'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Sin receta')),
                      for (final r in store.recipeList)
                        DropdownMenuItem<String?>(
                            value: r.id, child: Text('${r.name} (rinde ${r.portions})')),
                    ],
                    onChanged: (id) => setState(() => _recipeId = id),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _portions,
                    enabled: _recipeId != null,
                    decoration: const InputDecoration(
                        labelText: 'Porciones que usa',
                        helperText: 'Torta de 20 pers. = 20'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _extra,
                    inputFormatters: digits,
                    decoration: const InputDecoration(
                        labelText: 'Costo extra',
                        prefixText: '\$ ',
                        helperText: 'Caja, base, topper'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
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
                  ? const Text('Elige una receta para calcular el costo y el margen.')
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
}
