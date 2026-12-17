// Cálculos de cocina: costo de recetas y productos, escalado por porciones e
// ingredientes que necesita un grupo de pedidos. Son funciones puras (sin
// interfaz ni almacenamiento) para poder probarlas.

import '../core/format.dart';
import '../core/units.dart';
import '../models/models.dart';

/// Línea de una receta ya escalada: un ingrediente o una receta usada
/// dentro de otra.
class ScaledItem {
  const ScaledItem(this.item, this.ingredient, this.qty,
      {this.recipe, this.batches, this.recipeTotal});

  final RecipeItem item;

  /// `null` si el ingrediente fue borrado del inventario (o si es receta).
  final Ingredient? ingredient;

  /// Receta usada dentro de esta (`null` si fue borrada o si es ingrediente).
  final Recipe? recipe;

  /// Cuántas veces la receta usada ([recipe]) completa, o `null` si no se
  /// puede saber (está en gramos y no dice cuánto rinde).
  final double? batches;

  /// Costo de una receta completa de [recipe].
  final double? recipeTotal;

  /// Cantidad escalada, en la unidad de la receta ([item.unit]).
  final double qty;

  Unit get unit => item.unit;
  bool get isRecipe => item.isRecipe;
  String get name => isRecipe
      ? recipe?.name ?? 'Receta borrada'
      : ingredient?.name ?? 'Ingrediente borrado';

  /// Cantidad en la unidad del inventario, o `null` si no se puede convertir
  /// (o si es una receta: no está en el inventario).
  double? get inStockUnit => isRecipe ? null : ingredient?.toStockUnit(qty, unit);

  /// Costo de esta cantidad, o `null` si no se puede calcular.
  double? get cost {
    if (isRecipe) {
      return batches == null || recipeTotal == null ? null : batches! * recipeTotal!;
    }
    final q = inStockUnit;
    return q == null ? null : q * ingredient!.unitCost;
  }

  /// Cantidad para mostrar: «1,5 recetas» o «250 g».
  String get qtyText => qtyLabel(item, qty);
}

/// «1 receta», «2,5 recetas» para recetas en unidades; si no, «250 g».
String qtyLabel(RecipeItem item, double qty) =>
    item.isRecipe && item.unit == Unit.unidad
        ? '${number(qty)} receta${qty == 1 ? '' : 's'}'
        : friendlyQty(qty, item.unit);

/// Cuántas recetas completas de [sub] son [qty] [unit]: en `unidad` son
/// recetas; en peso o volumen se divide por lo que rinde. `null` si [sub]
/// no dice cuánto rinde en una unidad compatible.
double? recipeBatches(Recipe sub, double qty, Unit unit) {
  if (unit == Unit.unidad) return qty;
  if (sub.yieldQty <= 0 || !canConvert(unit, sub.yieldUnit)) return null;
  return convert(qty, unit, sub.yieldUnit) / sub.yieldQty;
}

/// `true` si [recipe] usa, directamente o a través de otras, la receta
/// [targetId] (sirve para no meter una receta dentro de sí misma).
bool recipeContains(Recipe recipe, String targetId, Map<String, Recipe> recipes,
    [Set<String>? seen]) {
  final visited = seen ?? <String>{};
  if (!visited.add(recipe.id)) return false;
  for (final i in recipe.items) {
    if (!i.isRecipe) continue;
    if (i.recipeId == targetId) return true;
    final sub = recipes[i.recipeId];
    if (sub != null && recipeContains(sub, targetId, recipes, visited)) return true;
  }
  return false;
}

/// Factor para pasar de las porciones de la receta a [targetPortions].
double scaleFactor(Recipe recipe, double targetPortions) =>
    targetPortions / recipe.portions;

/// Ingredientes (y recetas usadas) de [recipe] para [targetPortions]
/// porciones. [recipes] hace falta para costear las recetas usadas.
List<ScaledItem> scaleRecipe(
  Recipe recipe,
  double targetPortions,
  Map<String, Ingredient> ingredients, [
  Map<String, Recipe> recipes = const {},
]) =>
    _scale(recipe, targetPortions, ingredients, recipes, {recipe.id});

