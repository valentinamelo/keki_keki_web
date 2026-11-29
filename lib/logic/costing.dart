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

/// Costo de una unidad de [product]: las porciones que usa de su receta más
/// el costo extra (empaque…). `null` si no tiene receta.
double? productCost(
  Product product,
  Map<String, Recipe> recipes,
  Map<String, Ingredient> ingredients,
) {
  final recipe = recipes[product.recipeId];
  if (recipe == null) return null;
  final cost = recipeCost(recipe, ingredients);
  return cost.perPortion * product.portions + product.extraCost;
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
