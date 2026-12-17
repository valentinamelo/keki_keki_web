// Estado de todo el panel y sus operaciones. Las pantallas leen de aquí y
// llaman a estos métodos; el Store guarda cada cambio en [Storage] y avisa a
// la interfaz con notifyListeners().

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/format.dart';
import '../core/units.dart';
import '../logic/costing.dart';
import '../logic/invoice.dart';
import '../models/models.dart';
import 'sample_data.dart';
import 'storage.dart';

/// Versión del formato del respaldo JSON. La 2 (panel v1.1.0) agrega pagos,
/// lo descontado de cada pedido, minutos de trabajo y costos; la 3 (v1.2.0)
/// agrega categorías y presentaciones de ingredientes, y recetas dentro de
/// recetas. Los respaldos de versiones anteriores se siguen pudiendo restaurar.
const int kBackupVersion = 3;

/// Cada cuántos días se recuerda descargar un respaldo.
const int kBackupReminderDays = 7;

class AppStore extends ChangeNotifier {
  AppStore(this._storage, {this.onSignOut, this.account});

  final Storage _storage;
  StreamSubscription<CollectionChange>? _changesSub;

  /// Cerrar sesión (solo en la versión en la nube).
  final Future<void> Function()? onSignOut;

  /// Correo de la cuenta con la que se entró (solo en la nube).
  final String? account;

  /// Errores al guardar (por ejemplo, sin permiso), para mostrarlos.
  Stream<String> get errors => _storage.errors;

  final Map<String, Ingredient> ingredients = {};
  final Map<String, StockMovement> movements = {};
  final Map<String, Recipe> recipes = {};
  final Map<String, Product> products = {};
  final Map<String, Order> orders = {};
  final Map<String, Expense> expenses = {};

  String businessName = 'Keki Keki';

  /// Valor de la hora de trabajo y costos indirectos (Ajustes › Costos).
  CostSettings costSettings = CostSettings.none;

  /// Correcciones de facturas: descripción normalizada → ingrediente y
  /// presentación, para reconocerla la próxima vez.
  final Map<String, InvoiceMatch> invoiceMatches = {};

  /// Cuándo se descargó el último respaldo (`null` = nunca).
  DateTime? lastBackup;
  int _nextOrderNumber = 1;
  bool loaded = false;

  // -------------------------------------------------------------------------
  // Carga
  // -------------------------------------------------------------------------

  /// Lee todo del almacenamiento y queda escuchando los cambios (también
  /// los que se hacen desde otro dispositivo).
  Future<void> load() async {
    final all = await _storage.loadAll();
    _fill(all);
    loaded = true;
    await _changesSub?.cancel();
    _changesSub = _storage.changes.listen((c) {
      _apply(c.collection, c.docs);
      notifyListeners();
    });
    notifyListeners();
  }

  @override
  void dispose() {
    _changesSub?.cancel();
    super.dispose();
  }

  void _fill(AllDocs all) {
    for (final c in kCollections) {
      _apply(c, all[c] ?? const {});
    }
  }

  /// Reemplaza en memoria la colección [c] con [docs].
  void _apply(String c, Map<String, Map<String, dynamic>> docs) {
    void each<T>(Map<String, T> target, T Function(Map<String, dynamic>) f) {
      target.clear();
      for (final e in docs.entries) {
        target[e.key] = f(e.value);
      }
    }

    switch (c) {
      case 'ingredientes':
        each(ingredients, Ingredient.fromMap);
      case 'movimientos':
        each(movements, StockMovement.fromMap);
      case 'recetas':
        each(recipes, Recipe.fromMap);
      case 'productos':
        each(products, Product.fromMap);
      case 'pedidos':
        each(orders, Order.fromMap);
        // Un pedido creado en otro dispositivo no debe repetir número.
        final maxNumber = orders.values.fold(0, (m, o) => o.number > m ? o.number : m);
        if (_nextOrderNumber <= maxNumber) _nextOrderNumber = maxNumber + 1;
      case 'gastos':
        each(expenses, Expense.fromMap);
      case 'ajustes':
        _applySettings(docs['general']);
    }
  }

