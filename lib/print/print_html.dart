// Páginas HTML para imprimir: comandas, lista de producción y recetas.
// Se abren en una pestaña nueva y se imprimen solas (también sirven para
// guardar como PDF desde el diálogo de impresión).

import '../core/format.dart';
import '../core/units.dart';
import '../data/store.dart';
import '../logic/costing.dart';
import '../logic/shopping.dart';
import '../models/models.dart';

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _page(String title, String body, {bool ticket = false}) => '''
<!DOCTYPE html>
<html lang="es"><head><meta charset="utf-8"><title>${_esc(title)}</title>
<style>
  * { box-sizing: border-box; }
  body { font-family: -apple-system, "Segoe UI", Roboto, Arial, sans-serif;
         color: #222; margin: 24px auto; max-width: ${ticket ? '360px' : '760px'};
         font-size: ${ticket ? '14px' : '13px'}; }
  h1 { font-size: 20px; margin: 0 0 4px; }
  h2 { font-size: 15px; margin: 18px 0 6px; border-bottom: 1px solid #ccc; padding-bottom: 4px; }
  .muted { color: #666; }
  .big { font-size: 26px; font-weight: 700; }
  table { width: 100%; border-collapse: collapse; }
  td, th { text-align: left; padding: 5px 4px; border-bottom: 1px dashed #ddd; vertical-align: top; }
  th { font-size: 11px; text-transform: uppercase; color: #666; }
  .num { text-align: right; white-space: nowrap; }
  .note { font-style: italic; color: #444; }
  .short { color: #b00; font-weight: 700; }
  .sub { padding-top: 10px; }
  .box { border: 2px solid #222; border-radius: 8px; padding: 10px 12px; margin: 10px 0; }
  .comanda { page-break-after: always; }
  .comanda:last-child { page-break-after: auto; }
  pre { white-space: pre-wrap; font-family: inherit; }
  @media print { body { margin: 0 auto; } }
</style></head>
<body>$body
<script>window.onload = () => setTimeout(() => window.print(), 300);</script>
</body></html>''';

/// Una comanda: lo que la cocina necesita para preparar el pedido.
String _comandaBody(Order o, AppStore store) {
  final b = StringBuffer()
    ..writeln('<div class="comanda">')
    ..writeln('<div class="muted">${_esc(store.businessName)} · Comanda</div>')
    ..writeln('<div class="big">Pedido #${o.number}</div>')
    ..writeln('<div class="box"><b>Entrega:</b> ${_esc(relativeDay(o.dueAt))} '
        '${_esc(shortDate(o.dueAt))} · ${_esc(clock(o.dueAt))}<br>'
        '<b>${o.delivery ? 'Domicilio' : 'Recoge en tienda'}</b>'
        '${o.delivery && o.address.isNotEmpty ? ': ${_esc(o.address)}' : ''}</div>')
    ..writeln('<div><b>Cliente:</b> ${_esc(o.client)}'
        '${o.phone.isNotEmpty ? ' · ${_esc(o.phone)}' : ''}</div>')
    ..writeln('<h2>Productos</h2><table>');
  for (final i in o.items) {
    b.writeln('<tr><td class="num"><b>${i.qty}×</b></td><td><b>${_esc(i.name)}</b>'
        '${i.choices.isNotEmpty ? '<div><b>${_esc(i.choicesText)}</b></div>' : ''}'
        '${i.notes.isNotEmpty ? '<div class="note">${_esc(i.notes)}</div>' : ''}</td></tr>');
  }
  b.writeln('</table>');
  if (o.notes.isNotEmpty) {
    b.writeln('<h2>Notas</h2><div class="note">${_esc(o.notes)}</div>');
  }
  // Todo lo que lleva cada producto, ya multiplicado por la cantidad: su
  // receta, lo que lleva además (caja, blonda, chantilly…) y las opciones
  // escogidas. Las recetas usadas dentro se abren con sus ingredientes.
  final recipeLines = StringBuffer();
  for (final i in o.items) {
    final p = store.products[i.productId];
    if (p == null) continue;
    final r = store.recipes[p.recipeId];
    final hasMore = p.components.isNotEmpty || i.choices.isNotEmpty;
    if (r == null && !hasMore) continue;
    if (r != null) {
      final portions = p.portions * i.qty;
      recipeLines.writeln('<tr><td colspan="2"><b>${_esc(r.name)}</b> · '
          '${number(portions)} porciones (${_esc(i.name)})</td></tr>');
      _scaledRows(recipeLines, store.scaled(r, portions), store, 0);
    } else {
      recipeLines.writeln('<tr><td colspan="2"><b>${_esc(i.name)}</b></td></tr>');
    }
    if (p.components.isNotEmpty) {
      recipeLines.writeln('<tr><td colspan="2" class="sub"><b>Lleva además</b>'
          '${i.qty > 1 ? ' (para ${i.qty})' : ''}</td></tr>');
      for (final c in p.components) {
        _fixedRow(recipeLines, c.isRecipe ? c.recipeId : null,
            c.isRecipe ? null : c.ingredientId, c.qty * i.qty, c.unit, null, store);
      }
    }
    final chosen = i.choices.where((c) => c.recipeId != null || c.ingredientId != null);
    if (chosen.isNotEmpty) {
      recipeLines.writeln('<tr><td colspan="2" class="sub"><b>Opciones escogidas</b>'
          '${i.qty > 1 ? ' (para ${i.qty})' : ''}</td></tr>');
      for (final c in chosen) {
        _fixedRow(recipeLines, c.recipeId, c.ingredientId, c.qty * i.qty, c.unit,
            '${c.group}: ${c.option}', store);
      }
    }
  }
  if (recipeLines.isNotEmpty) {
    b.writeln('<h2>Para preparar</h2><table>$recipeLines</table>');
  }
  b.writeln('<h2>Cobro</h2><table>'
      '<tr><td>Total</td><td class="num">${cop(o.total)}</td></tr>'
      '<tr><td>Abonado</td><td class="num">${cop(o.deposit)}</td></tr>'
      '<tr><td><b>Por cobrar</b></td><td class="num"><b>${cop(o.balance)}</b></td></tr>'
      '</table></div>');
  return b.toString();
}