List<ScaledItem> _scale(Recipe recipe, double targetPortions,
    Map<String, Ingredient> ingredients, Map<String, Recipe> recipes, Set<String> path) {
  final f = scaleFactor(recipe, targetPortions);
  return [
    for (final i in recipe.items)
      if (i.isRecipe)
        _scaledRecipe(i, i.qty * f, ingredients, recipes, path)
      else
        ScaledItem(i, ingredients[i.ingredientId], i.qty * f),
  ];
}

ScaledItem _scaledRecipe(RecipeItem i, double qty, Map<String, Ingredient> ingredients,
    Map<String, Recipe> recipes, Set<String> path) {
  final sub = recipes[i.recipeId];
  // Una receta que se usa a sí misma no se costea (evita un ciclo infinito).
  if (sub == null || path.contains(sub.id)) return ScaledItem(i, null, qty, recipe: sub);
  final total = _cost(sub, ingredients, recipes, {...path, sub.id}).total;
  return ScaledItem(i, null, qty,
      recipe: sub, batches: recipeBatches(sub, qty, i.unit), recipeTotal: total);
}

/// Costo de una receta y lo que no se pudo calcular.
class RecipeCost {
  const RecipeCost(this.total, this.portions, this.problems);

  /// Costo de la receta completa (las porciones originales).
  final double total;
  final int portions;

  /// Ingredientes sin precio o con unidades que no se pueden convertir.
  final List<String> problems;

  double get perPortion => total / portions;
  bool get complete => problems.isEmpty;
}

/// Calcula el costo de [recipe] con los precios del inventario, incluidas
/// las recetas que usa (por eso necesita [recipes]).
RecipeCost recipeCost(Recipe recipe, Map<String, Ingredient> ingredients,
        [Map<String, Recipe> recipes = const {}]) =>
    _cost(recipe, ingredients, recipes, {recipe.id});

RecipeCost _cost(Recipe recipe, Map<String, Ingredient> ingredients,
    Map<String, Recipe> recipes, Set<String> path) {
  var total = 0.0;
  final problems = <String>[];
  for (final s in _scale(recipe, recipe.portions.toDouble(), ingredients, recipes, path)) {
    if (s.isRecipe) {
      final sub = s.recipe;
      if (sub == null) {
        problems.add('Una receta usada fue borrada');
      } else if (s.recipeTotal == null) {
        problems.add('${sub.name} se usa a sí misma');
      } else if (s.batches == null) {
        problems.add('${sub.name}: escribe cuánto rinde (en ${s.unit.plural}) '
            'para poder usarla así, o úsala en recetas completas.');
      } else {
        total += s.cost!;
        for (final p in _cost(sub, ingredients, recipes, {...path, sub.id}).problems) {
          problems.add('En ${sub.name}: $p');
        }
      }
      continue;
    }
    final ing = s.ingredient;
    if (ing == null) {
      problems.add('Un ingrediente fue borrado del inventario');
    } else if (s.inStockUnit == null) {
      problems.add('${ing.name}: la receta usa ${s.unit.plural} y el '
          'inventario ${ing.unit.plural}. Agrega sus gramos por taza.');
    } else {
      if (ing.unitCost <= 0) problems.add('${ing.name} no tiene precio');
      total += s.cost ?? 0;
    }
  }
  return RecipeCost(total, recipe.portions, problems);
}

/// Lo que cuesta producir, además de los ingredientes: el tiempo de trabajo
/// y los costos indirectos (gas, luz, agua, desgaste del horno…).
class CostSettings {
  const CostSettings({this.hourlyRate = 0, this.overheadRate = 0});

  /// Valor de una hora de trabajo, en pesos.
  final int hourlyRate;

  /// Indirectos como fracción del costo de ingredientes (0,1 = 10 %).
  final double overheadRate;

  static const none = CostSettings();
}

/// Costo de una unidad de un producto, por partes.
class ProductCost {
  const ProductCost({
    required this.ingredients,
    required this.overhead,
    required this.extra,
    required this.labor,
    this.fixed = 0,
  });

  /// Ingredientes: las porciones que usa de su receta.
  final double ingredients;

