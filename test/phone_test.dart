// El panel en un celular (390 × 844): menú abajo, listas en tarjetas y
// formularios que caben, sin nada desbordado.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/data/storage.dart';
import 'package:keki_admin_web/data/store.dart';
import 'package:keki_admin_web/main.dart';
import 'package:keki_admin_web/widgets/common.dart';

void main() {
  testWidgets('en el celular todo cabe', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final store = AppStore(MemoryStorage());
    await store.load();
    await store.loadSampleData();
    await tester.pumpWidget(KekiAdminApp(store: store));
    await tester.pumpAndSettle();

    void noErrors(String where) {
      final error = tester.takeException();
      if (error is FlutterError) debugPrint(error.toStringDeep());
      expect(error, isNull, reason: where);
    }

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    noErrors('Inicio');

    /// Abre una sección: de la barra de abajo o de «Más».
    Future<void> go(String section) async {
      final inBar = find.descendant(of: find.byType(NavigationBar), matching: find.text(section));
      if (inBar.evaluate().isNotEmpty) {
        await tester.tap(inBar);
      } else {
        await tester.tap(find.descendant(
            of: find.byType(NavigationBar), matching: find.byIcon(Icons.menu)));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, section));
      }
      await tester.pumpAndSettle();
      noErrors(section);
    }

    for (final s in [
      'Pedidos',
      'Producción',
      'Ingredientes',
      'Caja',
      'Productos',
      'Recetas',
      'Gastos',
      'Reportes',
      'Ajustes',
      'Inicio',
    ]) {
      await go(s);
    }

    // Pedidos en tarjetas, con el botón del siguiente paso.
    await go('Pedidos');
    expect(find.byType(MobileRow), findsWidgets);
    expect(find.text('CLIENTE'), findsNothing, reason: 'sin encabezados de tabla');

    /// Abre un formulario o diálogo, revisa que quepa y lo cierra.
    Future<void> open(String section, Finder button, {Finder? close}) async {
      await go(section);
      // La lista se arma a medida que se baja: buscarlo bajando si hace falta.
      if (button.evaluate().isEmpty) {
        await tester.scrollUntilVisible(button, 300,
            scrollable: find
                .descendant(of: find.byType(PageBody), matching: find.byType(Scrollable))
                .first);
      }
      await tester.ensureVisible(button.first);
      await tester.pumpAndSettle();
      await tester.tap(button.first);
      await tester.pumpAndSettle();
      noErrors('$section: formulario');
      await tester.tap((close ?? find.text('Cancelar')).last);
      await tester.pumpAndSettle();
    }

    await open('Pedidos', find.text('Nuevo pedido'));
    await open('Pedidos', find.byType(MobileRow), close: find.byTooltip('Cerrar'));
    await open('Productos', find.text('Nuevo producto'));
    await open('Recetas', find.text('Nueva receta'));
    await open('Ingredientes', find.text('Nuevo ingrediente'));
    await open('Gastos', find.text('Nuevo gasto'));
    await open('Ingredientes', find.widgetWithText(MobileRow, 'Azúcar'));

    // En el celular cada receta se abre en su propia página, con «atrás».
    await go('Recetas');
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    noErrors('Receta');
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.text('Calcular para'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