/// Filas de una receta escalada. Las recetas usadas dentro (el chantilly en
/// una torta) se abren debajo con sus ingredientes, con sangría.
void _scaledRows(StringBuffer out, List<ScaledItem> items, AppStore store, int depth,
    [Set<String> path = const {}]) {
  final pad = depth == 0 ? '' : ' style="padding-left:${depth * 16}px"';
  for (final s in items) {
    out.writeln('<tr><td$pad>${s.isRecipe ? '<b>${_esc(s.name)}</b>' : _esc(s.name)}</td>'
        '<td class="num">${_esc(s.qtyText)}</td></tr>');
    final sub = s.recipe;
    if (s.isRecipe && sub != null && s.batches != null && !path.contains(sub.id)) {
      _scaledRows(out, store.scaled(sub, sub.portions * s.batches!), store, depth + 1,
          {...path, sub.id});
    }
  }
}

/// Una cantidad fija de una receta o de un ingrediente (lo que lleva además,
/// una opción escogida). [label] reemplaza el nombre («Relleno: Arequipe»).
void _fixedRow(StringBuffer out, String? recipeId, String? ingredientId, double qty,
    Unit unit, String? label, AppStore store) {
  final item = RecipeItem(
    ingredientId: ingredientId ?? '',
    recipeId: recipeId,
    qty: qty,
    unit: unit,
  );
  final sub = recipeId == null ? null : store.recipes[recipeId];
  final name = label ??
      (recipeId != null
          ? sub?.name ?? 'Receta borrada'
          : store.ingredients[ingredientId]?.name ?? 'Ingrediente borrado');
  out.writeln('<tr><td>${recipeId != null ? '<b>${_esc(name)}</b>' : _esc(name)}</td>'
      '<td class="num">${_esc(qtyLabel(item, qty))}</td></tr>');
  final batches = sub == null ? null : recipeBatches(sub, qty, unit);
  if (sub != null && batches != null) {
    _scaledRows(out, store.scaled(sub, sub.portions * batches), store, 1, {sub.id});
  }
}

/// Comanda de un pedido (o de varios, una por página).
String comandasHtml(List<Order> orders, AppStore store) => _page(
      orders.length == 1 ? 'Comanda #${orders.first.number}' : 'Comandas',
      orders.map((o) => _comandaBody(o, store)).join('\n'),
      ticket: true,
    );

