// Facturas de compra: leer la factura electrónica de la DIAN (XML) o el texto
// de una foto (OCR), y sugerir a qué ingrediente y presentación corresponde
// cada línea. Todo es puro (sin interfaz) para poder probarlo; lo que se
// guarda lo decide la pantalla de revisión.

import 'package:xml/xml.dart';

import '../core/units.dart';
import '../models/models.dart';

/// Una línea de la factura.
class InvoiceLine {
  InvoiceLine({required this.description, this.qty = 1, this.unit, required this.amount});

  /// Texto tal como viene en la factura («HARINA TRIGO NARIÑO 2500G»).
  String description;

  /// Cantidad: paquetes o, si [unit] no es `null`, la medida (0,5 kg).
  double qty;

  /// Unidad cuando se vendió por peso o volumen (fruta a granel); `null` si
  /// son paquetes o unidades.
  Unit? unit;

  /// Valor total de la línea, con impuestos.
  int amount;
}

/// Lo que se leyó de una factura.
class ParsedInvoice {
  ParsedInvoice({
    this.supplier = '',
    this.number = '',
    this.date,
    this.total,
    List<InvoiceLine>? lines,
  }) : lines = lines ?? [];

  String supplier;
  String number;
  DateTime? date;

  /// Total que dice la factura (para comparar con la suma de las líneas).
  int? total;
  final List<InvoiceLine> lines;
}

// ---------------------------------------------------------------------------
// Factura electrónica (XML de la DIAN, UBL 2.1)
// ---------------------------------------------------------------------------

Iterable<XmlElement> _children(XmlElement e, String local) =>
    e.childElements.where((c) => c.name.local == local);

XmlElement? _child(XmlElement? e, String local) =>
    e == null ? null : _children(e, local).firstOrNull;

/// Texto del camino [path] de hijos directos («Item», «Description»).
String? _text(XmlElement? e, List<String> path) {
  var cur = e;
  for (final p in path) {
    cur = _child(cur, p);
  }
  final t = cur?.innerText.trim();
  return t == null || t.isEmpty ? null : t;
}

double _num(String? s) => double.tryParse((s ?? '').trim()) ?? 0;

/// Unidades de medida de la factura (UN/ECE) que se venden por peso o volumen.
const _measureCodes = {
  'GRM': Unit.g,
  'KGM': Unit.kg,
  'LBR': Unit.lb,
  'MLT': Unit.ml,
  'LTR': Unit.l,
  'MTR': Unit.m,
};

/// Lee una factura electrónica de la DIAN. Acepta el XML de la factura o el
/// «AttachedDocument» que llega al correo (que trae la factura adentro).
/// Lanza [FormatException] si no es una factura.
ParsedInvoice parseDianXml(String text) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(text.replaceFirst('﻿', ''));
  } on XmlException {
    throw const FormatException('El archivo no es un XML válido');
  }
  var invoice = doc.descendantElements.where((e) => e.name.local == 'Invoice').firstOrNull;
  if (invoice == null) {
    // AttachedDocument: la factura va como texto dentro de una descripción.
    for (final d in doc.descendantElements.where((e) => e.name.local == 'Description')) {
      final inner = d.innerText;
      if (inner.contains('<Invoice') || inner.contains(':Invoice')) {
        try {
          invoice = XmlDocument.parse(inner.trim())
              .descendantElements
              .where((e) => e.name.local == 'Invoice')
              .firstOrNull;
        } on XmlException {
          continue;
        }
        if (invoice != null) break;
      }
    }
  }
  if (invoice == null) {
    throw const FormatException('El XML no trae una factura electrónica');
  }

  final party = _child(_child(invoice, 'AccountingSupplierParty'), 'Party');
  final supplier = _text(party, ['PartyName', 'Name']) ??
      _text(party, ['PartyTaxScheme', 'RegistrationName']) ??
      _text(party, ['PartyLegalEntity', 'RegistrationName']) ??
      '';
  final result = ParsedInvoice(
    supplier: supplier,
    number: _text(invoice, ['ID']) ?? '',
    date: DateTime.tryParse(_text(invoice, ['IssueDate']) ?? ''),
    total: _text(invoice, ['LegalMonetaryTotal', 'PayableAmount']) == null
        ? null
        : _num(_text(invoice, ['LegalMonetaryTotal', 'PayableAmount'])).round(),
  );
  for (final line in _children(invoice, 'InvoiceLine')) {
    final qtyEl = _child(line, 'InvoicedQuantity');
    final qty = _num(qtyEl?.innerText);
    final unit = _measureCodes[qtyEl?.getAttribute('unitCode')?.toUpperCase()];
    final base = _num(_text(line, ['LineExtensionAmount']));
    // El IVA (u otro impuesto) de la línea también se paga.
    final tax = _children(line, 'TaxTotal')
        .fold(0.0, (s, t) => s + _num(_text(t, ['TaxAmount'])));
    final description = _text(line, ['Item', 'Description']) ??
        _text(line, ['Item', 'Name']) ??
        'Producto sin nombre';
    result.lines.add(InvoiceLine(
      description: description,
      qty: qty <= 0 ? 1 : qty,
      unit: unit,
      amount: (base + tax).round(),
    ));
  }
  return result;
}

