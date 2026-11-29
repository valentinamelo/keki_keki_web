// Pruebas de unidades, escalado de recetas y costos.

import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/core/format.dart';
import 'package:keki_admin_web/core/units.dart';
import 'package:keki_admin_web/logic/costing.dart';
import 'package:keki_admin_web/models/models.dart';

void main() {
  const harina = Ingredient(
      id: 'h', name: 'Harina', unit: Unit.kg, costPerUnit: 4000, gramsPerCup: 125);
  const huevos = Ingredient(id: 'e', name: 'Huevos', unit: Unit.unidad, costPerUnit: 600);
  const leche = Ingredient(id: 'l', name: 'Leche', unit: Unit.l, costPerUnit: 4500);
  final ingredients = {for (final i in [harina, huevos, leche]) i.id: i};
  const recipe = Recipe(id: 'r', name: 'Bizcocho', portions: 12, items: [
    RecipeItem(ingredientId: 'h', qty: 2, unit: Unit.taza), // 250 g
    RecipeItem(ingredientId: 'e', qty: 3, unit: Unit.unidad),
    RecipeItem(ingredientId: 'l', qty: 250, unit: Unit.ml),
  ]);

  test('formatos en español', () {
    expect(cop(58000), '\$58.000');
    expect(cop(1234567.6), '\$1.234.568');
    expect(number(1.5), '1,5');
    expect(number(1500), '1.500');
    expect(number(2.0), '2');
    expect(parseNumber('1,5'), 1.5);
    expect(parseNumber('1.500'), 1500);
    expect(parseNumber('0.75'), 0.75);
    expect(parseNumber('abc'), isNull);
  });

  test('convierte unidades del mismo tipo y con densidad', () {
    expect(convert(1.5, Unit.kg, Unit.g), 1500);
    expect(convert(2, Unit.taza, Unit.ml), 480);
    expect(convert(3, Unit.cdta, Unit.cda), 1);
    expect(convert(1, Unit.lb, Unit.g), 500); // libra colombiana
    expect(() => convert(1, Unit.taza, Unit.g), throwsArgumentError);
    // Con gramos por taza sí se puede pasar de tazas a kilos.
    expect(harina.toStockUnit(2, Unit.taza), closeTo(0.25, 1e-9));
    expect(harina.convertQty(250, Unit.g, Unit.taza), closeTo(2, 1e-9));
    expect(huevos.toStockUnit(1, Unit.taza), isNull);
    expect(friendlyQty(1500, Unit.g), '1,5 kg');
    expect(friendlyQty(0.25, Unit.kg), '250 g');
    expect(friendlyQty(0.75, Unit.taza), '0,75 taza');
  });

  test('escala la receta por porciones', () {
    final doble = scaleRecipe(recipe, 24, ingredients);
    expect(doble.map((s) => s.qty), [4, 6, 500]);
    final mitad = scaleRecipe(recipe, 6, ingredients);
    expect(mitad[1].qty, 1.5);
    expect(scaleFactor(recipe, 30), 2.5);
  });

  test('calcula el costo de receta y producto', () {
    final c = recipeCost(recipe, ingredients);
    // 0,25 kg × 4000 + 3 × 600 + 0,25 l × 4500 = 1000 + 1800 + 1125
    expect(c.total, closeTo(3925, 0.01));
    expect(c.perPortion, closeTo(327.08, 0.01));
    expect(c.complete, isTrue);

    const torta = Product(
        id: 'p', name: 'Torta 20', price: 20000, recipeId: 'r', portions: 24, extraCost: 2000);
    final cost = productCost(torta, {'r': recipe}, ingredients)!;
    expect(cost, closeTo(3925 * 2 + 2000, 0.01));
    expect(margin(20000, cost), closeTo(0.5075, 0.001));
    expect(suggestedPrice(cost, 0.6), 25000); // 9850 ÷ 0,4 = 24.625 → 25.000
  });

  test('el costo completo suma indirectos y mano de obra', () {
    const torta = Product(
        id: 'p',
        name: 'Torta 20',
        price: 20000,
        recipeId: 'r',
        portions: 24,
        extraCost: 2000,
        laborMinutes: 45);
    // Sin configurar, solo ingredientes y empaque (como en la versión 1.0.0).
    expect(productCost(torta, {'r': recipe}, ingredients), closeTo(9850, 0.01));

    const ajustes = CostSettings(hourlyRate: 8000, overheadRate: 0.1);
    final d = productCostDetail(torta, {'r': recipe}, ingredients, ajustes)!;
    expect(d.ingredients, closeTo(7850, 0.01));
    expect(d.overhead, closeTo(785, 0.01)); // 10 % de los ingredientes
    expect(d.extra, 2000);
    expect(d.labor, closeTo(6000, 0.01)); // 45 min a $8.000 la hora
    expect(d.total, closeTo(16635, 0.01));
    expect(productCost(torta, {'r': recipe}, ingredients, ajustes), d.total);

    const sinReceta = Product(id: 's', name: 'Gaseosa', price: 3000);
    expect(productCostDetail(sinReceta, {'r': recipe}, ingredients, ajustes), isNull);
  });

  test('el costo sale de la marca preferida o de la más barata', () {
    const nar = Presentation(id: 'n', brand: 'Nariño', qty: 2500, unit: Unit.g, price: 8800);
    const haz = Presentation(id: 'h', brand: 'Haz de Oros', qty: 1, unit: Unit.kg, price: 4200);
    const sinPres = Ingredient(id: 'x', name: 'Harina', unit: Unit.kg, costPerUnit: 5000);
    expect(sinPres.unitCost, 5000, reason: 'sin presentaciones: última compra');

    final dos = sinPres.copyWith(presentations: [haz, nar]);
    expect(dos.costPresentation!.id, 'n', reason: 'la más barata: 3.520/kg');
    expect(dos.unitCost, closeTo(3520, 0.01));

    final pref = sinPres.copyWith(presentations: [nar, haz.copyWith(preferred: true)]);
    expect(pref.costPresentation!.id, 'h');
    expect(pref.unitCost, 4200);

    // Una presentación en tazas sin gramos por taza no sirve para el costo.
    const tazas = Presentation(id: 't', qty: 4, unit: Unit.taza, price: 100, preferred: true);
    final raro = sinPres.copyWith(presentations: [tazas, nar]);
    expect(raro.costPresentation!.id, 'n');

    // Respaldos viejos: sin categoría ni presentaciones.
    final viejo = Ingredient.fromMap({'id': 'v', 'nombre': 'Sal', 'unidad': 'g', 'costoUnidad': 2.5});
    expect(viejo.category, '');
    expect(viejo.presentations, isEmpty);
    expect(viejo.unitCost, 2.5);
    final ida = Ingredient.fromMap(pref.toMap());
    expect(ida.presentations.map((p) => p.brand), ['Nariño', 'Haz de Oros']);
    expect(ida.unitCost, 4200);
  });

  group('recetas dentro de recetas', () {
    const crema = Ingredient(id: 'c', name: 'Crema', unit: Unit.ml, costPerUnit: 20);
    const azucar = Ingredient(id: 'a', name: 'Azúcar', unit: Unit.g, costPerUnit: 4);
    final ings = {'c': crema, 'a': azucar, ...ingredients};
    // Chantilly: 200 ml de crema + 50 g de azúcar = $4.200; rinde 250 g.
    const chantilly = Recipe(id: 'ch', name: 'Chantilly', portions: 1,
        yieldQty: 250, yieldUnit: Unit.g, items: [
      RecipeItem(ingredientId: 'c', qty: 200, unit: Unit.ml),
      RecipeItem(ingredientId: 'a', qty: 50, unit: Unit.g),
    ]);
    // Torta: la receta base (3.925) + 125 g de chantilly (media tanda).
    final torta = Recipe(id: 't', name: 'Torta', portions: 12, items: [
      ...recipe.items,
      const RecipeItem(recipeId: 'ch', qty: 125, unit: Unit.g),
    ]);
    final recs = {'ch': chantilly, 't': torta};

    test('el costo suma la parte de la receta usada', () {
      final c = recipeCost(torta, ings, recs);
      expect(c.complete, isTrue, reason: '${c.problems}');
      expect(c.total, closeTo(3925 + 2100, 0.01));

      final s = scaleRecipe(torta, 24, ings, recs).last;
      expect(s.isRecipe, isTrue);
      expect(s.name, 'Chantilly');
      expect(s.qty, 250);
      expect(s.batches, 1);
      expect(s.cost, closeTo(4200, 0.01));
      expect(s.qtyText, '250 g');
    });

    test('en recetas completas no hace falta el rendimiento', () {
      final sinRinde = Recipe(id: 'ch', name: 'Chantilly', portions: 1, items: chantilly.items);
      final enUnidades = torta.copyWith(items: [
        const RecipeItem(recipeId: 'ch', qty: 2, unit: Unit.unidad),
      ]);
      final c = recipeCost(enUnidades, ings, {'ch': sinRinde});
      expect(c.total, closeTo(8400, 0.01));
      expect(scaleRecipe(enUnidades, 6, ings, {'ch': sinRinde}).single.qtyText, '1 receta');

      // En gramos sin saber cuánto rinde: avisa y no suma.
      final c2 = recipeCost(torta, ings, {'ch': sinRinde});
      expect(c2.complete, isFalse);
      expect(c2.problems.last, contains('escribe cuánto rinde'));
      expect(c2.total, closeTo(3925, 0.01));
    });

    test('los ingredientes de la receta usada se descuentan', () {
      const p = Product(id: 'p', name: 'Torta', price: 50000, recipeId: 't', portions: 12);
      final o = Order(id: 'o', number: 1, client: 'X', createdAt: DateTime(2026),
          dueAt: DateTime(2026), items: const [OrderItem(productId: 'p', name: 'T', qty: 2, unitPrice: 1)]);
      final needs = ingredientNeeds([o], {'p': p}, recs, ings);
      expect(needs['c'], closeTo(200, 1e-9), reason: '2 tortas × media tanda');
      expect(needs['a'], closeTo(50, 1e-9));
      expect(needs['e'], closeTo(6, 1e-9), reason: 'y los de la receta base');
    });

    test('una receta no puede quedar dentro de sí misma', () {
      expect(recipeContains(torta, 'ch', recs), isTrue);
      expect(recipeContains(chantilly, 't', recs), isFalse);
      // Si por error se forma un ciclo, el cálculo no se queda pegado.
      final ciclo = chantilly.copyWith(items: [
        ...chantilly.items,
        const RecipeItem(recipeId: 't', qty: 1, unit: Unit.unidad),
      ]);
      final rec2 = {'ch': ciclo, 't': torta};
      expect(recipeContains(ciclo, 'ch', rec2), isTrue);
      final c = recipeCost(torta, ings, rec2);
      expect(c.complete, isFalse);
      expect(c.problems.join(), contains('se usa a sí misma'));
      const p = Product(id: 'p', name: 'Torta', price: 1, recipeId: 't', portions: 12);
      final o = Order(id: 'o', number: 1, client: 'X', createdAt: DateTime(2026),
          dueAt: DateTime(2026), items: const [OrderItem(productId: 'p', name: 'T', qty: 1, unitPrice: 1)]);
      expect(ingredientNeeds([o], {'p': p}, rec2, ings), isNotEmpty);
    });

    test('las recetas viejas se leen igual', () {
      final vieja = Recipe.fromMap({
        'id': 'v', 'nombre': 'Vieja', 'porciones': 8,
        'ingredientes': [{'ingredienteId': 'h', 'cantidad': 1, 'unidad': 'taza'}],
      });
      expect(vieja.yieldQty, 0);
      expect(vieja.items.single.isRecipe, isFalse);
      final ida = Recipe.fromMap(torta.toMap());
      expect(ida.items.last.recipeId, 'ch');
      expect(ida.items.first.toMap().containsKey('recetaId'), isFalse);
    });
  });

  test('el papel se lleva en metros', () {
    expect(convert(30, Unit.m, Unit.cm), 3000);
    expect(canConvert(Unit.m, Unit.g), isFalse);
    const papel = Ingredient(id: 'p', name: 'Papel film', unit: Unit.m, presentations: [
      Presentation(id: 'r', brand: 'Darnel', qty: 30, unit: Unit.m, price: 4300),
    ]);
    expect(papel.unitCost, closeTo(143.33, 0.01));
    expect(papel.toStockUnit(50, Unit.cm), 0.5);
  });

  test('avisa cuando no se puede convertir un ingrediente', () {
    const sinDensidad = Ingredient(id: 'a', name: 'Azúcar', unit: Unit.kg, costPerUnit: 4500);
    const r = Recipe(id: 'x', name: 'X', portions: 1, items: [
      RecipeItem(ingredientId: 'a', qty: 1, unit: Unit.taza),
    ]);
    final c = recipeCost(r, {'a': sinDensidad});
    expect(c.complete, isFalse);
    expect(c.problems.single, contains('gramos por taza'));
  });

  test('suma los ingredientes que necesitan varios pedidos', () {
    const torta = Product(id: 'p', name: 'Torta', price: 1, recipeId: 'r', portions: 12);
    final orders = [
      Order(
        id: 'o1',
        number: 1,
        client: 'A',
        createdAt: DateTime(2026),
        dueAt: DateTime(2026),
        items: const [OrderItem(productId: 'p', name: 'Torta', qty: 2, unitPrice: 1)],
      ),
      Order(
        id: 'o2',
        number: 2,
        client: 'B',
        createdAt: DateTime(2026),
        dueAt: DateTime(2026),
        items: const [
          OrderItem(productId: 'p', name: 'Torta', qty: 1, unitPrice: 1),
          OrderItem(name: 'Algo sin receta', qty: 5, unitPrice: 1),
        ],
      ),
    ];
    final needs = ingredientNeeds(orders, {'p': torta}, {'r': recipe}, ingredients);
    expect(needs['h'], closeTo(0.75, 1e-9)); // 3 recetas × 0,25 kg
    expect(needs['e'], 9);
    expect(needs['l'], closeTo(0.75, 1e-9));
  });
}