  void _applySettings(Map<String, dynamic>? settings) {
    businessName = settings?['negocio'] as String? ?? 'Keki Keki';
    costSettings = CostSettings(
      hourlyRate: (settings?['valorHora'] as num?)?.round() ?? 0,
      overheadRate: (settings?['indirectos'] as num?)?.toDouble() ?? 0,
    );
    final backup = settings?['ultimoRespaldo'];
    lastBackup = backup is String ? DateTime.tryParse(backup) : null;
    invoiceMatches
      ..clear()
      ..addAll({
        for (final e in ((settings?['equivalencias'] as Map?) ?? const {}).entries)
          e.key as String: InvoiceMatch.fromMap(Map<String, dynamic>.from(e.value as Map)),
      });
    final maxNumber = orders.values.fold(0, (m, o) => o.number > m ? o.number : m);
    final saved = (settings?['siguientePedido'] as num?)?.toInt() ?? maxNumber + 1;
    // Nunca retrocede: otro dispositivo pudo haber usado ya ese número.
    if (saved > _nextOrderNumber) _nextOrderNumber = saved;
    if (_nextOrderNumber <= maxNumber) _nextOrderNumber = maxNumber + 1;
  }

  Future<void> _saveSettings() => _storage.put('ajustes', 'general', {
        'negocio': businessName,
        'siguientePedido': _nextOrderNumber,
        'valorHora': costSettings.hourlyRate,
        'indirectos': costSettings.overheadRate,
        if (lastBackup != null) 'ultimoRespaldo': lastBackup!.toIso8601String(),
        'equivalencias': {for (final e in invoiceMatches.entries) e.key: e.value.toMap()},
      });

  Future<void> setCostSettings(CostSettings s) async {
    costSettings = s;
    await _saveSettings();
    notifyListeners();
  }

  Future<void> setBusinessName(String name) async {
    businessName = name.trim().isEmpty ? 'Keki Keki' : name.trim();
    await _saveSettings();
    notifyListeners();
  }

  /// Días desde el último respaldo, o `null` si nunca se ha hecho.
  int? daysSinceBackup({DateTime? now}) => lastBackup == null
      ? null
      : (now ?? DateTime.now()).difference(lastBackup!).inDays;

  /// `true` si conviene descargar un respaldo: hay datos y el último tiene
  /// [kBackupReminderDays] días o más (o nunca se hizo).
  bool backupDue({DateTime? now}) {
    final hasData = orders.isNotEmpty ||
        ingredients.isNotEmpty ||
        recipes.isNotEmpty ||
        expenses.isNotEmpty;
    final days = daysSinceBackup(now: now);
    return hasData && (days == null || days >= kBackupReminderDays);
  }

