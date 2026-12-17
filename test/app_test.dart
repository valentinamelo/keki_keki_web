// Recorrido por todas las secciones del panel con datos de ejemplo.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/core/units.dart';
import 'package:keki_admin_web/data/storage.dart';
import 'package:keki_admin_web/data/store.dart';
import 'package:keki_admin_web/main.dart';
import 'package:keki_admin_web/models/models.dart';
import 'package:keki_admin_web/web/browser.dart';

void main() {
  testWidgets('todas las secciones se abren y un pedido avanza', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final store = AppStore(MemoryStorage());
    await store.load();
    await store.loadSampleData();
    await tester.pumpWidget(KekiAdminApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('Ventas del mes'), findsOneWidget);

    // Aviso de respaldo en Inicio: desaparece al descargar uno.
    expect(find.textContaining('Nunca has descargado un respaldo'), findsOneWidget);
    await tester.tap(find.text('Descargar respaldo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nunca has descargado un respaldo'), findsNothing);
    expect(store.lastBackup, isNotNull);
    for (final section in [
      'Pedidos',
      'Caja',
      'Producción',
      'Productos',
      'Recetas',
      'Ingredientes',
      'Gastos',
      'Reportes',
      'Ajustes',
      'Inicio',
    ]) {
      await tester.tap(find.descendant(
          of: find.byType(NavigationRail), matching: find.text(section)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: section);
    }

    // Producción de hoy: el pedido de María Fernanda.
    await tester.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('Producción')));
    await tester.pumpAndSettle();
    expect(find.text('María Fernanda · Recoge'), findsOneWidget);
    expect(find.text('Ingredientes necesarios'), findsOneWidget);

    // Recetas: escalar al doble.
    await tester.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('Recetas')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('×2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ingredientes para 24 porciones'), findsOneWidget);

    // Una receta usada dentro de otra se abre al tocarla.
    await tester.tap(find.text('Bizcocho de vainilla'));
    await tester.pumpAndSettle();
    final enlace = find.text('Chantilly con crema de leche').last;
    await tester.ensureVisible(enlace);
    await tester.pumpAndSettle();
    await tester.tap(enlace);
    await tester.pumpAndSettle();
    expect(find.text('Va dentro de: Bizcocho de vainilla'), findsOneWidget);

    // Pedidos: avanzar el de María Fernanda (En preparación → Listo).
    await tester.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('Pedidos')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('María Fernanda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcar como Listo'));
    await tester.pumpAndSettle();
    expect(
      store.orders.values.firstWhere((o) => o.client == 'María Fernanda').status,
      OrderStatus.listo,
    );

    // Registrar el saldo por Nequi: queda pagado.
    await tester.tap(find.text('Registrar pago'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Nequi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    final maria = store.orders.values.firstWhere((o) => o.client == 'María Fernanda');
    expect(maria.paid, isTrue);
    expect(maria.payments.last.method, PaymentMethod.nequi);
    expect(find.text('Pagado ✓'), findsOneWidget);

    // WhatsApp: como ya está listo, propone avisarle al cliente.
    await tester.tap(find.widgetWithText(OutlinedButton, 'WhatsApp'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('ya está listo'), findsOneWidget);
    await tester.tap(find.text('Abrir WhatsApp'));
    await tester.pumpAndSettle();
    expect(lastOpenedUrl, startsWith('https://wa.me/573115550101?text='));

    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();

    // Caja de hoy: efectivo $29.000 y Nequi $18.500 + $29.000.
    await tester.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('Caja')));
    await tester.pumpAndSettle();
    expect(find.text('Por medio de pago'), findsOneWidget);
    expect(find.text('\$76.500'), findsWidgets);
    expect(find.text('\$47.500'), findsOneWidget);

    // Ajustes › Costos: guardar el valor de la hora recalcula los productos.
    await tester.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('Ajustes')));
    await tester.pumpAndSettle();
    expect(find.text('Costos'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Valor de tu hora de trabajo'), '10000');
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar').at(1));
    await tester.pumpAndSettle();
    expect(store.costSettings.hourlyRate, 10000);
    expect(store.costSettings.overheadRate, closeTo(0.1, 1e-9));

    // Ingredientes: filtrar por categoría y comprar 2 bolsas de la harina
    // preferida pagando otro precio; la presentación queda actualizada.
    await tester.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('Ingredientes')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Harinas y almidones'));
    await tester.pumpAndSettle();
    final harinaAntes = store.ingredients['i-harina']!.stock;
    await tester.tap(find.text('Compra'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Otra / escribir la cantidad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('★ Nariño 2.500 g \$8.800').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Paquetes'), '2');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, '17600'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Valor pagado'), '18000');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final harina = store.ingredients['i-harina']!;
    expect(harina.stock, closeTo(harinaAntes + 5, 1e-9));
    expect(harina.presentations.first.price, 9000);
    expect(harina.unitCost, closeTo(3600, 0.01));

    // El formulario muestra las presentaciones y deja agregar otra.
    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    expect(find.text('Marcas y presentaciones'), findsOneWidget);
    await tester.tap(find.text('Otra marca o presentación'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Quitar presentación').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cancelar').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Todas'));
    await tester.pumpAndSettle();

    // Lista de compras desde Ingredientes: con el mínimo, los chips de
    // chocolate (300 g de 400) siempre aparecen; se manda por WhatsApp.
    await tester.tap(find.text('Lista de compras'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Chips de chocolate')),
        findsOneWidget);
    await tester.tap(find.text('7 días'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'WhatsApp'));
    await tester.pumpAndSettle();
    expect(lastOpenedUrl, startsWith('https://wa.me/?text='));
    expect(Uri.decodeComponent(lastOpenedUrl!), contains('Chips de chocolate'));
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();

    // Importar factura electrónica: reconoce harina y arequipe; la bolsa no.
    pickedTextForTests = '''<Invoice xmlns:cac="urn:cac" xmlns:cbc="urn:cbc">
  <cbc:ID>FE-77</cbc:ID><cbc:IssueDate>2026-12-05</cbc:IssueDate>
  <cac:AccountingSupplierParty><cac:Party><cac:PartyName><cbc:Name>INSUMOS</cbc:Name></cac:PartyName></cac:Party></cac:AccountingSupplierParty>
  <cac:InvoiceLine><cbc:InvoicedQuantity unitCode="94">2</cbc:InvoicedQuantity><cbc:LineExtensionAmount>18000</cbc:LineExtensionAmount><cac:Item><cbc:Description>HARINA TRIGO NARIÑO 2500G</cbc:Description></cac:Item></cac:InvoiceLine>
  <cac:InvoiceLine><cbc:InvoicedQuantity unitCode="94">1</cbc:InvoicedQuantity><cbc:LineExtensionAmount>9500</cbc:LineExtensionAmount><cac:Item><cbc:Description>AREQUIPE ALPINA 500G</cbc:Description></cac:Item></cac:InvoiceLine>
  <cac:InvoiceLine><cbc:InvoicedQuantity unitCode="94">1</cbc:InvoicedQuantity><cbc:LineExtensionAmount>200</cbc:LineExtensionAmount><cac:Item><cbc:Description>BOLSA PLASTICA</cbc:Description></cac:Item></cac:InvoiceLine>
</Invoice>''';
    final harinaKg = store.ingredients['i-harina']!.stock;
    final arequipeG = store.ingredients['i-arequipe']!.stock;
    final gastosAntes = store.expenses.length;
    await tester.tap(find.text('Importar factura'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Factura electrónica (XML)'));
    await tester.pumpAndSettle();
    expect(find.text('Revisar factura'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Registrar 2 compra(s)'));
    await tester.pumpAndSettle();
    expect(store.ingredients['i-harina']!.stock, closeTo(harinaKg + 5, 1e-9));
    expect(store.ingredients['i-arequipe']!.stock, closeTo(arequipeG + 500, 1e-9));
    expect(store.expenses.length, gastosAntes + 2);
    pickedTextForTests = null;

    // Importar foto: el texto leído trae los huevos de la presentación Santa Anita.
    pickedImageForTests = 'data:image/png;base64,AAAA';
    ocrTextForTests = 'TIENDA DON PEPE\nFECHA 06/12/2026\nHUEVO SANTA ANITA X30   18.000\nTOTAL 18.000\n';
    final huevos = store.ingredients['i-huevos']!.stock;
    await tester.tap(find.text('Importar factura'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foto de la factura'));
    await tester.pumpAndSettle();
    expect(find.text('Ver el texto leído de la foto'), findsOneWidget);
    expect(find.text('Total de la factura: \$18.000 ✓'), findsOneWidget);
    await tester.tap(find.text('Registrar 1 compra(s)'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(store.ingredients['i-huevos']!.stock, huevos + 30);
    pickedImageForTests = null;
    ocrTextForTests = null;

    // Nuevo ingrediente como en el Excel: nombre, marca, cantidad, unidad y
    // precio; el valor unitario se calcula solo y el inventario queda en g.
    await tester.tap(find.text('Nuevo ingrediente'));
    await tester.pumpAndSettle();
    expect(find.text('Marca y presentación'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Harina integral');
    await tester.enterText(find.widgetWithText(TextField, 'Marca'), 'Insumos');
    await tester.enterText(find.widgetWithText(TextField, 'Cantidad'), '1');
    await tester.tap(find.text('gramos (g)').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('kilos (kg)').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Precio'), '3700');
    await tester.pumpAndSettle();
    expect(find.text('\$3,7 por g'), findsOneWidget);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final integral = store.ingredients.values.firstWhere((i) => i.name == 'Harina integral');
    expect(integral.unit, Unit.g);
    expect(integral.unitCost, closeTo(3.7, 1e-9));
    expect(integral.presentations.single.brand, 'Insumos');

    // Reportes: los entregados de ejemplo, por mes y por año.
    await tester.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('Reportes')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Año'));
    await tester.pumpAndSettle();
    // Los ejemplos se entregaron hace 3 a 9 días: a comienzos de enero caen
    // en el año anterior, así que se compara con lo que haya este año.
    final hayVentas = store.orders.values.any((o) =>
        o.status == OrderStatus.entregado && o.dueAt.year == DateTime.now().year);
    expect(find.text('Por producto (de más a menos ganancia)'),
        hayVentas ? findsOneWidget : findsNothing);
    expect(tester.takeException(), isNull);

    // Pedido con opciones: la cubierta es obligatoria y el ganache suma $4.000.
    await tester.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('Pedidos')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuevo pedido'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Cliente'), 'Ana Opciones');
    await tester.tap(find.text('Otro (escribir)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Torta de chocolate 10-12 pers. · \$37.000').last);
    await tester.pumpAndSettle();
    expect(find.text('Sin relleno'), findsOneWidget);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Escoge «Cubierta» para Torta de chocolate 10-12 pers.'), findsOneWidget);
    await tester.tap(find.text('Escoger…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ganache (+\$4.000)').last);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, '41000'), findsOneWidget);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final ana = store.orders.values.firstWhere((o) => o.client == 'Ana Opciones');
    expect(ana.items.single.unitPrice, 41000);
    expect(ana.items.single.choicesText, 'Cubierta: Ganache');

    // Cada formulario se abre sin problemas de espacio.
    Future<void> openForm(String section, Finder button) async {
      await tester.tap(find.descendant(
          of: find.byType(NavigationRail), matching: find.text(section)));
      await tester.pumpAndSettle();
      await tester.tap(button.first);
      await tester.pumpAndSettle();
      final error = tester.takeException();
      // Si falla, muestra qué widget no cupo.
      if (error is FlutterError) debugPrint(error.toStringDeep());
      expect(error, isNull, reason: section);
      await tester.tap(find.text('Cancelar').last);
      await tester.pumpAndSettle();
    }

    await openForm('Pedidos', find.text('Nuevo pedido'));
    await openForm('Productos', find.byTooltip('Editar'));
    // El producto con relleno y cubierta muestra sus grupos de opciones.
    await tester.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('Productos')));
    await tester.pumpAndSettle();
    // El primero de la lista son los cupcakes, con «Cubierta» obligatoria.
    await tester.tap(find.byTooltip('Editar').first);
    await tester.pumpAndSettle();
    expect(find.text('Opciones que se escogen en el pedido'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Cubierta'), findsOneWidget);
    expect(find.text('Lleva además (cantidad fija por unidad)'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cancelar').last);
    await tester.pumpAndSettle();
    // La torta de chocolate (tercera: cupcakes, galletas, tortas) lleva caja y base.
    await tester.tap(find.byTooltip('Editar').at(2));
    await tester.pumpAndSettle();
    expect(find.text('Caja para torta'), findsOneWidget);
    expect(find.text('Base de cartón'), findsOneWidget);
    expect(find.text('Costo \$2.500'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cancelar').last);
    await tester.pumpAndSettle();
    await openForm('Recetas', find.byTooltip('Editar'));
    await openForm('Ingredientes', find.byTooltip('Editar'));
    await openForm('Ingredientes', find.text('Compra'));
    await openForm('Gastos', find.text('Nuevo gasto'));
  });
  testWidgets('Ajustes › Cuenta: cerrar sesión y errores al guardar', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var salio = false;
    final store = AppStore(_FailingStorage(),
        account: 'yo@keki.co', onSignOut: () async => salio = true);
    await store.load();
    await tester.pumpWidget(KekiAdminApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('Ajustes')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Entraste como yo@keki.co'), findsOneWidget);

    // Si Firebase rechaza un cambio, sale un aviso en rojo.
    // (El rechazo llega después del aviso «Nombre guardado», como en Firebase.)
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar').first);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Esta cuenta no tiene permiso para guardar en el panel.'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 10));

    await tester.tap(find.widgetWithText(OutlinedButton, 'Cerrar sesión'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Cerrar sesión')));
    await tester.pumpAndSettle();
    expect(salio, isTrue);
  });
}

/// Guarda en memoria pero avisa que no tiene permiso (como Firestore).
class _FailingStorage extends MemoryStorage {
  final _errors = StreamController<String>.broadcast(sync: true);

  @override
  Stream<String> get errors => _errors.stream;

  @override
  Future<void> put(String collection, String id, Map<String, dynamic> doc) async {
    await super.put(collection, id, doc);
    Timer(const Duration(milliseconds: 500),
        () => _errors.add('Esta cuenta no tiene permiso para guardar en el panel.'));
  }
}
