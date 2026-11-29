// Cálculos de cocina: costo de recetas y productos, escalado por porciones e
// ingredientes que necesita un grupo de pedidos. Son funciones puras (sin
// interfaz ni almacenamiento) para poder probarlas.

import '../core/units.dart';
import '../models/models.dart';

/// Ingrediente de una receta ya escalada.
class ScaledItem {
  const ScaledItem(this.item, this.ingredient, this.qty);

  final RecipeItem item;

  /// `null` si el ingrediente fue borrado del inventario.
  final Ingredient? ingredient;

  /// Cantidad escalada, en la unidad de la receta ([item.unit]).
  final double qty;

  Unit get unit => item.unit;
  String get name => ingredient?.name ?? 'Ingrediente borrado';

  /// Cantidad en la unidad del inventario, o `null` si no se puede convertir.
  double? get inStockUnit => ingredient?.toStockUnit(qty, unit);

  /// Costo de esta cantidad, o `null` si no se puede calcular.
  double? get cost {
    final q = inStockUnit;
    return q == null ? null : q * ingredient!.costPerUnit;
  }
}

/// Factor para pasar de las porciones de la receta a [targetPortions].
double scaleFactor(Recipe recipe, double targetPortions) =>
    targetPortions / recipe.portions;

/// Ingredientes de [recipe] para [targetPortions] porciones.
List<ScaledItem> scaleRecipe(
  Recipe recipe,
  double targetPortions,
  Map<String, Ingredient> ingredients,
) {
  final f = scaleFactor(recipe, targetPortions);
  return [
    for (final i in recipe.items)
      ScaledItem(i, ingredients[i.ingredientId], i.qty * f),
  ];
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

/// Calcula el costo de [recipe] con los precios del inventario.
RecipeCost recipeCost(Recipe recipe, Map<String, Ingredient> ingredients) {
  var total = 0.0;
  final problems = <String>[];
  for (final s in scaleRecipe(recipe, recipe.portions.toDouble(), ingredients)) {
    final ing = s.ingredient;
    if (ing == null) {
      problems.add('Un ingrediente fue borrado del inventario');
    } else if (s.inStockUnit == null) {
      problems.add('${ing.name}: la receta usa ${s.unit.plural} y el '
          'inventario ${ing.unit.plural}. Agrega sus gramos por taza.');
    } else {
      if (ing.costPerUnit <= 0) problems.add('${ing.name} no tiene precio');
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
  });

  /// Ingredientes: las porciones que usa de su receta.
  final double ingredients;

  /// Gas, luz y demás: un porcentaje de [ingredients].
  final double overhead;

  /// Empaque, base, topper ([Product.extraCost]).
  final double extra;

  /// Mano de obra: minutos de trabajo × valor por hora.
  final double labor;

  double get total => ingredients + overhead + extra + labor;
}

/// Costo por partes de una unidad de [product], o `null` si no tiene receta.
ProductCost? productCostDetail(
  Product product,
  Map<String, Recipe> recipes,
  Map<String, Ingredient> ingredients, [
  CostSettings settings = CostSettings.none,
]) {
  final recipe = recipes[product.recipeId];
  if (recipe == null) return null;
  final base = recipeCost(recipe, ingredients).perPortion * product.portions;
  return ProductCost(
    ingredients: base,
    overhead: base * settings.overheadRate,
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
/// inventario) que necesitan [orders], según la receta de cada producto.
/// Los productos sin receta y las unidades que no se pueden convertir se
/// ignoran.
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
      if (product == null || recipe == null) continue;
      final portions = product.portions * line.qty;
      for (final s in scaleRecipe(recipe, portions, ingredients)) {
        final q = s.inStockUnit;
        if (q == null) continue;
        needs[s.item.ingredientId] = (needs[s.item.ingredientId] ?? 0) + q;
      }
    }
  }
  return needs;
}
