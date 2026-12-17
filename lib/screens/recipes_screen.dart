// Recetas: lista, editor y vista para escalar por porciones o por tamaño de
// molde, con conversión de unidades y costo calculado con el inventario.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../logic/costing.dart';
import '../models/models.dart';
import '../print/print_html.dart';
import '../web/browser.dart';
import '../widgets/common.dart';
import 'inventory_screen.dart';

class RecipesScreen extends StatefulWidget {
  const RecipesScreen({super.key});

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  String? _selected;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final q = _query.trim().toLowerCase();
    final list = store.recipeList
        .where((r) => q.isEmpty || r.name.toLowerCase().contains(q))
        .toList();
    final selected = store.recipes[_selected] ?? (list.isEmpty ? null : list.first);

    final listPane = Card(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search), hintText: 'Buscar receta'),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Sin recetas', style: TextStyle(color: KekiColors.text2)),
            ),
          for (final r in list)
            ListTile(
              selected: r.id == selected?.id,
              selectedTileColor: KekiColors.blueTint,
              onTap: () => isCompact(context)
                  ? showRecipePage(context, r.id)
                  : setState(() => _selected = r.id),
              title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                  '${r.portions} porciones · ${cop(store.costOf(r).total)}'),
              trailing: store.costOf(r).complete
                  ? null
                  : const Tooltip(
                      message: 'Costo incompleto',
                      child: Icon(Icons.warning_amber, color: KekiColors.amber, size: 18)),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );

    return PageBody(
      title: 'Recetas',
      subtitle: 'Escala por porciones o molde y conoce el costo de cada receta',
      actions: [
        FilledButton.icon(
          onPressed: () async {
            final r = await showRecipeForm(context);
            if (r != null) setState(() => _selected = r.id);
          },
          icon: const Icon(Icons.add),
          label: const Text('Nueva receta'),
        ),
      ],
      children: [
        if (store.recipes.isEmpty)
          Card(
            child: EmptyState(
              icon: Icons.menu_book_outlined,
              title: 'Aún no tienes recetas',
              message: 'Primero registra los ingredientes (con su precio) y '
                  'luego crea la receta.',
              action: FilledButton.icon(
                onPressed: () => showRecipeForm(context),
                icon: const Icon(Icons.add),
                label: const Text('Nueva receta'),
              ),
            ),
          )
        else
          LayoutBuilder(builder: (context, c) {
            final detail = selected == null
                ? const SizedBox()
                : RecipeView(
                    key: ValueKey(selected.id),
                    recipe: selected,
                    onOpenRecipe: (id) => setState(() => _selected = id),
                  );
            // En el celular, la lista; cada receta se abre en su propia página.
            if (isCompact(context)) return listPane;
            if (c.maxWidth < 900) {
              return Column(children: [listPane, const SizedBox(height: 16), detail]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 300, child: listPane),
                const SizedBox(width: 16),
                Expanded(child: detail),
              ],
            );
          }),
      ],
    );
  }
}

/// Abre una receta en una página aparte (celular).
Future<void> showRecipePage(BuildContext context, String recipeId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) {
        final r = StoreScope.of(context).recipes[recipeId];
        return Scaffold(
          appBar: AppBar(title: Text(r?.name ?? 'Receta')),
          body: r == null
              ? const Center(child: Text('Esta receta ya no existe.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
                  children: [
                    RecipeView(
                      key: ValueKey(r.id),
                      recipe: r,
                      onOpenRecipe: (id) => showRecipePage(context, id),
                    ),
                  ],
                ),
        );
      },
    ));

/// Receta con su calculadora de porciones, conversión y costo.
class RecipeView extends StatefulWidget {
  const RecipeView({super.key, required this.recipe, this.onOpenRecipe});

  final Recipe recipe;

  /// Abre otra receta (al tocar una receta usada dentro de esta).
  final void Function(String recipeId)? onOpenRecipe;

  @override
  State<RecipeView> createState() => _RecipeViewState();
}

