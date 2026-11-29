// Punto de entrada del panel web de Keki Keki (solo administración, local).

import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'data/storage.dart';
import 'data/store.dart';
import 'screens/shell.dart';
import 'web/browser.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  requestPersistentStorage();
  final storage = HiveStorage();
  await storage.open();
  final store = AppStore(storage);
  await store.load();
  runApp(KekiAdminApp(store: store));
}

/// Raíz de la app: tema y [StoreScope] para todas las pantallas.
class KekiAdminApp extends StatelessWidget {
  const KekiAdminApp({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      child: MaterialApp(
        title: 'Keki Keki · Administración',
        debugShowCheckedModeBanner: false,
        theme: buildKekiTheme(),
        home: const Shell(),
      ),
    );
  }
}