  /// Gas, luz y demás: un porcentaje de lo que se cocina (la receta y las
  /// recetas que lleva además; no la caja ni la base).
  final double overhead;

  /// Lo que lleva además en cantidad fija ([Product.components]): caja,
  /// base, chantilly…
  final double fixed;

  /// Otros costos sin inventario: topper, cinta… ([Product.extraCost]).
  final double extra;

  /// Mano de obra: minutos de trabajo × valor por hora.
  final double labor;

  double get total => ingredients + overhead + fixed + extra + labor;
}

/// Costo de una cantidad fija de una receta ([recipeId]: en `unidad` son
/// recetas completas; en peso o volumen, según lo que rinde) o de un
/// ingrediente ([ingredientId]). `null` si no se puede calcular.
double? fixedItemCost({
  String? recipeId,
  String? ingredientId,
  required double qty,
  required Unit unit,
  required Map<String, Recipe> recipes,
  required Map<String, Ingredient> ingredients,
}) {
  if (recipeId != null) {
    final sub = recipes[recipeId];
    final batches = sub == null ? null : recipeBatches(sub, qty, unit);
    if (batches == null) return null;
    return batches * recipeCost(sub!, ingredients, recipes).total;
  }
  final ing = ingredients[ingredientId];
  final q = ing?.toStockUnit(qty, unit);
  return q == null ? null : q * ing!.unitCost;
}

/// Costo de una línea de «lleva además» de un producto.
double? componentCost(
  RecipeItem c,
  Map<String, Recipe> recipes,
  Map<String, Ingredient> ingredients,
) =>
    fixedItemCost(
      recipeId: c.recipeId,
      ingredientId: c.isRecipe ? null : c.ingredientId,
      qty: c.qty,
      unit: c.unit,
      recipes: recipes,
      ingredients: ingredients,
    );

/// Costo por partes de una unidad de [product], o `null` si no tiene ni
/// receta ni nada en «lleva además».
ProductCost? productCostDetail(
  Product product,
  Map<String, Recipe> recipes,
  Map<String, Ingredient> ingredients, [
  CostSettings settings = CostSettings.none,
]) {
  final recipe = recipes[product.recipeId];
  if (recipe == null && product.components.isEmpty) return null;
  final base = recipe == null
      ? 0.0
      : recipeCost(recipe, ingredients, recipes).perPortion * product.portions;
  var fixed = 0.0;
  var cooked = 0.0;
  for (final c in product.components) {
    final cost = componentCost(c, recipes, ingredients) ?? 0;
    fixed += cost;
    if (c.isRecipe) cooked += cost;
  }
  return ProductCost(
    ingredients: base,
    overhead: (base + cooked) * settings.overheadRate,
    fixed: fixed,
    extra: product.extraCost.toDouble(),
    labor: product.laborMinutes / 60 * settings.hourlyRate,
  );
}

/// Costo total de una unidad de [product] (ver [productCostDetail]), o
/// `null` si no tiene receta.
double? productCost(
  Product product,
  Map<String, Recipe> recipes,
  Map<String, Ingredient> ingredients, [
  CostSettings settings = CostSettings.none,
]) =>
    productCostDetail(product, recipes, ingredients, settings)?.total;

/// Costo de la opción [c] para una unidad del producto: su receta o su
/// ingrediente en la cantidad del grupo. 0 si la opción no tiene ni receta
/// ni ingrediente; `null` si no se puede calcular (receta borrada, receta en
/// gramos sin rendimiento, unidades que no se convierten).
double? choiceCost(
  OrderChoice c,
  Map<String, Recipe> recipes,
  Map<String, Ingredient> ingredients,
) {
  if (c.recipeId == null && c.ingredientId == null) return 0;
  return fixedItemCost(
    recipeId: c.recipeId,
    ingredientId: c.ingredientId,
    qty: c.qty,
    unit: c.unit,
    recipes: recipes,
    ingredients: ingredients,
  );
}