class _RecipeViewState extends State<RecipeView> {
  late final _portions = TextEditingController(text: '${widget.recipe.portions}');
  final _fromMold = TextEditingController();
  final _toMold = TextEditingController();

  /// Cómo mostrar las cantidades.
  _Display _display = _Display.receta;

  @override
  void dispose() {
    _portions.dispose();
    _fromMold.dispose();
    _toMold.dispose();
    super.dispose();
  }

  double get _target {
    final v = parseNumber(_portions.text);
    return v == null || v <= 0 ? widget.recipe.portions.toDouble() : v;
  }

  void _setTarget(double v) =>
      setState(() => _portions.text = number(v, decimals: 1));

  /// Molde redondo: la cantidad cambia con el área (diámetro al cuadrado).
  void _applyMold() {
    final a = parseNumber(_fromMold.text);
    final b = parseNumber(_toMold.text);
    if (a == null || b == null || a <= 0 || b <= 0) {
      showSnack(context, 'Escribe el diámetro de los dos moldes en cm');
      return;
    }
    _setTarget(widget.recipe.portions * math.pow(b / a, 2).toDouble());
  }

  String _qtyText(ScaledItem s) {
    if (s.isRecipe) {
      // En gramos: las recetas completas se pasan a lo que rinden.
      final sub = s.recipe;
      if (_display == _Display.peso &&
          s.unit == Unit.unidad &&
          sub != null &&
          sub.yieldQty > 0) {
        return friendlyQty(s.qty * sub.yieldQty, sub.yieldUnit);
      }
      return s.qtyText;
    }
    final ing = s.ingredient;
    switch (_display) {
      case _Display.receta:
        return friendlyQty(s.qty, s.unit);
      case _Display.peso:
        if (s.unit.dimension == Dimension.unidades || ing == null) {
          return friendlyQty(s.qty, s.unit);
        }
        final g = ing.convertQty(s.qty, s.unit, Unit.g);
        final ml = ing.convertQty(s.qty, s.unit, Unit.ml);
        if (s.unit.dimension == Dimension.volumen && g != null) return friendlyQty(g, Unit.g);
        if (s.unit.dimension == Dimension.volumen && ml != null) return friendlyQty(ml, Unit.ml);
        return friendlyQty(s.qty, s.unit);
      case _Display.inventario:
        final q = s.inStockUnit;
        return q == null ? '—' : friendlyQty(q, ing!.unit);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final r = store.recipes[widget.recipe.id] ?? widget.recipe;
    final scaled = store.scaled(r, _target);
    final cost = store.costOf(r);
    final factor = scaleFactor(r, _target);
    final scaledCost = cost.total * factor;
    final products = store.productsUsing(r.id);
    final parents = store.recipesUsingRecipe(r.id);
    final carriedBy = store.productsWithComponent(r.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: r.name,
          trailing: Wrap(
            spacing: 4,
            children: [
              IconButton(
                tooltip: 'Imprimir',
                onPressed: () {
                  if (!printHtml(recipeHtml(r, _target, store))) {
                    showSnack(context, 'Permite ventanas emergentes para imprimir.');
                  }
                },
                icon: const Icon(Icons.print_outlined),
              ),
              IconButton(
                tooltip: 'Duplicar',
                onPressed: () async {
                  final copy = Recipe.fromMap({
                    ...r.toMap(),
                    'id': newId(),
                    'nombre': '${r.name} (copia)',
                  });
                  await StoreScope.read(context).saveRecipe(copy);
                  if (context.mounted) showSnack(context, 'Receta duplicada');
                },
                icon: const Icon(Icons.copy_outlined),
              ),
              IconButton(
                tooltip: 'Editar',
                onPressed: () => showRecipeForm(context, recipe: r),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Borrar',
                onPressed: () async {
                  final ok = await confirm(context,
                      title: '¿Borrar «${r.name}»?',
                      message: [
                        if (products.isNotEmpty)
                          'La usan ${products.length} producto(s), que quedarán sin receta.',
                        if (parents.isNotEmpty)
                          'Está dentro de ${parents.map((p) => p.name).join(', ')}: '
                              'esas recetas quedarán incompletas.',
                        if (products.isEmpty && parents.isEmpty)
                          'Esta acción no se puede deshacer.',
                      ].join(' '));
                  if (ok && context.mounted) await StoreScope.read(context).deleteRecipe(r.id);
                },
                icon: const Icon(Icons.delete_outline, color: KekiColors.red),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Rinde ${r.portions} porciones'
                '${r.yieldQty > 0 ? ' · ${friendlyQty(r.yieldQty, r.yieldUnit)}' : ''}'
                '${r.yieldNote.isNotEmpty ? ' · ${r.yieldNote}' : ''}',
                style: const TextStyle(color: KekiColors.text2),
              ),
              if (products.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('La usan: ${products.map((p) => p.name).join(', ')}',
                      style: const TextStyle(fontSize: 12.5, color: KekiColors.text2)),
                ),
              if (parents.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Va dentro de: ${parents.map((p) => p.name).join(', ')}',
                      style: const TextStyle(fontSize: 12.5, color: KekiColors.text2)),
                ),
              if (carriedBy.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('La llevan: ${carriedBy.map((p) => p.name).join(', ')}',
                      style: const TextStyle(fontSize: 12.5, color: KekiColors.text2)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Calcular para',
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 140,
                child: TextField(
                  controller: _portions,
                  decoration: const InputDecoration(labelText: 'Porciones'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              for (final (label, f) in [('×½', 0.5), ('×2', 2.0), ('×3', 3.0)])
                OutlinedButton(
                  onPressed: () => _setTarget(r.portions * f),
                  child: Text(label),
                ),
              TextButton(
                onPressed: () => _setTarget(r.portions.toDouble()),
                child: const Text('Original'),
              ),
              const SizedBox(width: 12),
              const Text('Molde redondo de'),
              SizedBox(
                width: 72,
                child: TextField(
                  controller: _fromMold,
                  decoration: const InputDecoration(suffixText: 'cm'),
                ),
              ),
              const Text('a'),
              SizedBox(
                width: 72,
                child: TextField(
                  controller: _toMold,
                  decoration: const InputDecoration(suffixText: 'cm'),
                ),
              ),
              OutlinedButton(onPressed: _applyMold, child: const Text('Aplicar')),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Ingredientes para ${number(_target, decimals: 1)} porciones'
              '${factor != 1 ? ' (×${number(factor)})' : ''}',
          trailing: SegmentedButton<_Display>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _Display.receta, label: Text('Como en la receta')),
              ButtonSegment(value: _Display.peso, label: Text('En gramos')),
              ButtonSegment(value: _Display.inventario, label: Text('Unidad de inventario')),
            ],
            selected: {_display},
            onSelectionChanged: (s) => setState(() => _display = s.first),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const TableHeader(['Ingrediente', 'Cantidad', 'Costo'], flex: [4, 3, 2]),
              for (final s in scaled)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: KekiColors.border))),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: s.isRecipe && s.recipe != null && widget.onOpenRecipe != null
                            ? InkWell(
                                onTap: () => widget.onOpenRecipe!(s.recipe!.id),
                                child: Row(
                                  children: [
                                    const Icon(Icons.menu_book_outlined,
                                        size: 16, color: KekiColors.blueDeep),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(s.name,
                                          style: const TextStyle(
                                              color: KekiColors.blueDeep,
                                              decoration: TextDecoration.underline)),
                                    ),
                                  ],
                                ),
                              )
                            : Text(s.name),
                      ),
                      Expanded(
                          flex: 3,
                          child: Text(_qtyText(s),
                              style: const TextStyle(fontWeight: FontWeight.w600))),
                      Expanded(
                        flex: 2,
                        child: Text(s.cost == null ? '—' : cop(s.cost!),
                            style: TextStyle(
                                color: s.cost == null ? KekiColors.amber : KekiColors.text)),
                      ),
                    ],
                  ),
                ),
              const Divider(height: 20),
              Wrap(
                spacing: 24,
                runSpacing: 6,
                children: [
                  Text('Costo: ${cop(scaledCost)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('Por porción: ${cop(cost.perPortion)}'),
                ],
              ),
              for (final p in cost.problems.toSet())
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('⚠ $p',
                      style: const TextStyle(fontSize: 12.5, color: KekiColors.amber)),
                ),
            ],
          ),
        ),
        if (r.steps.isNotEmpty || r.notes.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionCard(
            title: 'Preparación',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (r.steps.isNotEmpty) Text(r.steps, style: const TextStyle(height: 1.5)),
                if (r.notes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('Notas: ${r.notes}',
                        style: const TextStyle(color: KekiColors.text2)),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

enum _Display { receta, peso, inventario }

// ---------------------------------------------------------------------------
// Editor
// ---------------------------------------------------------------------------

/// Abre el editor de recetas; devuelve la receta guardada.
Future<Recipe?> showRecipeForm(BuildContext context, {Recipe? recipe}) =>
    showDialog<Recipe>(context: context, builder: (_) => _RecipeForm(recipe: recipe));

/// Línea editable: [ref] es `i:id` para un ingrediente o `r:id` para
/// una receta usada dentro.
class _ItemDraft {
  _ItemDraft({this.ref, double qty = 0, this.unit = Unit.g})
      : qty = TextEditingController(text: qty == 0 ? '' : number(qty, decimals: 3));

  factory _ItemDraft.of(RecipeItem i) => _ItemDraft(
      ref: i.isRecipe ? 'r:${i.recipeId}' : 'i:${i.ingredientId}', qty: i.qty, unit: i.unit);

  String? ref;
  final TextEditingController qty;
  Unit unit;

  bool get isRecipe => ref?.startsWith('r:') ?? false;
  String? get id => ref?.substring(2);
}

class _RecipeForm extends StatefulWidget {
  const _RecipeForm({this.recipe});

  final Recipe? recipe;

  @override
  State<_RecipeForm> createState() => _RecipeFormState();
}

class _RecipeFormState extends State<_RecipeForm> {
  final _formKey = GlobalKey<FormState>();
  late final Recipe? _r = widget.recipe;
  late final _name = TextEditingController(text: _r?.name);
  late final _portions = TextEditingController(text: '${_r?.portions ?? 12}');
  late final _yield = TextEditingController(text: _r?.yieldNote);
  late final _yieldQty = TextEditingController(
      text: _r == null || _r.yieldQty == 0 ? '' : number(_r.yieldQty, decimals: 3));
  late Unit _yieldUnit = _r?.yieldUnit ?? Unit.g;
  late final _steps = TextEditingController(text: _r?.steps);
  late final _notes = TextEditingController(text: _r?.notes);
  late final List<_ItemDraft> _items = [
    for (final i in widget.recipe?.items ?? const <RecipeItem>[]) _ItemDraft.of(i),
    if ((widget.recipe?.items ?? const []).isEmpty) _ItemDraft(),
  ];

  @override
  void dispose() {
    for (final c in [_name, _portions, _yield, _yieldQty, _steps, _notes]) {
      c.dispose();
    }
    for (final i in _items) {
      i.qty.dispose();
    }
    super.dispose();
  }

  Future<bool> _save() async {
    if (!_formKey.currentState!.validate()) return false;
    final items = [
      for (final i in _items)
        if (i.id != null && (parseNumber(i.qty.text) ?? 0) > 0)
          RecipeItem(
              ingredientId: i.isRecipe ? '' : i.id!,
              recipeId: i.isRecipe ? i.id : null,
              qty: parseNumber(i.qty.text)!,
              unit: i.unit),
    ];
    final recipe = Recipe(
      id: _r?.id ?? newId(),
      name: _name.text.trim(),
      portions: int.parse(_portions.text.trim()),
      yieldNote: _yield.text.trim(),
      yieldQty: parseNumber(_yieldQty.text) ?? 0,
      yieldUnit: _yieldUnit,
      items: items,
      steps: _steps.text.trim(),
      notes: _notes.text.trim(),
    );
    await StoreScope.read(context).saveRecipe(recipe);
    if (mounted) Navigator.pop(context, recipe);
    return false; // Ya se cerró con el resultado.
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final ingredients = store.ingredientList;
    // Los que se llaman igual que otro van con lo que los distingue.
    final labels = store.ingredientLabels();
    final selfId = _r?.id;
    // Recetas que se pueden usar dentro: ni esta ni las que ya la contienen.
    final usable = [
      for (final r in store.recipeList)
        if (r.id != selfId && (selfId == null || !recipeContains(r, selfId, store.recipes))) r,
    ];
    final refs = {
      for (final i in ingredients) 'i:${i.id}',
      for (final r in usable) 'r:${r.id}',
    };
    return FormDialog(
      title: _r == null ? 'Nueva receta' : 'Editar receta',
      width: 720,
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
                  autofocus: _r == null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el nombre' : null,
                ),
                flex: 3,
              ),
              FieldCell(
                TextFormField(
                  controller: _portions,
                  decoration: const InputDecoration(labelText: 'Rinde (porciones)'),
                  validator: (v) =>
                      (int.tryParse(v?.trim() ?? '') ?? 0) <= 0 ? 'Número entero' : null,
                ),
                width: 120,
                half: true,
              ),
              FieldCell(
                TextFormField(
                  controller: _yield,
                  decoration: const InputDecoration(
                    labelText: 'Rendimiento (opcional)',
                    hintText: 'Molde de 22 cm',
                  ),
                ),
                flex: 2,
                half: true,
              ),
            ], crossAxisAlignment: CrossAxisAlignment.center),
            const SizedBox(height: 12),
            FieldRow([
              FieldCell(
                TextFormField(
                  controller: _yieldQty,
                  decoration: const InputDecoration(labelText: 'Rinde en peso/volumen'),
                ),
                width: 160,
              ),
              FieldCell(
                DropdownButtonFormField<Unit>(
                  isExpanded: true,
                  initialValue: _yieldUnit,
                  decoration: const InputDecoration(labelText: 'Unidad'),
                  items: [
                    for (final u in Unit.values)
                      if (u.dimension == Dimension.masa || u.dimension == Dimension.volumen)
                        DropdownMenuItem(value: u, child: Text(u.symbol)),
                  ],
                  onChanged: (u) => setState(() => _yieldUnit = u ?? _yieldUnit),
                ),
                width: 100,
              ),
              FieldCell(
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Opcional. Ej.: el chantilly rinde 250 g. Sirve para usar esta '
                    'receta dentro de otras en gramos (si no, se usa en recetas completas).',
                    style: TextStyle(fontSize: 12, color: KekiColors.text2),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Text('Ingredientes y recetas que lleva',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                TextButton.icon(
                  onPressed: () => showIngredientForm(context),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Crear ingrediente'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < _items.length; i++)
              Padding(
                key: ObjectKey(_items[i]),
                padding: const EdgeInsets.only(bottom: 8),
                child: FieldRow([
                  FieldCell(
                    DropdownButtonFormField<String>(
                      initialValue: refs.contains(_items[i].ref) ? _items[i].ref : null,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Ingrediente o receta'),
                      items: [
                        for (final ing in ingredients)
                          DropdownMenuItem(
                              value: 'i:${ing.id}',
                              child: Text(labels[ing.id]!, overflow: TextOverflow.ellipsis)),
                        if (usable.isNotEmpty)
                          const DropdownMenuItem(
                            enabled: false,
                            value: '_recetas',
                            child: Text(
                              '— Recetas —',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: KekiColors.text2,
                              ),
                            ),
                          ),
                        for (final r in usable)
                          DropdownMenuItem(
                            value: 'r:${r.id}',
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.menu_book_outlined,
                                  size: 16,
                                  color: KekiColors.blueDeep,
                                ),
                                const SizedBox(width: 6),
                                Flexible(child: Text(r.name, overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (ref) => setState(() {
                        _items[i].ref = ref;
                        if (_items[i].isRecipe) {
                          // Por defecto, en lo que rinde o en recetas completas.
                          final sub = store.recipes[_items[i].id];
                          _items[i].unit = sub != null && sub.yieldQty > 0
                              ? sub.yieldUnit
                              : Unit.unidad;
                          return;
                        }
                        final ing = store.ingredients[_items[i].id];
                        // Por defecto, la misma familia de unidad del inventario.
                        if (ing != null && ing.toStockUnit(1, _items[i].unit) == null) {
                          _items[i].unit = ing.unit == Unit.kg
                              ? Unit.g
                              : ing.unit == Unit.l
                              ? Unit.ml
                              : ing.unit;
                        }
                      }),
                    ),
                    flex: 4,
                  ),
                  FieldCell(
                    TextFormField(
                      controller: _items[i].qty,
                      decoration: const InputDecoration(labelText: 'Cantidad'),
                    ),
                    width: 100,
                  ),
                  FieldCell(
                    DropdownButtonFormField<Unit>(
                      // Se redibuja al elegir una receta (cambia la unidad).
                      key: ValueKey('${_items[i].ref}-${_items[i].unit}'),
                      isExpanded: true,
                      initialValue: _items[i].unit,
                      decoration: const InputDecoration(labelText: 'Unidad'),
                      items: [
                        for (final u in Unit.values)
                          DropdownMenuItem(
                            value: u,
                            child: Text(
                              _items[i].isRecipe && u == Unit.unidad ? 'receta' : u.symbol,
                            ),
                          ),
                      ],
                      onChanged: (u) => setState(() => _items[i].unit = u ?? Unit.g),
                    ),
                    width: 120,
                  ),
                  FieldCell(
                    Builder(
                      builder: (context) {
                        if (_items[i].isRecipe) {
                          final sub = store.recipes[_items[i].id];
                          if (sub == null || recipeBatches(sub, 1, _items[i].unit) != null) {
                            return const SizedBox();
                          }
                          return Tooltip(
                            message:
                                '«${sub.name}» no dice cuánto rinde en '
                                '${_items[i].unit.plural}. Escríbelo en esa receta, '
                                'o usa la unidad «receta».',
                            child: const Padding(
                              padding: EdgeInsets.only(top: 10),
                              child: Icon(Icons.warning_amber, color: KekiColors.amber),
                            ),
                          );
                        }
                        final ing = store.ingredients[_items[i].id];
                        if (ing == null || ing.toStockUnit(1, _items[i].unit) != null) {
                          return const SizedBox();
                        }
                        return Tooltip(
                          message:
                              'No se puede pasar ${_items[i].unit.plural} a '
                              '${ing.unit.plural}. Agrega «gramos por taza» a '
                              '${ing.name} en Ingredientes.',
                          child: const Padding(
                            padding: EdgeInsets.only(top: 10),
                            child: Icon(Icons.warning_amber, color: KekiColors.amber),
                          ),
                        );
                      },
                    ),
                    width: 40,
                  ),
                  FieldCell(
                    IconButton(
                      tooltip: 'Quitar',
                      onPressed: () => setState(() => _items.removeAt(i).qty.dispose()),
                      icon: const Icon(Icons.close),
                    ),
                    fit: true,
                  ),
                ]),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _items.add(_ItemDraft())),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Agregar ingrediente o receta'),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _steps,
              maxLines: 6,
              decoration: const InputDecoration(
                  labelText: 'Preparación (opcional)', alignLabelWithHint: true),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _notes,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Notas (opcional)'),
            ),
          ],
        ),
      ),
    );
  }
}
