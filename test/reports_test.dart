// Pruebas del reporte de ventas: periodo, productos, canales y días.

import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/logic/reports.dart';
import 'package:keki_admin_web/models/models.dart';

Order pedido(int n, DateTime due, List<OrderItem> items,
        {OrderStatus status = OrderStatus.entregado,
        OrderChannel channel = OrderChannel.whatsapp,
        int fee = 0}) =>
    Order(
      id: 'o$n',
      number: n,
      client: 'C$n',
      createdAt: due,
      dueAt: due,
      items: items,
      status: status,
      channel: channel,
      delivery: fee > 0,
      deliveryFee: fee,
    );

void main() {
  // Costos de hoy: torta $20.000, cupcakes $8.000; «gaseosa» no tiene receta.
  double? costo(OrderItem l) => {'torta': 20000.0, 'cup': 8000.0}[l.productId];

  const torta = OrderItem(productId: 'torta', name: 'Torta', qty: 1, unitPrice: 50000);
  const cups = OrderItem(productId: 'cup', name: 'Cupcakes x6', qty: 2, unitPrice: 21000);
  const libre = OrderItem(name: 'Vela', qty: 1, unitPrice: 2000);

  final nov = DateTime(2026, 11);
  final dic = DateTime(2026, 12);
  final pedidos = [
    // Martes 3 y sábado 7 de noviembre.
    pedido(1, DateTime(2026, 11, 3, 10), [torta, cups], fee: 6000),
    pedido(2, DateTime(2026, 11, 7, 15), [torta, libre], channel: OrderChannel.instagram),
    // No cuentan: sin entregar, cancelado o de otro mes.
    pedido(3, DateTime(2026, 11, 8), [torta], status: OrderStatus.listo),
    pedido(4, DateTime(2026, 11, 9), [torta], status: OrderStatus.cancelado),
    pedido(5, DateTime(2026, 12, 1), [torta]),
  ];

  test('cuenta solo los entregados del periodo', () {
    final r = salesReport(pedidos, nov, dic, costo);
    expect(r.orders, 2);
    expect(r.productRevenue, 50000 + 42000 + 50000 + 2000);
    expect(r.deliveryFees, 6000);
    expect(r.revenue, 150000);
    expect(r.averageTicket, 75000);
    expect(r.cost, 20000 + 16000 + 20000);
    // La vela no tiene costo: no entra en la ganancia ni en el margen.
    expect(r.revenueWithoutCost, 2000);
    expect(r.profit, 142000 - 56000);
    expect(r.margin, closeTo(86000 / 142000, 1e-9));
  });

  test('ordena los productos por la ganancia que dejan', () {
    final r = salesReport(pedidos, nov, dic, costo);
    expect(r.products.map((p) => p.name), ['Torta', 'Cupcakes x6', 'Vela']);
    final t = r.products.first;
    expect(t.units, 2);
    expect(t.revenue, 100000);
    expect(t.profit, 60000);
    expect(t.margin, 0.6);
    expect(r.products.last.cost, isNull);
    expect(r.products.last.margin, isNull);
  });

  test('agrupa por canal y por día de entrega', () {
    final r = salesReport(pedidos, nov, dic, costo);
    expect(r.byChannel[OrderChannel.whatsapp]!.orders, 1);
    expect(r.byChannel[OrderChannel.whatsapp]!.revenue, 98000);
    expect(r.byChannel[OrderChannel.instagram]!.revenue, 52000);
    expect(r.byWeekday[DateTime.tuesday]!.orders, 1);
    expect(r.byWeekday[DateTime.saturday]!.revenue, 52000);
    expect(r.byWeekday.containsKey(DateTime.sunday), isFalse);
  });

  test('si una venta de un producto no tiene costo, el producto queda sin margen', () {
    // La torta tiene costo en el primer pedido y no en el segundo: no se
    // mezcla, toda la torta queda sin costo y su costo anterior se retira.
    var llamadas = 0;
    double? soloLaPrimera(OrderItem l) =>
        l.productId == 'torta' && llamadas++ == 0 ? 20000 : null;
    final r = salesReport(pedidos.take(2), nov, dic, soloLaPrimera);
    final t = r.products.firstWhere((p) => p.key == 'torta');
    expect(t.cost, isNull);
    expect(r.cost, 0);
    expect(r.revenueWithoutCost, r.productRevenue);
    expect(r.margin, isNull);
  });

  test('un periodo sin ventas queda en cero', () {
    final r = salesReport(pedidos, DateTime(2025), DateTime(2026), costo);
    expect(r.orders, 0);
    expect(r.products, isEmpty);
    expect(r.averageTicket, 0);
    expect(r.margin, isNull);
  });
}