// ---------------------------------------------------------------------------
// Texto de una foto (OCR)
// ---------------------------------------------------------------------------

/// Palabras de líneas que no son productos (totales, pagos, datos legales).
const _skipWords = [
  'total', 'subtotal', 'iva', 'impuesto', 'cambio', 'efectivo', 'tarjeta',
  'nit', 'factura', 'fecha', 'hora', 'resolucion', 'cajero', 'gracias',
  'pago', 'recibido', 'devuelta', 'vueltas', 'debito', 'credito', 'cufe',
  'regimen', 'direccion', 'telefono', 'articulos', 'items',
  // «caja» y «base» no: son empaques (Caja 22 cm, Base icopor).
];

/// Valor al final de una línea: «8.800», «$ 17,600», «8800.00».
final _amountAtEnd = RegExp(r'\$?\s*(\d{1,3}(?:[.,]\d{3})+|\d{3,7})(?:[.,]\d{2})?\s*[a-zA-Z]?\s*$');

/// Cantidad al comienzo o como «2 X 4.400» / «2 UN».
final _qtyTimes = RegExp(r'(?:^|\s)(\d{1,3}(?:[.,]\d+)?)\s*(?:x|un|und|unid)\s', caseSensitive: false);

int _money(String s) => int.tryParse(s.replaceAll(RegExp(r'[.,]'), '')) ?? 0;

/// Interpreta el texto leído de la foto de un recibo. Es aproximado: la
/// pantalla de revisión deja corregir todo.
ParsedInvoice parseReceiptText(String text) {
  final result = ParsedInvoice();
  final lines = text
      .split(RegExp(r'\r?\n'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  // El nombre del negocio suele ser la primera línea con letras.
  for (final l in lines.take(4)) {
    if (RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñ]{3,}').hasMatch(l) && !_isSkip(l)) {
      result.supplier = l;
      break;
    }
  }
  final date = RegExp(r'(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})').firstMatch(text);
  if (date != null) {
    var y = int.parse(date.group(3)!);
    if (y < 100) y += 2000;
    final d = DateTime.tryParse(
        '$y-${date.group(2)!.padLeft(2, '0')}-${date.group(1)!.padLeft(2, '0')}');
    if (d != null && d.month == int.parse(date.group(2)!)) result.date = d;
  }

  String? pending; // descripción en una línea y el valor en la siguiente
  for (final raw in lines) {
    final m = _amountAtEnd.firstMatch(raw);
    final words = normalize(raw);
    if (_isSkip(raw)) {
      if (m != null && RegExp(r'\btotal\b').hasMatch(words) && !words.contains('subtotal')) {
        result.total = _money(m.group(1)!);
      }
      pending = null;
      continue;
    }
    if (m == null) {
      pending = RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñ]{3,}').hasMatch(raw) ? raw : null;
      continue;
    }
    final amount = _money(m.group(1)!);
    if (amount < 50) continue;
    var desc = raw.substring(0, m.start).trim();
    var qty = 1.0;
    final q = _qtyTimes.firstMatch(' $desc ');
    if (q != null) {
      qty = double.tryParse(q.group(1)!.replaceAll(',', '.')) ?? 1;
      desc = (' $desc ').replaceRange(q.start, q.end, ' ').trim();
    }
    // Quita códigos de barras y precios unitarios sueltos.
    desc = desc
        .replaceAll(RegExp(r'^\d{5,}\s*'), '')
        .replaceAll(RegExp(r'\$?\s*\d{1,3}(?:[.,]\d{3})+\s*$'), '')
        .trim();
    if (!RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñ]{3,}').hasMatch(desc)) {
      if (pending == null) continue;
      desc = pending;
    }
    pending = null;
    result.lines.add(InvoiceLine(description: desc, qty: qty <= 0 ? 1 : qty, amount: amount));
  }
  return result;
}