/// Lista de producción de [day]: pedidos e ingredientes totales vs. stock.
String productionHtml(DateTime day, List<Order> orders, AppStore store) {
  final needs = ingredientNeeds(
      orders, store.products, store.recipes, store.ingredients);
  // Lo que falta comprar se compara con lo que aún no se descontó.
  final pending = ingredientNeeds(orders.where((o) => !o.stockApplied),
      store.products, store.recipes, store.ingredients);
  final b = StringBuffer()
    ..writeln('<h1>Producción · ${_esc(relativeDay(day))} ${_esc(shortDate(day))}</h1>')
    ..writeln('<div class="muted">${_esc(store.businessName)} · '
        '${orders.length} pedido${orders.length == 1 ? '' : 's'}</div>')
    ..writeln('<h2>Pedidos</h2><table><tr><th>#</th><th>Hora</th><th>Cliente</th><th>Productos</th></tr>');
  for (final o in orders) {
    final items = o.items
        .map((i) => '${i.qty}× ${_esc(i.name)}'
            '${i.choices.isNotEmpty ? ' · ${_esc(i.choicesText)}' : ''}'
            '${i.notes.isNotEmpty ? ' <span class="note">(${_esc(i.notes)})</span>' : ''}')
        .join('<br>');
    b.writeln('<tr><td>${o.number}</td><td>${_esc(clock(o.dueAt))}</td>'
        '<td>${_esc(o.client)}</td><td>$items</td></tr>');
  }
  b.writeln('</table>');
  if (needs.isNotEmpty) {
    b.writeln('<h2>Ingredientes necesarios</h2><table>'
        '<tr><th>Ingrediente</th><th class="num">Necesario</th>'
        '<th class="num">En stock</th><th class="num">Falta</th></tr>');
    final rows = needs.entries.toList()
      ..sort((a, c) => (store.ingredients[a.key]?.name ?? '')
          .compareTo(store.ingredients[c.key]?.name ?? ''));
    for (final e in rows) {
      final ing = store.ingredients[e.key]!;
      final missing = (pending[e.key] ?? 0) - ing.stock;
      b.writeln('<tr><td>${_esc(ing.name)}</td>'
          '<td class="num">${_esc(friendlyQty(e.value, ing.unit))}</td>'
          '<td class="num">${_esc(friendlyQty(ing.stock, ing.unit))}</td>'
          '<td class="num ${missing > 0 ? 'short' : ''}">'
          '${missing > 0 ? _esc(friendlyQty(missing, ing.unit)) : '—'}</td></tr>');
    }
    b.writeln('</table>');
  }
  return _page('Producción ${shortDate(day)}', b.toString());
}

/// Receta escalada a [portions] porciones.
String recipeHtml(Recipe r, double portions, AppStore store) {
  final b = StringBuffer()
    ..writeln('<h1>${_esc(r.name)}</h1>')
    ..writeln('<div class="muted">${number(portions)} porciones'
        '${portions != r.portions ? ' (receta original: ${r.portions})' : ''}'
        '${r.yieldNote.isNotEmpty ? ' · ${_esc(r.yieldNote)}' : ''}</div>')
    ..writeln('<h2>Ingredientes</h2><table>');
  final subs = <Recipe>[];
  for (final s in store.scaled(r, portions)) {
    final grams = s.ingredient?.convertQty(s.qty, s.unit, Unit.g);
    final extra = s.unit.dimension == Dimension.volumen && grams != null
        ? ' <span class="muted">(${_esc(friendlyQty(grams, Unit.g))})</span>'
        : '';
    final sub = s.recipe;
    if (sub != null && !subs.contains(sub)) subs.add(sub);
    b.writeln('<tr><td>${_esc(s.name)}${sub != null ? ' <span class="muted">(receta, abajo)</span>' : ''}</td>'
        '<td class="num">${_esc(s.qtyText)}$extra</td></tr>');
  }
  b.writeln('</table>');
  if (r.steps.isNotEmpty) {
    b.writeln('<h2>Preparación</h2><pre>${_esc(r.steps)}</pre>');
  }
  if (r.notes.isNotEmpty) {
    b.writeln('<h2>Notas</h2><pre>${_esc(r.notes)}</pre>');
  }
  // Las recetas usadas dentro, con las cantidades que hacen falta.
  for (final sub in subs) {
    final s = store.scaled(r, portions).firstWhere((x) => x.recipe == sub);
    final batches = s.batches;
    if (batches == null) continue;
    b.writeln('<h2>${_esc(sub.name)} <span class="muted">'
        '(${number(batches)} ${batches == 1 ? 'tanda' : 'tandas'})</span></h2><table>');
    for (final x in store.scaled(sub, sub.portions * batches)) {
      b.writeln('<tr><td>${_esc(x.name)}</td><td class="num">${_esc(x.qtyText)}</td></tr>');
    }
    b.writeln('</table>');
    if (sub.steps.isNotEmpty) b.writeln('<pre>${_esc(sub.steps)}</pre>');
  }
  return _page(r.name, b.toString());
}

/// Lista de compras agrupada por lugar, con casillas para marcar.
String shoppingHtml(List<ShoppingItem> list, String business, String period) {
  final b = StringBuffer()
    ..writeln('<h1>Lista de compras</h1>')
    ..writeln('<div class="muted">${_esc(business)} · ${_esc(period)}</div>');
  var total = 0.0;
  for (final e in byPlace(list).entries) {
    final sub = e.value.fold(0.0, (s, i) => s + i.estimate);
    total += sub;
    b.writeln('<h2>${_esc(e.key)} <span class="muted">· ${cop(sub)}</span></h2><table>');
    for (final i in e.value) {
      b.writeln('<tr><td style="width:22px">☐</td>'
          '<td>${_esc(i.ingredient.name)}</td>'
          '<td><b>${_esc(i.buyText)}</b></td>'
          '<td class="num">${cop(i.estimate)}</td></tr>');
    }
    b.writeln('</table>');
  }
  b.writeln('<p class="num"><b>Total estimado: ${cop(total)}</b></p>');
  return _page('Lista de compras', b.toString());
}
