// Pruebas de facturas: XML de la DIAN, texto de una foto, tamaños,
// sugerencias de ingrediente y registro de las compras.

import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/core/units.dart';
import 'package:keki_admin_web/data/storage.dart';
import 'package:keki_admin_web/data/store.dart';
import 'package:keki_admin_web/logic/invoice.dart';
import 'package:keki_admin_web/models/models.dart';

/// Factura electrónica mínima con la forma de las de la DIAN (UBL 2.1).
const _invoice = '''<?xml version="1.0" encoding="UTF-8"?>
<Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"
  xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"
  xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2">
  <cbc:ID>SETP990001234</cbc:ID>
  <cbc:IssueDate>2026-12-05</cbc:IssueDate>
  <cac:AccountingSupplierParty><cac:Party>
    <cac:PartyName><cbc:Name>INSUMOS LA PASTELERA SAS</cbc:Name></cac:PartyName>
  </cac:Party></cac:AccountingSupplierParty>
  <cac:LegalMonetaryTotal><cbc:PayableAmount currencyID="COP">33970.00</cbc:PayableAmount></cac:LegalMonetaryTotal>
  <cac:InvoiceLine>
    <cbc:ID>1</cbc:ID>
    <cbc:InvoicedQuantity unitCode="94">2</cbc:InvoicedQuantity>
    <cbc:LineExtensionAmount currencyID="COP">17600.00</cbc:LineExtensionAmount>
    <cac:Item><cbc:Description>HARINA TRIGO NARIÑO 2500G</cbc:Description></cac:Item>
    <cac:Price><cbc:PriceAmount currencyID="COP">8800.00</cbc:PriceAmount></cac:Price>
  </cac:InvoiceLine>
  <cac:InvoiceLine>
    <cbc:ID>2</cbc:ID>
    <cbc:InvoicedQuantity unitCode="94">1</cbc:InvoicedQuantity>
    <cbc:LineExtensionAmount currencyID="COP">8403.36</cbc:LineExtensionAmount>
    <cac:TaxTotal><cbc:TaxAmount currencyID="COP">1596.64</cbc:TaxAmount></cac:TaxTotal>
    <cac:Item><cbc:Description>AREQUIPE ALPINA 500G</cbc:Description></cac:Item>
  </cac:InvoiceLine>
  <cac:InvoiceLine>
    <cbc:ID>3</cbc:ID>
    <cbc:InvoicedQuantity unitCode="KGM">0.5</cbc:InvoicedQuantity>
    <cbc:LineExtensionAmount currencyID="COP">6370.00</cbc:LineExtensionAmount>
    <cac:Item><cbc:Description>FRESA FRESCA</cbc:Description></cac:Item>
  </cac:InvoiceLine>
</Invoice>''';

