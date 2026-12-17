// Pruebas de la lista de compras: cuánto falta, paquetes, lugar y periodo.

import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/core/units.dart';
import 'package:keki_admin_web/logic/shopping.dart';
import 'package:keki_admin_web/models/models.dart';

void main() {
  const harina = Ingredient(
    id: 'h',
    name: 'Harina',
    unit: Unit.g,
    stock: 1000,
    minStock: 500,
    presentations: [
      Presentation(id: 'n', brand: 'Nariño', qty: 2500, unit: Unit.g, price: 8800, store: 'Insumos'),
    ],
  );
  const azucar = Ingredient(id: 'a', name: 'Azúcar', unit: Unit.g, costPerUnit: 4);
  const sal = Ingredient(id: 's', name: 'Sal', unit: Unit.g, stock: 900, minStock: 100,
      costPerUnit: 2.5, supplier: 'D1');
  final ingredients = {'h': harina, 'a': azucar, 's': sal};
  const torta = Recipe(id: 'r', name: 'Torta', portions: 12, items: [
    RecipeItem(ingredientId: 'h', qty: 1500, unit: Unit.g),
    RecipeItem(ingredientId: 'a', qty: 200, unit: Unit.g),
  ]);
  const producto = Product(id: 'p', name: 'Torta', price: 40000, recipeId: 'r', portions: 12);
  final hoy = DateTime.now();
  final manana = DateTime(hoy.year, hoy.month, hoy.day + 1, 10);

  Order pedido(String id, DateTime due,
          {OrderStatus status = OrderStatus.pendiente, bool applied = false}) =>
      Order(
        id: id,
        number: 1,
        client: id,
        createdAt: hoy,
        dueAt: due,
        status: status,
        stockApplied: applied,
        items: const [OrderItem(productId: 'p', name: 'Torta', qty: 1, unitPrice: 40000)],
      );

  List<ShoppingItem> lista(List<Order> orders, {int days = 3, bool min = true}) =>
      shoppingList(orders, {'p': producto}, {'r': torta}, ingredients,
          until: DateTime(hoy.year, hoy.month, hoy.day + days), keepMinimum: min);

  test('calcula lo que falta, en paquetes y por lugar', () {
    final l = lista([pedido('o1', manana)]);
    final h = l.firstWhere((i) => i.ingredient.id == 'h');
    // Pedido 1.500 g + mínimo 500 − hay 1.000 = faltan 1.000 g: 1 bolsa.
    expect(h.needed, 1500);
    expect(h.missing, 1000);
    expect(h.packs, 1);
    expect(h.buyText, '1 × Nariño 2.500 g');
    expect(h.estimate, 8800);
    expect(h.place, 'Insumos');

    // Sin presentación: en su unidad y con su costo.
    final a = l.firstWhere((i) => i.ingredient.id == 'a');
    expect(a.packs, isNull);
    expect(a.buyText, '200 g');
    expect(a.estimate, 800);
    expect(a.place, kNoPlace);

    // La sal está sobre el mínimo y no la pide ningún pedido.
    expect(l.any((i) => i.ingredient.id == 's'), isFalse);
    // «Sin lugar» va al final.
    expect(l.last.place, kNoPlace);
  });

  test('sin reponer el mínimo pide menos', () {
    final l = lista([pedido('o1', manana)], min: false);
    expect(l.firstWhere((i) => i.ingredient.id == 'h').missing, 500);
  });

  test('solo cuentan los pedidos abiertos del periodo que no han descontado', () {
    final lejos = DateTime(hoy.year, hoy.month, hoy.day + 10);
    final ayer = DateTime(hoy.year, hoy.month, hoy.day - 1);
    final l = lista([
      pedido('atrasado', ayer),
      pedido('lejos', lejos),
      pedido('empezado', manana, status: OrderStatus.enPreparacion, applied: true),
      pedido('cancelado', manana, status: OrderStatus.cancelado),
    ]);
    // Solo el atrasado: 1.500 g.
    expect(l.firstWhere((i) => i.ingredient.id == 'h').needed, 1500);
    // Con 7 días tampoco entra el de dentro de 10: la harina alcanza (hay
    // 1.000 g y el mínimo es 500), así que ni aparece.
    expect(lista([pedido('lejos', lejos)], days: 7).any((i) => i.ingredient.id == 'h'),
        isFalse);
  });

  test('varios paquetes se redondean hacia arriba', () {
    final l = lista([pedido('o1', manana), pedido('o2', manana), pedido('o3', manana)]);
    final h = l.firstWhere((i) => i.ingredient.id == 'h');
    // 4.500 + 500 − 1.000 = 4.000 g → 2 bolsas de 2.500 g.
    expect(h.packs, 2);
    expect(h.estimate, 17600);
  });

  test('el texto para WhatsApp agrupa por lugar y suma el total', () {
    final text = shoppingText(lista([pedido('o1', manana)]), 'Keki Keki', 'Hasta el jueves');
    expect(text, contains('*Insumos*'));
    expect(text, contains('• Harina: 1 × Nariño 2.500 g (\$8.800)'));
    expect(text, contains('*$kNoPlace*'));
    expect(text, endsWith('Total estimado: \$9.600'));
  });
}