  /// Anota que se descargó un respaldo en [at].
  Future<void> markBackedUp(DateTime at) async {
    lastBackup = at;
    await _saveSettings();
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Listas ordenadas para las pantallas
  // -------------------------------------------------------------------------

  List<Ingredient> get ingredientList => ingredients.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// Ids de los ingredientes que se llaman igual que otro (sin contar
  /// mayúsculas, tildes ni espacios de más): «Margarina» y «margarina ».
  Set<String> get repeatedIngredientIds {
    final byName = <String, List<String>>{};
    for (final i in ingredients.values) {
      byName.putIfAbsent(normalize(i.name), () => []).add(i.id);
    }
    return {
      for (final ids in byName.values)
        if (ids.length > 1) ...ids,
    };
  }

  /// Lo que distingue a un ingrediente de otro con el mismo nombre: marca y
  /// tamaño de su presentación (o dónde se compra), categoría, unidad y stock.
  String ingredientDistinction(Ingredient i) {
    final p = i.costPresentation;
    return [
      if (p != null)
        [if (p.brand.isNotEmpty) p.brand, '${number(p.qty)} ${p.unit.symbol}'].join(' ')
      else if (i.supplier.isNotEmpty)
        i.supplier,
      if (i.category.isNotEmpty) i.category,
      'en ${i.unit.symbol}',
      'hay ${friendlyQty(i.stock, i.unit)}',
    ].join(' · ');
  }

  /// Nombre de cada ingrediente para escogerlo en una lista (id → texto). Si
  /// hay otro con el mismo nombre, va con lo que lo distingue entre paréntesis:
  /// «Margarina (Astra 500 g · Grasas y aceites · en g · hay 2 kg)».
  Map<String, String> ingredientLabels() {
    final repeated = repeatedIngredientIds;
    return {
      for (final i in ingredients.values)
        i.id: repeated.contains(i.id) ? '${i.name} (${ingredientDistinction(i)})' : i.name,
    };
  }

  List<Recipe> get recipeList => recipes.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  List<Product> get productList => products.values.toList()
    ..sort((a, b) {
      final c = a.category.compareTo(b.category);
      return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

  /// Pedidos por fecha de entrega (los más próximos primero).
  List<Order> get orderList => orders.values.toList()
    ..sort((a, b) => a.dueAt.compareTo(b.dueAt));

  /// Gastos del más reciente al más antiguo.
  List<Expense> get expenseList => expenses.values.toList()
    ..sort((a, b) => b.date.compareTo(a.date));

  List<StockMovement> movementsOf(String ingredientId) => movements.values
      .where((m) => m.ingredientId == ingredientId)
      .toList()
    ..sort((a, b) => b.date.compareTo(a.date));

  List<Ingredient> get lowStock =>
      ingredientList.where((i) => i.low).toList();

  RecipeCost costOf(Recipe r) => recipeCost(r, ingredients, recipes);

  /// Ingredientes de [r] escalados a [portions] porciones.
  List<ScaledItem> scaled(Recipe r, double portions) =>
      scaleRecipe(r, portions, ingredients, recipes);

  /// Recetas que usan la receta [recipeId] dentro (el chantilly en tortas).
  List<Recipe> recipesUsingRecipe(String recipeId) => recipes.values
      .where((r) => r.items.any((i) => i.recipeId == recipeId))
      .toList();

  double? costOfProduct(Product p) =>
      productCost(p, recipes, ingredients, costSettings);

  /// Costo de una unidad de una línea de pedido (producto y opciones).
  double? costOfLine(OrderItem line) =>
      lineUnitCost(line, products, recipes, ingredients, costSettings);

  ProductCost? costDetailOf(Product p) =>
      productCostDetail(p, recipes, ingredients, costSettings);

  /// Productos que usan la receta [recipeId].
  List<Product> productsUsing(String recipeId) =>
      products.values.where((p) => p.recipeId == recipeId).toList();

  /// Productos que llevan [id] (ingrediente o receta) en «lleva además».
  List<Product> productsWithComponent(String id) => products.values
      .where((p) => p.components.any((c) => c.ingredientId == id || c.recipeId == id))
      .toList();

  /// Recetas que usan el ingrediente [ingredientId].
  List<Recipe> recipesUsing(String ingredientId) => recipes.values
      .where((r) => r.items.any((i) => i.ingredientId == ingredientId))
      .toList();

  // -------------------------------------------------------------------------
  // Inventario
  // -------------------------------------------------------------------------

  Future<void> saveIngredient(Ingredient i) async {
    ingredients[i.id] = i;
    await _storage.put('ingredientes', i.id, i.toMap());
    notifyListeners();
  }

  Future<void> deleteIngredient(String id) async {
    ingredients.remove(id);
    await _storage.delete('ingredientes', id);
    notifyListeners();
  }

  /// Suma [delta] (en la unidad del ingrediente) y deja el movimiento.
  Future<void> _moveStock(String ingredientId, double delta, String reason,
      {double? newCost}) async {
    final ing = ingredients[ingredientId];
    if (ing == null || delta == 0 && newCost == null) return;
    final updated = ing.copyWith(stock: ing.stock + delta, costPerUnit: newCost);
    ingredients[ingredientId] = updated;
    await _storage.put('ingredientes', ingredientId, updated.toMap());
    if (delta != 0) {
      final m = StockMovement(
        id: newId(),
        date: DateTime.now(),
        ingredientId: ingredientId,
        delta: delta,
        reason: reason,
      );
      movements[m.id] = m;
      await _storage.put('movimientos', m.id, m.toMap());
    }
  }

  /// Ajuste manual después de contar: deja el stock en [newStock].
  Future<void> setStock(String ingredientId, double newStock, String reason) async {
    final ing = ingredients[ingredientId];
    if (ing == null) return;
    await _moveStock(ingredientId, newStock - ing.stock,
        reason.trim().isEmpty ? 'Ajuste manual' : reason.trim());
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Recetas y productos
  // -------------------------------------------------------------------------

  Future<void> saveRecipe(Recipe r) async {
    recipes[r.id] = r;
    await _storage.put('recetas', r.id, r.toMap());
    notifyListeners();
  }

  Future<void> deleteRecipe(String id) async {
    recipes.remove(id);
    await _storage.delete('recetas', id);
    // Los productos que la usaban quedan sin receta.
    for (final p in productsUsing(id)) {
      final updated = p.copyWith(clearRecipe: true);
      products[p.id] = updated;
      await _storage.put('productos', p.id, updated.toMap());
    }
    notifyListeners();
  }

  Future<void> saveProduct(Product p) async {
    products[p.id] = p;
    await _storage.put('productos', p.id, p.toMap());
    notifyListeners();
  }

  Future<void> deleteProduct(String id) async {
    products.remove(id);
    await _storage.delete('productos', id);
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Pedidos
  // -------------------------------------------------------------------------

  /// Número que tendrá el próximo pedido.
  int get nextOrderNumber => _nextOrderNumber;

  /// Crea o actualiza un pedido. Uno nuevo (número 0) recibe el siguiente
  /// consecutivo. Si el pedido ya había descontado inventario y cambian sus
  /// productos, se devuelve lo anterior y se descuenta lo nuevo.
  Future<Order> saveOrder(Order order) async {
    var o = order;
    if (o.number == 0) {
      o = Order.fromMap({...o.toMap(), 'numero': _nextOrderNumber});
      _nextOrderNumber++;
      await _saveSettings();
    }
    final previous = orders[o.id];
    if (previous != null && previous.stockApplied) {
      final reason = 'Pedido #${o.number} (editado)';
      await _returnStock(previous, reason);
      final used = await _takeStock(o, reason);
      o = o.copyWith(stockApplied: true, consumed: used);
    }
    orders[o.id] = o;
    await _storage.put('pedidos', o.id, o.toMap());
    notifyListeners();
    return o;
  }

  Future<void> deleteOrder(String id) async {
    final o = orders[id];
    if (o == null) return;
    if (o.stockApplied) await _returnStock(o, 'Pedido #${o.number} borrado');
    orders.remove(id);
    await _storage.delete('pedidos', id);
    notifyListeners();
  }

  /// Cambia el estado. Al empezar la preparación se descuentan del
  /// inventario los ingredientes de sus recetas; si se cancela después, se
  /// devuelven.
  Future<Order> setOrderStatus(Order order, OrderStatus status) async {
    var o = order.copyWith(status: status);
    final consumes = status == OrderStatus.enPreparacion ||
        status == OrderStatus.listo ||
        status == OrderStatus.entregado;
    if (consumes && !order.stockApplied) {
      final used = await _takeStock(order, 'Pedido #${order.number}');
      o = o.copyWith(stockApplied: true, consumed: used);
    } else if (!consumes && order.stockApplied) {
      await _returnStock(
          order,
          status == OrderStatus.cancelado
              ? 'Pedido #${order.number} cancelado'
              : 'Pedido #${order.number} devuelto a pendiente');
      o = o.copyWith(stockApplied: false, clearConsumed: true);
    }
    orders[o.id] = o;
    await _storage.put('pedidos', o.id, o.toMap());
    notifyListeners();
    return o;
  }

  /// Registra un pago de [amount] con su [method]; [date] es ahora si no
  /// se indica (sirve para anotar un pago que llegó otro día).
  Future<Order> addPayment(Order order, int amount,
      {PaymentMethod method = PaymentMethod.efectivo, DateTime? date}) async {
    final payment = Payment(
        id: newId(), date: date ?? DateTime.now(), amount: amount, method: method);
    final o = order.copyWith(
        payments: [...order.payments, payment]..sort((a, b) => a.date.compareTo(b.date)));
    orders[o.id] = o;
    await _storage.put('pedidos', o.id, o.toMap());
    notifyListeners();
    return o;
  }

  /// Borra un pago anotado por error.
  Future<Order> deletePayment(Order order, String paymentId) async {
    final o = order.copyWith(
        payments: order.payments.where((p) => p.id != paymentId).toList());
    orders[o.id] = o;
    await _storage.put('pedidos', o.id, o.toMap());
    notifyListeners();
    return o;
  }

  /// Pagos recibidos entre [from] (incluido) y [to] (excluido), del más
  /// antiguo al más reciente. Incluye los de pedidos cancelados: ese dinero
  /// entró; si se devolvió, se borra el pago.
  List<(Order, Payment)> paymentsBetween(DateTime from, DateTime to) => [
        for (final o in orders.values)
          for (final p in o.payments)
            if (!p.date.isBefore(from) && p.date.isBefore(to)) (o, p),
      ]..sort((a, b) => a.$2.date.compareTo(b.$2.date));

  /// Descuenta los ingredientes de [order] según las recetas de hoy y
  /// devuelve lo descontado, para guardarlo en el pedido.
  Future<Map<String, double>> _takeStock(Order order, String reason) async {
    final needs = ingredientNeeds([order], products, recipes, ingredients);
    final used = <String, double>{};
    for (final e in needs.entries) {
      if (!ingredients.containsKey(e.key)) continue;
      await _moveStock(e.key, -e.value, reason);
      used[e.key] = e.value;
    }
    return used;
  }

  /// Devuelve al inventario lo que [order] descontó. Los pedidos viejos, que
  /// no guardaron ese dato, lo recalculan con las recetas actuales.
  Future<void> _returnStock(Order order, String reason) async {
    final used = order.consumed ??
        ingredientNeeds([order], products, recipes, ingredients);
    for (final e in used.entries) {
      await _moveStock(e.key, e.value, reason);
    }
  }

  // -------------------------------------------------------------------------
  // Gastos
  // -------------------------------------------------------------------------

  /// Guarda un gasto. Si es una compra de ingrediente, suma la cantidad al
  /// inventario y actualiza su precio por unidad. Al editar una compra, se
  /// deshace la anterior primero.
  Future<void> saveExpense(Expense e) async {
    final previous = expenses[e.id];
    if (previous != null && previous.isPurchase) {
      await _undoPurchase(previous);
    }
    if (e.isPurchase) {
      final ing = ingredients[e.ingredientId];
      final q = ing?.toStockUnit(e.qty, e.unit);
      if (ing != null && q != null) {
        await _moveStock(ing.id, q, 'Compra: ${e.description}',
            newCost: q > 0 ? e.amount / q : null);
      }
    }
    expenses[e.id] = e;
    await _storage.put('gastos', e.id, e.toMap());
    notifyListeners();
  }

  /// Registra las líneas revisadas de una factura como compras: cada una
  /// suma al inventario y queda como gasto. Si se compró una presentación a
  /// otro precio, se actualiza; las presentaciones nuevas se agregan al
  /// ingrediente. Recuerda cada descripción para la próxima factura.
  /// Devuelve las descripciones que no se pudieron registrar.
  Future<List<String>> importInvoice({
    required List<InvoicePurchase> rows,
    required DateTime date,
    String supplier = '',
    String number = '',
  }) async {
    final skipped = <String>[];
    for (final row in rows) {
      var ing = ingredients[row.ingredientId];
      if (ing == null || row.amount <= 0) {
        skipped.add(row.description);
        continue;
      }
      Presentation? pres;
      final perPack = row.packs > 0 ? (row.amount / row.packs).round() : row.amount;
      if (row.newPresentation != null) {
        pres = row.newPresentation!.copyWith(
            price: perPack,
            store: row.newPresentation!.store.isEmpty ? supplier : row.newPresentation!.store);
        ing = ing.copyWith(presentations: [...ing.presentations, pres]);
        await saveIngredient(ing);
      } else if (row.presentationId != null) {
        pres = ing.presentations.where((p) => p.id == row.presentationId).firstOrNull;
        if (pres != null && pres.price != perPack) {
          pres = pres.copyWith(price: perPack);
          ing = ing.copyWith(presentations: [
            for (final p in ing.presentations) p.id == pres.id ? pres : p,
          ]);
          await saveIngredient(ing);
        }
      }
      final qty = pres != null ? pres.qty * row.packs : row.qty;
      final unit = pres != null ? pres.unit : row.unit;
      if (qty <= 0 || ing.toStockUnit(qty, unit) == null) {
        skipped.add(row.description);
        continue;
      }
      await saveExpense(Expense(
        id: newId(),
        date: date,
        category: 'Ingredientes',
        description: number.isEmpty ? row.description : '${row.description} · Factura $number',
        amount: row.amount,
        supplier: supplier,
        ingredientId: ing.id,
        qty: qty,
        unit: unit,
      ));
      invoiceMatches[normalize(row.description)] = InvoiceMatch(ing.id, pres?.id);
    }
    await _saveSettings();
    notifyListeners();
    return skipped;
  }

  Future<void> deleteExpense(String id) async {
    final e = expenses[id];
    if (e == null) return;
    if (e.isPurchase) await _undoPurchase(e);
    expenses.remove(id);
    await _storage.delete('gastos', id);
    notifyListeners();
  }

  Future<void> _undoPurchase(Expense e) async {
    final ing = ingredients[e.ingredientId];
    final q = ing?.toStockUnit(e.qty, e.unit);
    if (ing == null || q == null) return;
    await _moveStock(ing.id, -q, 'Compra anulada: ${e.description}');
  }

  // -------------------------------------------------------------------------
  // Respaldo
  // -------------------------------------------------------------------------

  /// Todo el contenido, listo para guardarlo como archivo JSON. Al
  /// restaurarlo, ese momento queda como fecha del último respaldo.
  Map<String, dynamic> exportData({DateTime? at}) {
    final when = (at ?? DateTime.now()).toIso8601String();
    return {
      'app': 'keki_admin_web',
      'version': kBackupVersion,
      'exportado': when,
      'ajustes': {
        'negocio': businessName,
        'siguientePedido': _nextOrderNumber,
        'valorHora': costSettings.hourlyRate,
        'indirectos': costSettings.overheadRate,
        'ultimoRespaldo': when,
        'equivalencias': {for (final e in invoiceMatches.entries) e.key: e.value.toMap()},
      },
      'ingredientes': [for (final i in ingredients.values) i.toMap()],
      'movimientos': [for (final m in movements.values) m.toMap()],
      'recetas': [for (final r in recipes.values) r.toMap()],
      'productos': [for (final p in products.values) p.toMap()],
      'pedidos': [for (final o in orders.values) o.toMap()],
      'gastos': [for (final e in expenses.values) e.toMap()],
    };
  }

  /// Reemplaza TODO con el contenido de un respaldo. Lanza [FormatException]
  /// si el archivo no es un respaldo del panel.
  Future<void> importData(Map<String, dynamic> data) async {
    if (data['app'] != 'keki_admin_web') {
      throw const FormatException('El archivo no es un respaldo de Keki Admin');
    }
    final all = <String, Map<String, Map<String, dynamic>>>{
      for (final c in kCollections) c: {},
    };
    for (final c in kCollections.where((c) => c != 'ajustes')) {
      for (final raw in (data[c] as List? ?? const [])) {
        final doc = Map<String, dynamic>.from(raw as Map);
        all[c]![doc['id'] as String] = doc;
      }
    }
    all['ajustes']!['general'] =
        Map<String, dynamic>.from(data['ajustes'] as Map? ?? const {});
    _nextOrderNumber = 1;
    await _storage.replaceAll(all);
    _fill(all);
    notifyListeners();
  }

  /// Borra todo.
  Future<void> clearAll() async {
    _nextOrderNumber = 1;
    await _storage.clear();
    _fill({});
    notifyListeners();
  }

  /// Carga ingredientes, recetas, productos, pedidos y gastos de ejemplo.
  Future<void> loadSampleData() => importData(buildSampleData());
}
