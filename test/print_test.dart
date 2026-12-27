// Comanda impresa: «Para preparar» trae todo lo que lleva el pedido.

import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/data/storage.dart';
import 'package:keki_admin_web/data/store.dart';
import 'package:keki_admin_web/models/models.dart';
import 'package:keki_admin_web/print/print_html.dart';

Future<AppStore> sampleStore() async {
  final store = AppStore(MemoryStorage());
  await store.load();
  await store.loadSampleData();
  return store;
}

/// Lo que va después de «Para preparar» y antes de «Cobro».
String toPrepare(String html) =>
    html.substring(html.indexOf('Para preparar'), html.indexOf('<h2>Cobro</h2>'));

void main() {
  test('la comanda incluye lo que lleva además y las opciones escogidas', () async {
    final store = await sampleStore();
    // El pedido de ejemplo con torta de chocolate, relleno y cubierta.
    final o = store.orders.values
        .firstWhere((o) => o.items.any((i) => i.choices.isNotEmpty && i.productId == 'p-choc-12'));
    final html = toPrepare(comandasHtml([o], store));

    expect(html, contains('Lleva además'));
    expect(html, contains('Caja para torta'));
    expect(html, contains(store.ingredients['i-base']!.name));
    expect(html, contains('Opciones escogidas'));
    expect(html, contains('Cubierta: Chantilly'));
    // La cubierta es una receta: sus ingredientes salen debajo, con sangría.
    final chantilly = store.recipes['r-chantilly']!;
    final firstIngredient = store.ingredients[chantilly.items.first.ingredientId]!.name;
    expect(html, contains('padding-left:16px">$firstIngredient'));
  });

  test('una receta usada dentro de otra se abre con sus ingredientes', () async {
    final store = await sampleStore();
    final o = await store.saveOrder(Order(
      id: newId(),
      number: 0,
      client: 'Prueba',
      createdAt: DateTime(2026, 12, 17),
      dueAt: DateTime(2026, 12, 18),
      items: const [OrderItem(productId: 'p-vain-12', name: 'Torta de vainilla', qty: 2, unitPrice: 35000)],
    ));
    final html = toPrepare(comandasHtml([o], store));
    final chantilly = store.recipes['r-chantilly']!;
    expect(html, contains('<b>${chantilly.name}</b>'));
    // 2 tortas × 250 g de chantilly: ingredientes para 500 g, con sangría.
    expect(html, contains('padding-left:16px'));
    expect(html, contains('(para 2)'), reason: 'caja y base para las 2 tortas');
    expect('Caja para torta'.allMatches(html).length, 1);
    expect(html, contains('<td class="num">2 und</td>'));
  });
}
