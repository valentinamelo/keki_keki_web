// Pruebas de las opciones de producto (relleno, cubierta…): costo,
// inventario y cómo se guardan en el pedido.

import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/core/units.dart';
import 'package:keki_admin_web/logic/costing.dart';
import 'package:keki_admin_web/models/models.dart';

void main() {
  const crema = Ingredient(id: 'c', name: 'Crema', unit: Unit.ml, costPerUnit: 20);
  const chips = Ingredient(id: 'ch', name: 'Chocolate', unit: Unit.g, costPerUnit: 40);
  const arequipe = Ingredient(id: 'a', name: 'Arequipe', unit: Unit.g, costPerUnit: 19);
  const harina = Ingredient(id: 'h', name: 'Harina', unit: Unit.g, costPerUnit: 4);
  final ingredients = {'c': crema, 'ch': chips, 'a': arequipe, 'h': harina};
  // Ganache: 100 g chocolate ($4.000) + 100 ml crema ($2.000) = $6.000; rinde 200 g.
  const ganache = Recipe(id: 'g', name: 'Ganache', portions: 1, yieldQty: 200, yieldUnit: Unit.g,
      items: [
        RecipeItem(ingredientId: 'ch', qty: 100, unit: Unit.g),
        RecipeItem(ingredientId: 'c', qty: 100, unit: Unit.ml),
      ]);
  // Bizcocho: 500 g de harina = $2.000 para 12 porciones.
  const bizcocho = Recipe(id: 'b', name: 'Bizcocho', portions: 12, items: [
    RecipeItem(ingredientId: 'h', qty: 500, unit: Unit.g),
  ]);
  final recipes = {'g': ganache, 'b': bizcocho};

  const relleno = OptionGroup(id: 'gr', name: 'Relleno', qty: 200, unit: Unit.g, options: [
    ProductOption(id: 'oa', name: 'Arequipe', ingredientId: 'a'),
    ProductOption(id: 'og', name: 'Ganache', recipeId: 'g', extraPrice: 3000),
    ProductOption(id: 'on', name: 'Nutella casera'),
  ]);
  const cubierta = OptionGroup(id: 'gc', name: 'Cubierta', required: true, qty: 1,
      unit: Unit.unidad, options: [
    ProductOption(id: 'cg', name: 'Ganache', recipeId: 'g', extraPrice: 4000),
  ]);
  const torta = Product(id: 'p', name: 'Torta', price: 40000, recipeId: 'b', portions: 12,
      optionGroups: [relleno, cubierta]);
  final products = {'p': torta};

  OrderChoice escoger(OptionGroup g, String optionId) =>
      OrderChoice.of(g, g.options.firstWhere((o) => o.id == optionId));

  test('cada opción cuesta lo de su receta o ingrediente en la cantidad del grupo', () {
    expect(choiceCost(escoger(relleno, 'oa'), recipes, ingredients), 3800); // 200 g × 19
    expect(choiceCost(escoger(relleno, 'og'), recipes, ingredients), 6000); // 1 tanda
    expect(choiceCost(escoger(cubierta, 'cg'), recipes, ingredients), 6000); // 1 receta
    expect(choiceCost(escoger(relleno, 'on'), recipes, ingredients), 0, reason: 'sin receta');
    // Receta en gramos sin saber cuánto rinde: no se puede calcular.
    const sinRinde = Recipe(id: 'g', name: 'Ganache', portions: 1, items: []);
    expect(choiceCost(escoger(relleno, 'og'), {'g': sinRinde}, ingredients), isNull);
  });

  test('la línea suma el producto y las opciones (con indirectos)', () {
    final linea = OrderItem(productId: 'p', name: 'Torta', qty: 1, unitPrice: 47000, choices: [
      escoger(relleno, 'og'),
      escoger(cubierta, 'cg'),
    ]);
    expect(linea.choicesText, 'Relleno: Ganache · Cubierta: Ganache');
    expect(lineUnitCost(linea, products, recipes, ingredients), 2000 + 12000);
    const ajustes = CostSettings(overheadRate: 0.1);
    // Indirectos: 10 % del bizcocho y 10 % de las opciones.
    expect(lineUnitCost(linea, products, recipes, ingredients, ajustes), closeTo(2200 + 13200, 0.01));
  });

  test('las opciones escogidas se descuentan del inventario', () {
    final o = Order(
      id: 'o',
      number: 1,
      client: 'X',
      createdAt: DateTime(2026),
      dueAt: DateTime(2026),
      items: [
        OrderItem(productId: 'p', name: 'Torta', qty: 2, unitPrice: 1, choices: [
          escoger(relleno, 'oa'),
          escoger(cubierta, 'cg'),
        ]),
      ],
    );
    final needs = ingredientNeeds([o], products, recipes, ingredients);
    expect(needs['h'], 1000, reason: 'bizcocho × 2');
    expect(needs['a'], 400, reason: '200 g de arequipe × 2');
    expect(needs['ch'], 200, reason: '1 ganache × 2');
    expect(needs['c'], 200);
  });

  test('la opción queda guardada como estaba aunque cambie el producto', () {
    final c = escoger(relleno, 'og');
    final linea = OrderItem(productId: 'p', name: 'Torta', qty: 1, unitPrice: 43000, choices: [c]);
    final ida = OrderItem.fromMap(linea.toMap());
    expect(ida.choices.single.option, 'Ganache');
    expect(ida.choices.single.recipeId, 'g');
    expect(ida.choices.single.qty, 200);
    expect(ida.choices.single.extraPrice, 3000);

    // Pedidos y productos de antes no tienen opciones.
    expect(OrderItem.fromMap({'nombre': 'Torta', 'cantidad': 1}).choices, isEmpty);
    expect(Product.fromMap({'id': 'x', 'nombre': 'X'}).optionGroups, isEmpty);
    final p = Product.fromMap(torta.toMap());
    expect(p.optionGroups.map((g) => g.name), ['Relleno', 'Cubierta']);
    expect(p.optionGroups.last.required, isTrue);
    expect(p.optionGroups.first.options[1].extraPrice, 3000);
  });
}
