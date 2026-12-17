// Datos en la nube: dos «dispositivos» (dos AppStore) sobre la misma base de
// datos de Firestore simulada ven los cambios del otro.

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/core/units.dart';
import 'package:keki_admin_web/data/firestore_storage.dart';
import 'package:keki_admin_web/data/sample_data.dart';
import 'package:keki_admin_web/data/storage.dart';
import 'package:keki_admin_web/data/store.dart';
import 'package:keki_admin_web/models/models.dart';
import 'package:keki_admin_web/screens/login_screen.dart';

/// Deja correr los avisos pendientes de Firestore.
Future<void> settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Order newOrder(String client) => Order(
      id: newId(),
      number: 0,
      client: client,
      createdAt: DateTime(2026, 12, 1),
      dueAt: DateTime(2026, 12, 2),
      items: const [OrderItem(productId: 'x', name: 'Torta', qty: 1, unitPrice: 50000)],
    );

void main() {
  test('lo que se guarda en un dispositivo aparece en el otro', () async {
    final db = FakeFirebaseFirestore();
    final pc = AppStore(FirestoreStorage(db));
    final celular = AppStore(FirestoreStorage(db));
    await pc.load();
    await celular.load();
    var avisos = 0;
    celular.addListener(() => avisos++);

    await pc.saveIngredient(const Ingredient(id: 'i-1', name: 'Harina', unit: Unit.g, stock: 1000));
    final o = await pc.saveOrder(newOrder('Ana'));
    await settle();
    expect(celular.ingredients['i-1']?.name, 'Harina');
    expect(celular.orders[o.id]?.client, 'Ana');
    expect(avisos, greaterThan(0), reason: 'la pantalla se redibuja sola');

    // El celular crea el siguiente pedido: no repite el número.
    final o2 = await celular.saveOrder(newOrder('Beto'));
    expect(o2.number, o.number + 1);
    await settle();
    expect(pc.orders[o2.id]?.number, o2.number);
    expect(pc.nextOrderNumber, o2.number + 1);

    // Borrar también se ve en el otro.
    await celular.deleteOrder(o.id);
    await settle();
    expect(pc.orders.containsKey(o.id), isFalse);
  });

  test('restaurar un respaldo reemplaza todo en la nube', () async {
    final db = FakeFirebaseFirestore();
    final pc = AppStore(FirestoreStorage(db));
    await pc.load();
    await pc.saveIngredient(const Ingredient(id: 'viejo', name: 'Viejo', unit: Unit.g));
    await settle();

    await pc.importData(buildSampleData());
    await settle();
    final ingredientes = await db.collection('ingredientes').get();
    expect(ingredientes.docs.any((d) => d.id == 'viejo'), isFalse);
    expect(ingredientes.docs.length, pc.ingredients.length);
    expect(pc.ingredients.containsKey('viejo'), isFalse);

    // Otro dispositivo que abre después lee lo mismo, con sus cálculos.
    final celular = AppStore(FirestoreStorage(db));
    await celular.load();
    expect(celular.products.length, pc.products.length);
    final p = pc.products.values.first;
    expect(celular.costDetailOf(p)?.total, pc.costDetailOf(p)?.total);

    await pc.clearAll();
    await settle();
    expect((await db.collection('pedidos').get()).docs, isEmpty);
    expect(celular.orders, isEmpty);
  });

  test('un cambio remoto solo toca su colección', () async {
    final storage = MemoryStorage();
    final store = AppStore(storage);
    await store.load();
    await store.saveIngredient(const Ingredient(id: 'i-1', name: 'Azúcar', unit: Unit.g));
    storage.remote('gastos', 'g-1', {
      'id': 'g-1',
      'concepto': 'Gas',
      'valor': 30000,
      'fecha': DateTime(2026, 12, 1).toIso8601String(),
    });
    expect(store.expenses['g-1']?.amount, 30000);
    expect(store.ingredients['i-1']?.name, 'Azúcar');
    storage.remote('gastos', 'g-1', null);
    expect(store.expenses, isEmpty);
  });

  testWidgets('entrar: pide correo y clave y muestra el error', (tester) async {
    String? correo;
    await tester.pumpWidget(MaterialApp(
      home: LoginScreen(
        onSignIn: (email, password) async {
          correo = email;
          return password == 'bien' ? null : 'El correo o la clave no coinciden.';
        },
        onResetPassword: (_) async => null,
      ),
    ));
    await tester.tap(find.text('Entrar'));
    await tester.pump();
    expect(find.text('Escribe tu correo y tu clave.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Correo'), ' yo@keki.co ');
    await tester.enterText(find.widgetWithText(TextField, 'Clave'), 'mal');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(correo, 'yo@keki.co');
    expect(find.text('El correo o la clave no coinciden.'), findsOneWidget);

    await tester.tap(find.text('Olvidé mi clave'));
    await tester.pumpAndSettle();
    expect(find.text('Te enviamos un correo para cambiar la clave.'), findsOneWidget);
  });

  test('errores de Firestore en español', () {
    expect(describeError(Exception('x')), startsWith('No se pudo guardar'));
  });
}
