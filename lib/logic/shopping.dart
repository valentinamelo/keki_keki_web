// Lista de compras: lo que falta para los pedidos de los próximos días (y
// para no bajar del mínimo), en paquetes de la presentación preferida y
// agrupado por lugar de compra. Funciones puras para poder probarlas.

import '../core/format.dart';
import '../core/units.dart';
import '../models/models.dart';
import 'costing.dart';

/// Lugar que se usa cuando no se sabe dónde comprar un ingrediente.
const String kNoPlace = 'Sin lugar definido';

/// Un ingrediente que hay que comprar.
class ShoppingItem {
  ShoppingItem(this.ingredient, this.needed, this.missing);

  final Ingredient ingredient;

  /// Lo que piden los pedidos del periodo, en la unidad del ingrediente.
  final double needed;

  /// Lo que falta comprar, en la unidad del ingrediente.
  final double missing;

  /// Presentación sugerida (la ★ o la más barata), si tiene.
  Presentation? get presentation => ingredient.costPresentation;

  /// Contenido de un paquete en la unidad del ingrediente.
  double? get _packQty {
    final p = presentation;
    return p == null ? null : ingredient.toStockUnit(p.qty, p.unit);
  }

  /// Paquetes a comprar (redondeado hacia arriba), o `null` sin presentación.
  int? get packs {
    final q = _packQty;
    return q == null || q <= 0 ? null : (missing / q - 1e-9).ceil();
  }

  /// Valor estimado: paquetes × precio, o lo que falta × costo por unidad.
  double get estimate {
    final n = packs;
    if (n != null) return n * presentation!.price.toDouble();
    return missing * ingredient.unitCost;
  }

  /// Dónde comprarlo: el de la presentación, el proveedor o «sin lugar».
  String get place {
    final store = presentation?.store.trim() ?? '';
    if (store.isNotEmpty) return store;
    final supplier = ingredient.supplier.trim();
    return supplier.isNotEmpty ? supplier : kNoPlace;
  }

  /// «2 × Nariño 2.500 g» o «1,2 kg».
  String get buyText {
    final n = packs;
    final p = presentation;
    if (n == null || p == null) return friendlyQty(missing, ingredient.unit);
    return '$n × ${[if (p.brand.isNotEmpty) p.brand, '${number(p.qty)} ${p.unit.symbol}'].join(' ')}';
  }
}

/// Lo que hay que comprar para los pedidos abiertos que se entregan antes
/// de [until] (incluidos los atrasados) y que todavía no descontaron su
/// inventario. Con [keepMinimum] también repone hasta el mínimo de cada
/// ingrediente. Ordenado por lugar y nombre.
List<ShoppingItem> shoppingList(
  Iterable<Order> orders,
  Map<String, Product> products,
  Map<String, Recipe> recipes,
  Map<String, Ingredient> ingredients, {
  required DateTime until,
  bool keepMinimum = true,
}) {
  final pending = orders.where(
      (o) => o.status.isOpen && !o.stockApplied && o.dueAt.isBefore(until));
  final needs = ingredientNeeds(pending, products, recipes, ingredients);
  final list = <ShoppingItem>[];
  for (final ing in ingredients.values) {
    final needed = needs[ing.id] ?? 0;
    final available = ing.stock < 0 ? 0 : ing.stock;
    final missing = needed + (keepMinimum ? ing.minStock : 0) - available;
    if (missing > 1e-9) list.add(ShoppingItem(ing, needed, missing));
  }
  list.sort((a, b) {
    // «Sin lugar» al final.
    final pa = a.place == kNoPlace ? '￿' : a.place.toLowerCase();
    final pb = b.place == kNoPlace ? '￿' : b.place.toLowerCase();
    final c = pa.compareTo(pb);
    return c != 0 ? c : a.ingredient.name.toLowerCase().compareTo(b.ingredient.name.toLowerCase());
  });
  return list;
}

/// Agrupa la lista por lugar de compra (conserva el orden).
Map<String, List<ShoppingItem>> byPlace(List<ShoppingItem> list) {
  final out = <String, List<ShoppingItem>>{};
  for (final i in list) {
    out.putIfAbsent(i.place, () => []).add(i);
  }
  return out;
}

/// Texto para mandar por WhatsApp.
String shoppingText(List<ShoppingItem> list, String business, String period) {
  final b = StringBuffer('🛒 Lista de compras · $business\n$period\n');
  var total = 0.0;
  for (final e in byPlace(list).entries) {
    b.writeln('\n*${e.key}*');
    for (final i in e.value) {
      b.writeln('• ${i.ingredient.name}: ${i.buyText} (${cop(i.estimate)})');
      total += i.estimate;
    }
  }
  b.write('\nTotal estimado: ${cop(total)}');
  return b.toString();
}
