// Pruebas del store: inventario con pedidos y compras, y respaldo.

import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/core/units.dart';
import 'package:keki_admin_web/logic/costing.dart';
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

  test('preparar una torta descuenta también los ingredientes del chantilly', () async {
    final store = await sampleStore();
    final sofia = store.orders.values.firstWhere((o) => o.client == 'Sofía Martínez');
    final cremaAntes = store.ingredients['i-crema']!.stock;
    var o = await store.setOrderStatus(sofia, OrderStatus.enPreparacion);
    // 1 torta de vainilla = 1 receta = 250 g de chantilly = 200 ml de crema.
    expect(store.ingredients['i-crema']!.stock, closeTo(cremaAntes - 200, 1e-9));
    expect(o.consumed!['i-crema'], closeTo(200, 1e-9));
    o = await store.setOrderStatus(o, OrderStatus.cancelado);
    expect(store.ingredients['i-crema']!.stock, closeTo(cremaAntes, 1e-9));

    final chantilly = store.recipes['r-chantilly']!;
    expect(store.recipesUsingRecipe(chantilly.id).single.id, 'r-vain');
    expect(store.costOf(store.recipes['r-vain']!).total,
        greaterThan(store.costOf(chantilly).total));
  });

  test('la caja y la base de la torta se descuentan al prepararla', () async {
    final store = await sampleStore();
    final torta = store.products['p-choc-12']!;
    final detalle = store.costDetailOf(torta)!;
    expect(detalle.fixed, 2500 + 1200, reason: 'caja + base, antes «costo extra»');
    expect(detalle.extra, 0);
    final cajas = store.ingredients['i-caja']!.stock;
    final bases = store.ingredients['i-base']!.stock;
    final o = await store.saveOrder(Order(
      id: newId(),
      number: 0,
      client: 'Prueba',
      createdAt: DateTime.now(),
      dueAt: DateTime.now(),
      items: const [OrderItem(productId: 'p-choc-12', name: 'Torta', qty: 2, unitPrice: 37000)],
    ));
    await store.setOrderStatus(o, OrderStatus.enPreparacion);
    expect(store.ingredients['i-caja']!.stock, cajas - 2);
    expect(store.ingredients['i-base']!.stock, bases - 2);
    expect(store.productsWithComponent('i-caja').length, 3);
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
      payments: [Payment(id: 'p1', date: DateTime.now(), amount: 10000)],
    ));
    expect(o.number, n);
    expect(store.nextOrderNumber, n + 1);
    expect(o.balance, 20000);
    final paid = await store.addPayment(o, 20000);
    expect(paid.paid, isTrue);
  });

  test('los pagos guardan fecha y medio, y se pueden borrar', () async {
    final store = await sampleStore();
    var o = store.orders.values.firstWhere((o) => o.client == 'Sofía Martínez');
    expect(o.deposit, 17500);
    final ayer = DateTime.now().subtract(const Duration(days: 1));
    o = await store.addPayment(o, 10000, method: PaymentMethod.daviplata, date: ayer);
    o = await store.addPayment(o, 7500);
    expect(o.deposit, 35000);
    expect(o.paid, isTrue);
    expect(o.payments.last.method, PaymentMethod.efectivo);
    expect(o.payments.last.date.isAfter(o.payments[1].date), isTrue);

    final borrar = o.payments.firstWhere((p) => p.method == PaymentMethod.daviplata);
    o = await store.deletePayment(o, borrar.id);
    expect(o.deposit, 25000);
    expect(store.orders[o.id]!.payments.length, 2);
  });

  test('la caja del día suma los pagos, incluso de pedidos cancelados', () async {
    final store = await sampleStore();
    final hoy = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final manana = hoy.add(const Duration(days: 1));
    // Ejemplos: María Fernanda pagó $29.000 en efectivo y Juan Pablo $18.500 por Nequi.
    var caja = store.paymentsBetween(hoy, manana);
    expect(caja.map((e) => e.$2.amount), [29000, 18500]);
    expect(caja.map((e) => e.$2.method), [PaymentMethod.efectivo, PaymentMethod.nequi]);

    final juan = store.orders.values.firstWhere((o) => o.client == 'Juan Pablo');
    await store.setOrderStatus(juan, OrderStatus.cancelado);
    caja = store.paymentsBetween(hoy, manana);
    expect(caja.length, 2, reason: 'el abono entró aunque se cancele');
  });

  test('un pedido de la versión 1.0.0 convierte su abono en un pago', () {
    final viejo = Order.fromMap({
      'id': 'x',
      'numero': 3,
      'cliente': 'Ana',
      'creado': '2026-10-01T09:00:00.000',
      'entrega': '2026-10-02T10:00:00.000',
      'items': [
        {'nombre': 'Torta', 'cantidad': 1, 'precioUnitario': 40000},
      ],
      'abono': 15000,
    });
    expect(viejo.deposit, 15000);
    expect(viejo.payments.single.method, PaymentMethod.otro);
    expect(viejo.payments.single.date, DateTime(2026, 10, 1, 9));
    expect(viejo.toMap()['abono'], 15000, reason: 'versiones viejas lo siguen leyendo');

    final reabierto = Order.fromMap(viejo.toMap());
    expect(reabierto.payments.single.id, viejo.payments.single.id);
    expect(Order.fromMap({...viejo.toMap(), 'abono': 0, 'pagos': null}).payments, isEmpty);
  });

  test('los costos de Ajustes se guardan, viajan en el respaldo y cambian el costo', () async {
    final store = await sampleStore();
    final torta = store.products['p-choc-12']!;
    expect(torta.laborMinutes, 45);
    final antes = store.costOfProduct(torta)!;

    await store.setCostSettings(const CostSettings(hourlyRate: 12000, overheadRate: 0.2));
    final despues = store.costDetailOf(torta)!;
    expect(despues.labor, closeTo(9000, 0.01));
    expect(despues.overhead, closeTo(despues.ingredients * 0.2, 0.01));
    expect(despues.total, greaterThan(antes));

    final otro = AppStore(MemoryStorage());
    await otro.load();
    await otro.importData(store.exportData());
    expect(otro.costSettings.hourlyRate, 12000);
    expect(otro.costSettings.overheadRate, 0.2);
    expect(otro.costOfProduct(otro.products['p-choc-12']!), closeTo(despues.total, 0.01));

    // Un producto de la versión 1.0.0 no tiene minutos: cuenta como 0.
    final viejo = Map.of(torta.toMap())..remove('minutosTrabajo');
    expect(Product.fromMap(viejo).laborMinutes, 0);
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
    final maria = other.orders.values.firstWhere((o) => o.client == 'María Fernanda');
    expect(maria.payments.single.method, PaymentMethod.efectivo);

    expect(() => other.importData({'app': 'otra'}), throwsFormatException);
  });

  test('ingredientes con el mismo nombre se distinguen al escogerlos', () async {
    final store = AppStore(MemoryStorage());
    await store.load();
    await store.saveIngredient(const Ingredient(
      id: 'm1',
      name: 'Margarina',
      unit: Unit.g,
      category: 'Grasas y aceites',
      presentations: [Presentation(id: 'p1', brand: 'Astra', qty: 500, unit: Unit.g, price: 9000)],
    ));
    await store.saveIngredient(const Ingredient(
      id: 'm2',
      name: 'margarina ',
      unit: Unit.kg,
      stock: 2,
      category: 'Grasas y aceites',
      presentations: [Presentation(id: 'p2', brand: 'La Fina', qty: 1, unit: Unit.kg, price: 15000)],
    ));
    await store.saveIngredient(const Ingredient(id: 'h', name: 'Harina', unit: Unit.g));

    expect(store.repeatedIngredientIds, {'m1', 'm2'});
    final labels = store.ingredientLabels();
    expect(labels['h'], 'Harina', reason: 'sin repetir, solo el nombre');
    expect(labels['m1'], 'Margarina (Astra 500 g · Grasas y aceites · en g · hay 0 g)');
    expect(labels['m2'], contains('La Fina 1 kg'));
    expect(labels['m2'], contains('hay 2 kg'));
    expect(labels['m1'], isNot(labels['m2']));
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