/// Costo de una unidad de [line]: el del producto más las opciones
/// escogidas (a las que también se les suman los indirectos). `null` si el
/// producto no existe o no tiene receta.
double? lineUnitCost(
  OrderItem line,
  Map<String, Product> products,
  Map<String, Recipe> recipes,
  Map<String, Ingredient> ingredients, [
  CostSettings settings = CostSettings.none,
]) {
  final product = products[line.productId];
  if (product == null) return null;
  final base = productCost(product, recipes, ingredients, settings);
  if (base == null) return null;
  var extra = 0.0;
  for (final c in line.choices) {
    extra += choiceCost(c, recipes, ingredients) ?? 0;
  }
  return base + extra * (1 + settings.overheadRate);
}

/// Margen de ganancia sobre el precio (0,35 = 35 %), o `null` sin costo.
double? margin(int price, double? cost) =>
    cost == null || price <= 0 ? null : (price - cost) / price;

/// Precio sugerido para obtener [targetMargin] (0,6 = 60 %) sobre [cost],
/// redondeado a los $500 de arriba.
int suggestedPrice(double cost, double targetMargin) {
  final raw = cost / (1 - targetMargin);
  return ((raw / 500).ceil() * 500);
}

/// Cantidad total de cada ingrediente (id → cantidad en la unidad del
/// inventario) que necesitan [orders], según la receta de cada producto,
/// incluidos los ingredientes de las recetas usadas dentro (el chantilly de
/// una torta). Los productos sin receta y las unidades que no se pueden
/// convertir se ignoran.
Map<String, double> ingredientNeeds(
  Iterable<Order> orders,
  Map<String, Product> products,
  Map<String, Recipe> recipes,
  Map<String, Ingredient> ingredients,
) {
  final needs = <String, double>{};
  for (final order in orders) {
    for (final line in order.items) {
      final product = products[line.productId];
      final recipe = recipes[product?.recipeId];
      if (product != null && recipe != null) {
        final factor = scaleFactor(recipe, product.portions * line.qty);
        _addNeeds(recipe, factor, recipes, ingredients, needs, {});
      }
      // Lo que lleva además en cantidad fija: caja, base, chantilly…
      for (final c in product?.components ?? const <RecipeItem>[]) {
        _addFixed(c.recipeId, c.isRecipe ? null : c.ingredientId, c.qty * line.qty, c.unit,
            recipes, ingredients, needs);
      }
      // El relleno, la cubierta… que se escogieron en el pedido.
      for (final c in line.choices) {
        _addFixed(c.recipeId, c.ingredientId, c.qty * line.qty, c.unit, recipes, ingredients, needs);
      }
    }
  }
  return needs;
}

/// Suma a [needs] una cantidad fija de una receta o de un ingrediente.
void _addFixed(String? recipeId, String? ingredientId, double qty, Unit unit,
    Map<String, Recipe> recipes, Map<String, Ingredient> ingredients, Map<String, double> needs) {
  if (recipeId != null) {
    final sub = recipes[recipeId];
    final batches = sub == null ? null : recipeBatches(sub, qty, unit);
    if (batches != null) _addNeeds(sub!, batches, recipes, ingredients, needs, {});
  } else if (ingredientId != null && ingredientId.isNotEmpty) {
    final q = ingredients[ingredientId]?.toStockUnit(qty, unit);
    if (q != null) needs[ingredientId] = (needs[ingredientId] ?? 0) + q;
  }
}

/// Suma a [needs] los ingredientes de [recipe] multiplicada por [factor].
void _addNeeds(Recipe recipe, double factor, Map<String, Recipe> recipes,
    Map<String, Ingredient> ingredients, Map<String, double> needs, Set<String> path) {
  if (!path.add(recipe.id)) return;
  for (final i in recipe.items) {
    final qty = i.qty * factor;
    if (i.isRecipe) {
      final sub = recipes[i.recipeId];
      final batches = sub == null ? null : recipeBatches(sub, qty, i.unit);
      if (sub != null && batches != null) {
        _addNeeds(sub, batches, recipes, ingredients, needs, path);
      }
      continue;
    }
    final q = ingredients[i.ingredientId]?.toStockUnit(qty, i.unit);
    if (q == null) continue;
    needs[i.ingredientId] = (needs[i.ingredientId] ?? 0) + q;
  }
  path.remove(recipe.id);
}
