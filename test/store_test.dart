// Pruebas del store: inventario con pedidos y compras, y respaldo.

import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/core/units.dart';
import 'package:keki_admin_web/data/storage.dart';
import 'package:keki_admin_web/data/store.dart';
import 'package:keki_admin_web/models/models.dart';

Future<AppStore> sampleStore() async {
  final store = AppStore(MemoryStorage());
  await store.load();
  await store.loadSampleData();
  return store;
}

void main() {
  test('los datos de ejemplo son coherentes', () async {
    final store = await sampleStore();
    expect(store.ingredients, isNotEmpty);
    for (final r in store.recipes.values) {
      final cost = store.costOf(r);
      expect(cost.complete, isTrue, reason: '${r.name}: ${cost.problems}');
      expect(cost.total, greaterThan(0));
    }
    for (final p in store.products.values) {
      expect(store.costOfProduct(p), lessThan(p.price), reason: p.name);
    }
    for (final o in store.orders.values) {
      for (final i in o.items) {
        expect(store.products.containsKey(i.productId), isTrue);
      }
    }
    expect(store.nextOrderNumber, store.orders.length + 1);
  });

  test('preparar descuenta el inventario y cancelar lo devuelve', () async {
    final store = await sampleStore();
    final order = store.orders.values.firstWhere((o) => o.client == 'Juan Pablo');
    expect(order.stockApplied, isFalse);
    final huevosAntes = store.ingredients['i-huevos']!.stock;

    var o = await store.setOrderStatus(order, OrderStatus.enPreparacion);
    expect(o.stockApplied, isTrue);
    // Tres leches: 5 huevos por 12 porciones; el producto usa 12.
    expect(store.ingredients['i-huevos']!.stock, huevosAntes - 5);
    expect(store.movementsOf('i-huevos').first.reason, 'Pedido #${o.number}');

    // Avanzar a listo no vuelve a descontar.
    o = await store.setOrderStatus(o, OrderStatus.listo);
    expect(store.ingredients['i-huevos']!.stock, huevosAntes - 5);

    o = await store.setOrderStatus(o, OrderStatus.cancelado);
    expect(o.stockApplied, isFalse);
    expect(store.ingredients['i-huevos']!.stock, huevosAntes);
  });

  test('editar un pedido en preparación ajusta el inventario', () async {
    final store = await sampleStore();
    var o = store.orders.values.firstWhere((o) => o.client == 'Juan Pablo');
    final antes = store.ingredients['i-huevos']!.stock;
    o = await store.setOrderStatus(o, OrderStatus.enPreparacion);
    o = await store.saveOrder(o.copyWith(items: [
      o.items.first.toMap().let((m) => OrderItem.fromMap({...m, 'cantidad': 2})),
    ]));
    expect(store.ingredients['i-huevos']!.stock, antes - 10);
  });

  test('cancelar devuelve lo que se descontó aunque cambie la receta', () async {
    final store = await sampleStore();
    final order = store.orders.values.firstWhere((o) => o.client == 'Juan Pablo');
    final antes = store.ingredients['i-huevos']!.stock;

    var o = await store.setOrderStatus(order, OrderStatus.enPreparacion);
    expect(o.consumed!['i-huevos'], 5);

    // La receta pasa de 5 a 8 huevos mientras el pedido está en preparación.
    final tres = store.recipes['r-tres']!;
    await store.saveRecipe(tres.copyWith(items: [
      for (final i in tres.items)
        i.ingredientId == 'i-huevos'
            ? RecipeItem(ingredientId: i.ingredientId, qty: 8, unit: i.unit)
            : i,
    ]));

    o = await store.setOrderStatus(o, OrderStatus.cancelado);
    expect(store.ingredients['i-huevos']!.stock, antes);
    expect(o.consumed, isNull);
  });

  test('un pedido guardado sin lo descontado (versión vieja) igual devuelve', () async {
    final store = await sampleStore();
    final order = store.orders.values.firstWhere((o) => o.client == 'Juan Pablo');
    final antes = store.ingredients['i-huevos']!.stock;
    var o = await store.setOrderStatus(order, OrderStatus.enPreparacion);

    // Así se ve un pedido de un respaldo de la versión 1.0.0.
    final viejo = Map.of(o.toMap())..remove('stockDescontado');
    o = Order.fromMap(viejo);
    expect(o.consumed, isNull);
    await store.setOrderStatus(o, OrderStatus.cancelado);
    expect(store.ingredients['i-huevos']!.stock, antes);
  });

  test('el aviso de respaldo sale con datos y sin respaldo reciente', () async {
    final vacio = AppStore(MemoryStorage());
    await vacio.load();
    expect(vacio.backupDue(), isFalse, reason: 'sin datos no hay qué respaldar');

    final store = await sampleStore();
    expect(store.lastBackup, isNull);
    expect(store.backupDue(), isTrue);

    final dia = DateTime(2026, 11, 1, 10);
    final data = store.exportData(at: dia);
    await store.markBackedUp(dia);
    expect(store.backupDue(now: DateTime(2026, 11, 7, 10)), isFalse);
    expect(store.backupDue(now: DateTime(2026, 11, 8, 10)), isTrue);

    // La fecha se guarda en el almacenamiento y viaja en el respaldo.
    final otro = AppStore(MemoryStorage());
    await otro.load();
    await otro.importData(data);
    expect(otro.lastBackup, dia);

    await otro.clearAll();
    expect(otro.lastBackup, isNull);
  });

  test('una compra suma stock y actualiza el precio; borrarla lo revierte', () async {
    final store = await sampleStore();
    final antes = store.ingredients['i-harina']!.stock; // en kg
    final compra = Expense(
      id: 'c1',
      date: DateTime.now(),
      category: 'Ingredientes',
      description: 'Bulto de harina',
      amount: 90000,
      ingredientId: 'i-harina',
      qty: 25,
      unit: Unit.kg,
    );
    await store.saveExpense(compra);
    expect(store.ingredients['i-harina']!.stock, antes + 25);
    expect(store.ingredients['i-harina']!.costPerUnit, 3600);

    // Editarla (otra cantidad) deshace la anterior.
    await store.saveExpense(Expense.fromMap({...compra.toMap(), 'cantidad': 10, 'unidad': 'kg'}));
    expect(store.ingredients['i-harina']!.stock, antes + 10);

    await store.deleteExpense('c1');
    expect(store.ingredients['i-harina']!.stock, antes);
  });

  test('los pedidos nuevos reciben número consecutivo', () async {
    final store = await sampleStore();
    final n = store.nextOrderNumber;
    final o = await store.saveOrder(Order(
      id: newId(),
      number: 0,
      client: 'Nueva',
      createdAt: DateTime.now(),
      dueAt: DateTime.now(),
      items: const [OrderItem(name: 'Torta', qty: 1, unitPrice: 30000)],
      deposit: 10000,
    ));
    expect(o.number, n);
    expect(store.nextOrderNumber, n + 1);
    expect(o.balance, 20000);
    final paid = await store.addPayment(o, 20000);
    expect(paid.paid, isTrue);
  });

  test('exportar e importar conserva todo', () async {
    final store = await sampleStore();
    await store.setStock('i-cacao', 123, 'Conteo');
    final data = store.exportData();

    final other = AppStore(MemoryStorage());
    await other.load();
    await other.importData(data);
    expect(other.orders.length, store.orders.length);
    expect(other.recipes.length, store.recipes.length);
    expect(other.ingredients['i-cacao']!.stock, 123);
    expect(other.movementsOf('i-cacao').single.reason, 'Conteo');
    expect(other.nextOrderNumber, store.nextOrderNumber);

    expect(() => other.importData({'app': 'otra'}), throwsFormatException);
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
