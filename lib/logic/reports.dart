// Reportes de ventas: qué se vendió en un periodo, cuánto dejó cada
// producto, por qué canal llegaron los pedidos y qué días se entrega más.
// Funciones puras (sin interfaz) para poder probarlas.

import '../models/models.dart';

/// Ventas de un producto en el periodo.
class ProductSales {
  ProductSales(this.key, this.name);

  /// Id del producto, o `nombre:` más el nombre si la línea no tenía producto.
  final String key;
  final String name;
  int units = 0;
  int revenue = 0;

  /// Costo de lo vendido; `null` si no se puede calcular (producto sin
  /// receta o borrado del catálogo).
  double? cost = 0;

  double? get profit => cost == null ? null : revenue - cost!;
  double? get margin => cost == null || revenue <= 0 ? null : profit! / revenue;
}

/// Pedidos y ventas de un grupo (un canal, un día de la semana).
class GroupSales {
  int orders = 0;
  int revenue = 0;
}

/// Resumen de ventas de un periodo.
class SalesReport {
  SalesReport._();

  /// Pedidos entregados que entran en el reporte.
  int orders = 0;

  /// Lo que se cobró por los productos (sin domicilios).
  int productRevenue = 0;

  /// Lo que se cobró por domicilios.
  int deliveryFees = 0;

  /// Costo de lo vendido que se pudo calcular.
  double cost = 0;

  /// Ventas de productos cuyo costo no se conoce (no entran en el margen).
  int revenueWithoutCost = 0;

  /// Productos, del que más ganancia dejó al que menos (los que no tienen
  /// costo van al final, por ventas).
  final List<ProductSales> products = [];

  final Map<OrderChannel, GroupSales> byChannel = {};

  /// Día de la semana (1 = lunes … 7 = domingo) → pedidos y ventas.
  final Map<int, GroupSales> byWeekday = {};

  int get revenue => productRevenue + deliveryFees;

  /// Ganancia bruta de los productos con costo conocido.
  double get profit => productRevenue - revenueWithoutCost - cost;

  /// Margen sobre las ventas con costo conocido, o `null` si no hay.
  double? get margin {
    final base = productRevenue - revenueWithoutCost;
    return base <= 0 ? null : profit / base;
  }

  /// Valor promedio de un pedido.
  double get averageTicket => orders == 0 ? 0 : revenue / orders;
}

/// Arma el reporte con los pedidos **entregados** de [orders] cuya entrega
/// cae entre [from] (incluido) y [to] (excluido). [unitCost] da el costo de
/// una unidad de la línea (producto y opciones escogidas, con los precios de
/// hoy) o `null` si no se sabe.
SalesReport salesReport(
  Iterable<Order> orders,
  DateTime from,
  DateTime to,
  double? Function(OrderItem line) unitCost,
) {
  final r = SalesReport._();
  final byKey = <String, ProductSales>{};
  for (final o in orders) {
    if (o.status != OrderStatus.entregado) continue;
    if (o.dueAt.isBefore(from) || !o.dueAt.isBefore(to)) continue;
    r.orders++;
    r.deliveryFees += o.deliveryFee;
    final channel = r.byChannel.putIfAbsent(o.channel, GroupSales.new);
    final weekday = r.byWeekday.putIfAbsent(o.dueAt.weekday, GroupSales.new);
    channel.orders++;
    weekday.orders++;
    channel.revenue += o.total;
    weekday.revenue += o.total;

    for (final line in o.items) {
      final key = line.productId ?? 'nombre:${line.name.trim().toLowerCase()}';
      final p = byKey.putIfAbsent(key, () => ProductSales(key, line.name));
      p.units += line.qty;
      p.revenue += line.subtotal;
      r.productRevenue += line.subtotal;
      final c = line.productId == null ? null : unitCost(line);
      if (c == null || p.cost == null) {
        // Si alguna venta no tiene costo, el producto queda sin margen.
        if (p.cost != null) r.revenueWithoutCost += p.revenue - line.subtotal;
        if (p.cost != null) r.cost -= p.cost!;
        p.cost = null;
        r.revenueWithoutCost += line.subtotal;
      } else {
        p.cost = p.cost! + c * line.qty;
        r.cost += c * line.qty;
      }
    }
  }
  r.products
    ..addAll(byKey.values)
    ..sort((a, b) {
      if (a.profit == null || b.profit == null) {
        if (a.profit != null) return -1;
        if (b.profit != null) return 1;
        return b.revenue.compareTo(a.revenue);
      }
      return b.profit!.compareTo(a.profit!);
    });
  return r;
}