bool _isSkip(String line) {
  final words = normalize(line).split(' ');
  return words.any(_skipWords.contains);
}

// ---------------------------------------------------------------------------
// Sugerencias: qué ingrediente y presentación es cada línea
// ---------------------------------------------------------------------------

/// Minúsculas, sin tildes ni signos, espacios simples: para comparar textos.
String normalize(String s) {
  const from = 'áàäâéèëêíìïîóòöôúùüûñç';
  const to = 'aaaaeeeeiiiioooouuuunc';
  final lower = s.toLowerCase();
  final b = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9.,]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Tamaño del paquete escrito en la descripción: «2500G», «1 KG», «X30»,
/// «500ML». `null` si no lo dice.
({double qty, Unit unit})? sizeFromText(String description) {
  final t = normalize(description);
  final m = RegExp(
          r'(\d+(?:[.,]\d+)?)\s*(kgs?|kilos?|k|grs?|gramos|g|ml|cc|lts?|litros?|l|lbs?|libras?|und|unid|unidades|un|m|mts?|metros)\b')
      .allMatches(t)
      .lastOrNull;
  if (m != null) {
    final qty = double.tryParse(m.group(1)!.replaceAll(',', '.')) ?? 0;
    final u = switch (m.group(2)!) {
      'kg' || 'kgs' || 'kilo' || 'kilos' || 'k' => Unit.kg,
      'g' || 'gr' || 'grs' || 'gramos' => Unit.g,
      'ml' || 'cc' => Unit.ml,
      'l' || 'lt' || 'lts' || 'litro' || 'litros' => Unit.l,
      'lb' || 'lbs' || 'libra' || 'libras' => Unit.lb,
      'm' || 'mt' || 'mts' || 'metros' => Unit.m,
      _ => Unit.unidad,
    };
    if (qty > 0) return (qty: qty, unit: u);
  }
  final x = RegExp(r'\bx\s*(\d+)\b').firstMatch(t);
  if (x != null) {
    final qty = double.tryParse(x.group(1)!) ?? 0;
    if (qty > 0) return (qty: qty, unit: Unit.unidad);
  }
  return null;
}

/// A qué ingrediente (y presentación) corresponde una descripción.
class InvoiceMatch {
  const InvoiceMatch(this.ingredientId, [this.presentationId]);

  final String ingredientId;
  final String? presentationId;

  Map<String, dynamic> toMap() =>
      {'ingredienteId': ingredientId, 'presentacionId': presentationId};

  factory InvoiceMatch.fromMap(Map<String, dynamic> m) =>
      InvoiceMatch(m['ingredienteId'] as String? ?? '', m['presentacionId'] as String?);
}

/// ¿La palabra del nombre aparece en la descripción, aunque esté abreviada
/// («har» por harina)?
bool _wordIn(String word, List<String> tokens) => tokens.any((t) =>
    t == word ||
    (t.length >= 3 && word.startsWith(t)) ||
    (word.length >= 4 && t.startsWith(word.substring(0, 4))));