void main() {
  group('factura electrónica (XML)', () {
    test('lee proveedor, número, fecha, total y líneas con su IVA', () {
      final f = parseDianXml(_invoice);
      expect(f.supplier, 'INSUMOS LA PASTELERA SAS');
      expect(f.number, 'SETP990001234');
      expect(f.date, DateTime(2026, 12, 5));
      expect(f.total, 33970);
      expect(f.lines.length, 3);
      expect(f.lines[0].description, 'HARINA TRIGO NARIÑO 2500G');
      expect(f.lines[0].qty, 2);
      expect(f.lines[0].unit, isNull);
      expect(f.lines[0].amount, 17600);
      expect(f.lines[1].amount, 10000, reason: 'base + IVA');
      expect(f.lines[2].unit, Unit.kg, reason: 'vendida por peso');
      expect(f.lines[2].qty, 0.5);
      expect(f.lines.fold(0, (s, l) => s + l.amount), f.total);
    });

    test('lee la factura que viene dentro del AttachedDocument del correo', () {
      final attached = '''<?xml version="1.0" encoding="UTF-8"?>
<AttachedDocument xmlns="urn:oasis:names:specification:ubl:schema:xsd:AttachedDocument-2"
  xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"
  xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2">
  <cbc:ID>123</cbc:ID>
  <cac:Attachment><cac:ExternalReference>
    <cbc:MimeCode>text/xml</cbc:MimeCode>
    <cbc:Description><![CDATA[${_invoice.replaceFirst('<?xml version="1.0" encoding="UTF-8"?>', '')}]]></cbc:Description>
  </cac:ExternalReference></cac:Attachment>
</AttachedDocument>''';
      final f = parseDianXml(attached);
      expect(f.lines.length, 3);
      expect(f.supplier, 'INSUMOS LA PASTELERA SAS');
    });

    test('avisa si el archivo no es una factura', () {
      expect(() => parseDianXml('hola'), throwsFormatException);
      expect(() => parseDianXml('<Otro><a>1</a></Otro>'), throwsFormatException);
    });
  });

  test('el texto de una foto se vuelve líneas', () {
    const texto = '''
SUPERMERCADO EL BARRIO
NIT 900.123.456-7
FECHA: 05/12/2026
7702001234567 HARINA NARIÑO 2500G 8.800
2 X 4.750
AZUCAR MANUELITA 1KG        9.500
HUEVO AA X30
1 UN 23.000
CAJA 22 CM                  1.200
SUBTOTAL                   42.500
IVA                         1.596
TOTAL                      44.096
EFECTIVO                   50.000
CAMBIO                      5.904
''';
    final f = parseReceiptText(texto);
    expect(f.supplier, 'SUPERMERCADO EL BARRIO');
    expect(f.date, DateTime(2026, 12, 5));
    expect(f.total, 44096);
    expect(f.lines.map((l) => l.description), [
      'HARINA NARIÑO 2500G',
      'AZUCAR MANUELITA 1KG',
      'HUEVO AA X30',
      'CAJA 22 CM',
    ]);
    expect(f.lines[0].amount, 8800);
    expect(f.lines[2].amount, 23000);
    expect(f.lines[3].amount, 1200, reason: 'la caja es un empaque, no un dato del recibo');
  });

  test('el tamaño del paquete sale de la descripción', () {
    expect(sizeFromText('HARINA NARIÑO 2500G'), (qty: 2500.0, unit: Unit.g));
    expect(sizeFromText('Azúcar 1 kg'), (qty: 1.0, unit: Unit.kg));
    expect(sizeFromText('LECHE ALQUERIA 1100ML'), (qty: 1100.0, unit: Unit.ml));
    expect(sizeFromText('HUEVO AA X30'), (qty: 30.0, unit: Unit.unidad));
    expect(sizeFromText('PAPEL FILM 30 MTS'), (qty: 30.0, unit: Unit.m));
    expect(sizeFromText('FRESA FRESCA'), isNull);
  });

  group('sugerencias', () {
    const harina = Ingredient(id: 'h', name: 'Harina de trigo', unit: Unit.g, presentations: [
      Presentation(id: 'nar', brand: 'Nariño', qty: 2500, unit: Unit.g, price: 8800),
      Presentation(id: 'haz', brand: 'Haz de Oros', qty: 1, unit: Unit.kg, price: 4200),
    ]);
    const integral = Ingredient(id: 'hi', name: 'Harina integral', unit: Unit.g);
    const arequipe = Ingredient(id: 'a', name: 'Arequipe', unit: Unit.g, presentations: [
      Presentation(id: 'alp', brand: 'Alpina', qty: 500, unit: Unit.g, price: 9500),
    ]);
    final ings = {'h': harina, 'hi': integral, 'a': arequipe};

    test('reconoce ingrediente, marca y tamaño', () {
      final m = suggestMatch('HARINA TRIGO NARIÑO 2500G', ings, {})!;
      expect(m.ingredientId, 'h');
      expect(m.presentationId, 'nar');
      expect(suggestMatch('HARINA HAZ DE OROS 1KG', ings, {})!.presentationId, 'haz');
      expect(suggestMatch('HAR INTEGRAL 1000G', ings, {})!.ingredientId, 'hi');
      expect(suggestMatch('AREQUIPE ALPINA 500G', ings, {})!.presentationId, 'alp');
      expect(suggestMatch('BOLSA PLASTICA', ings, {}), isNull);
    });

    test('sugiere presentación, marca y nombre para crear lo que falta', () {
      expect(suggestPresentation('HARINA X 1 KG HAZ DE OROS', harina), 'haz');
      expect(suggestPresentation('HARINA 5000G', harina), isNull);
      expect(guessBrand('AREQUIPE ALPINA 500G', 'Arequipe'), 'Alpina');
      expect(guessBrand('HARINA TRIGO NARIÑO 2500G', 'Harina de trigo'), 'Nariño');
      expect(guessIngredientName('HARINA INTEGRAL 1000G'), 'Harina integral');
      expect(guessIngredientName('HUEVO AA X30'), 'Huevo aa');
    });

    test('lo que se corrigió antes gana', () {
      final memoria = {normalize('HAR TRIG ESP 2.5K'): const InvoiceMatch('h', 'nar')};
      final m = suggestMatch('Har Trig Esp 2.5K', ings, memoria)!;
      expect(m.ingredientId, 'h');
      expect(m.presentationId, 'nar');
      // Si el ingrediente se borró, la memoria no sirve.
      expect(suggestMatch('X', {}, {normalize('X'): const InvoiceMatch('h')}), isNull);
    });
  });

  test('registrar la factura suma inventario, actualiza precios y recuerda', () async {
    final store = AppStore(MemoryStorage());
    await store.load();
    await store.saveIngredient(const Ingredient(
        id: 'h', name: 'Harina', unit: Unit.g, stock: 1000, presentations: [
      Presentation(id: 'nar', brand: 'Nariño', qty: 2500, unit: Unit.g, price: 8800),
    ]));
    await store.saveIngredient(const Ingredient(id: 'f', name: 'Fresas', unit: Unit.g));
    await store.saveIngredient(const Ingredient(id: 'a', name: 'Arequipe', unit: Unit.g));

    final skipped = await store.importInvoice(
      supplier: 'Insumos',
      number: 'F-1',
      date: DateTime(2026, 12, 5),
      rows: [
        // 2 bolsas a $9.000 c/u: la presentación sube de precio.
        InvoicePurchase(
            description: 'HARINA NARIÑO 2500G', amount: 18000, ingredientId: 'h',
            presentationId: 'nar', packs: 2),
        // A granel: 0,5 kg.
        InvoicePurchase(
            description: 'FRESA FRESCA', amount: 6370, ingredientId: 'f', qty: 0.5, unit: Unit.kg),
        // Presentación nueva sacada de la descripción.
        InvoicePurchase(
            description: 'AREQUIPE ALPINA 500G', amount: 10000, ingredientId: 'a',
            newPresentation: const Presentation(id: 'n1', brand: 'Alpina', qty: 500, unit: Unit.g, price: 0)),
        // Ingrediente que no existe: no se registra.
        InvoicePurchase(description: 'OTRA COSA', amount: 100, ingredientId: 'zz'),
      ],
    );
    expect(skipped, ['OTRA COSA']);
    expect(store.ingredients['h']!.stock, 6000);
    expect(store.ingredients['h']!.presentations.single.price, 9000);
    expect(store.ingredients['f']!.stock, 500);
    final are = store.ingredients['a']!;
    expect(are.presentations.single.price, 10000);
    expect(are.presentations.single.store, 'Insumos');
    expect(are.stock, 500);
    expect(are.unitCost, 20);

    expect(store.expenses.length, 3);
    final gasto = store.expenses.values.firstWhere((e) => e.ingredientId == 'h');
    expect(gasto.description, 'HARINA NARIÑO 2500G · Factura F-1');
    expect(gasto.supplier, 'Insumos');
    expect(gasto.date, DateTime(2026, 12, 5));

    // Recuerda y viaja en el respaldo.
    expect(store.invoiceMatches[normalize('HARINA NARIÑO 2500G')]!.presentationId, 'nar');
    final otro = AppStore(MemoryStorage());
    await otro.load();
    await otro.importData(store.exportData());
    expect(otro.invoiceMatches[normalize('AREQUIPE ALPINA 500G')]!.presentationId, 'n1');
  });
}