/// Sugiere el ingrediente y la presentación de [description]: primero lo que
/// ya se corrigió antes ([memory], por descripción normalizada); si no, por
/// las palabras del nombre, la marca y el tamaño. `null` si no se parece a
/// ninguno.
InvoiceMatch? suggestMatch(
  String description,
  Map<String, Ingredient> ingredients,
  Map<String, InvoiceMatch> memory,
) {
  final key = normalize(description);
  final known = memory[key];
  if (known != null && ingredients.containsKey(known.ingredientId)) {
    final ing = ingredients[known.ingredientId]!;
    final pres = ing.presentations.any((p) => p.id == known.presentationId)
        ? known.presentationId
        : null;
    return InvoiceMatch(ing.id, pres);
  }

  final tokens = key.split(' ');
  Ingredient? best;
  var bestScore = 0.0;
  for (final ing in ingredients.values) {
    final words = normalize(ing.name).split(' ').where((w) => w.length >= 3).toList();
    if (words.isEmpty) continue;
    final hits = words.where((w) => _wordIn(w, tokens)).length;
    if (hits == 0) continue;
    var score = hits / words.length;
    // Una marca suya en la descripción también cuenta.
    if (ing.presentations.any((p) =>
        p.brand.trim().isNotEmpty && key.contains(normalize(p.brand)))) {
      score += 0.5;
    }
    final better = score > bestScore ||
        (score == bestScore && best != null && ing.name.length > best.name.length);
    if (score >= 0.5 && better) {
      best = ing;
      bestScore = score;
    }
  }
  if (best == null) return null;
  return InvoiceMatch(best.id, suggestPresentation(description, best));
}

/// Presentación de [ing] que corresponde a [description]: la de su marca y
/// su tamaño. Si el ingrediente tiene una sola y la descripción no dice el
/// tamaño, esa. `null` si ninguna encaja.
String? suggestPresentation(String description, Ingredient ing) {
  final key = normalize(description);
  final size = sizeFromText(description);
  Presentation? pres;
  var presScore = 0;
  for (final p in ing.presentations) {
    var s = 0;
    if (p.brand.trim().isNotEmpty && key.contains(normalize(p.brand))) s += 2;
    if (size != null && _sameSize(p.qty, p.unit, size.qty, size.unit)) s += 2;
    if (s > presScore) {
      pres = p;
      presScore = s;
    }
  }
  if (pres == null && ing.presentations.length == 1 && size == null) {
    pres = ing.presentations.first;
  }
  return pres?.id;
}

/// Palabras que no son marca.
const _notBrand = {'de', 'la', 'el', 'los', 'las', 'x', 'und', 'un', 'por', 'con', 'sin', 'y'};

/// Marca probable en [description]: las palabras que no son del nombre del
/// ingrediente ni del tamaño («AREQUIPE ALPINA 500G» → «Alpina»).
String guessBrand(String description, String ingredientName) {
  final nameWords = normalize(ingredientName).split(' ').where((w) => w.length >= 3).toList();
  final words = <String>[];
  for (final raw in description.split(RegExp(r'\s+'))) {
    final n = normalize(raw);
    if (n.isEmpty || RegExp(r'\d').hasMatch(n) || _notBrand.contains(n)) continue;
    if (nameWords.any((w) => _wordIn(w, [n]))) continue;
    words.add(raw);
    if (words.length == 2) break;
  }
  return words
      .map((w) => w.length <= 1 ? w : w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');
}

/// Nombre sugerido para un ingrediente nuevo: la descripción sin el tamaño,
/// con mayúscula inicial («HARINA INTEGRAL 1000G» → «Harina integral»).
String guessIngredientName(String description) {
  final words = description
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && !RegExp(r'\d').hasMatch(w) && normalize(w) != 'x')
      .take(3)
      .join(' ')
      .toLowerCase();
  return words.isEmpty ? description : words[0].toUpperCase() + words.substring(1);
}

bool _sameSize(double q1, Unit u1, double q2, Unit u2) {
  if (!canConvert(u1, u2)) return false;
  return (convert(q1, u1, u2) - q2).abs() < 1e-6 * (q2.abs() + 1);
}

/// Línea de factura ya revisada: qué ingrediente es y cuánto entró.
class InvoicePurchase {
  InvoicePurchase({
    required this.description,
    required this.amount,
    required this.ingredientId,
    this.presentationId,
    this.newPresentation,
    this.packs = 1,
    this.qty = 0,
    this.unit = Unit.g,
  });

  /// Descripción de la factura (también se recuerda para la próxima vez).
  final String description;
  final int amount;
  final String ingredientId;

  /// Presentación existente que se compró (`null` si es otra cantidad).
  final String? presentationId;

  /// Presentación nueva que se agrega al ingrediente (su precio se calcula).
  final Presentation? newPresentation;

  /// Paquetes comprados de la presentación.
  final double packs;

  /// Cantidad comprada cuando no es una presentación (0,5 kg de fresas).
  final double qty;
  final Unit unit;
}
