// Punto de entrada del panel web de Keki Keki. Los datos están en Firebase
// (Firestore) y se sincronizan en tiempo real entre el celular y el computador.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'data/firestore_storage.dart';
import 'data/store.dart';
import 'firebase_options.dart';
import 'screens/login_screen.dart';
import 'screens/shell.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    runApp(_MessageApp(message: 'No se pudo iniciar Firebase.\n$e'));
    return;
  }
  // Copia en el navegador: sin internet se sigue trabajando y los cambios se
  // suben al volver. Varias pestañas abiertas comparten la misma copia.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    webPersistentTabManager: WebPersistentMultipleTabManager(),
  );
  await FirebaseAuth.instance.setLanguageCode('es');
  runApp(const CloudGate());
}

/// Pide iniciar sesión y, con la sesión abierta, carga el panel.
class CloudGate extends StatelessWidget {
  const CloudGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const _MessageApp(loading: true);
        }
        final user = snap.data;
        if (user == null) {
          return MaterialApp(
            title: 'Keki Keki · Administración',
            debugShowCheckedModeBanner: false,
            theme: buildKekiTheme(),
            home: LoginScreen(onSignIn: _signIn, onResetPassword: _resetPassword),
          );
        }
        return _CloudSession(key: ValueKey(user.uid), user: user);
      },
    );
  }

  static Future<String?> _signIn(String email, String password) async {
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: password);
      return null;
    } on FirebaseAuthException catch (e) {
      return _authMessage(e.code);
    }
  }

  static Future<String?> _resetPassword(String email) async {
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      return null;
    } on FirebaseAuthException catch (e) {
      return _authMessage(e.code);
    }
  }

  static String _authMessage(String code) => switch (code) {
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' =>
          'El correo o la clave no coinciden.',
        'invalid-email' => 'Ese correo no está bien escrito.',
        'too-many-requests' => 'Demasiados intentos. Espera unos minutos.',
        'network-request-failed' => 'No hay internet. Revisa la conexión.',
        'user-disabled' => 'Esta cuenta está desactivada.',
        _ => 'No se pudo entrar ($code).',
      };
}

/// Una sesión abierta: lee los datos y queda escuchando los cambios.
class _CloudSession extends StatefulWidget {
  const _CloudSession({super.key, required this.user});

  final User user;

  @override
  State<_CloudSession> createState() => _CloudSessionState();
}

class _CloudSessionState extends State<_CloudSession> {
  late final FirestoreStorage _storage = FirestoreStorage(FirebaseFirestore.instance);
  late final AppStore _store = AppStore(
    _storage,
    account: widget.user.email,
    onSignOut: () => FirebaseAuth.instance.signOut(),
  );
  String? _error;

  @override
  void initState() {
    super.initState();
    _store.load().then((_) {
      if (mounted) setState(() {});
    }, onError: (Object e) {
      if (mounted) setState(() => _error = describeError(e));
    });
  }

  @override
  void dispose() {
    _store.dispose();
    _storage.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _MessageApp(
        message: '$_error\n(${widget.user.email})',
        action: ('Cerrar sesión', () => FirebaseAuth.instance.signOut()),
      );
    }
    if (!_store.loaded) return const _MessageApp(loading: true);
    return KekiAdminApp(store: _store);
  }
}

/// Raíz de la app: tema, [StoreScope] y aviso de errores al guardar.
class KekiAdminApp extends StatefulWidget {
  const KekiAdminApp({super.key, required this.store});

  final AppStore store;

  @override
  State<KekiAdminApp> createState() => _KekiAdminAppState();
}

class _KekiAdminAppState extends State<KekiAdminApp> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<String>? _errors;

  @override
  void initState() {
    super.initState();
    _errors = widget.store.errors.listen((message) {
      _messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(message),
          backgroundColor: KekiColors.red,
          duration: const Duration(seconds: 8),
        ));
    });
  }

  @override
  void dispose() {
    _errors?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: widget.store,
      child: MaterialApp(
        title: 'Keki Keki · Administración',
        debugShowCheckedModeBanner: false,
        theme: buildKekiTheme(),
        scaffoldMessengerKey: _messenger,
        // En el celular los diálogos usan casi toda la pantalla.
        builder: (context, child) {
          if (!isCompact(context)) return child!;
          final theme = Theme.of(context);
          return Theme(
            data: theme.copyWith(
              dialogTheme: theme.dialogTheme.copyWith(
                insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 18),
              ),
            ),
            child: child!,
          );
        },
        home: const Shell(),
      ),
    );
  }
}

/// Pantalla sencilla: cargando, o un mensaje con un botón opcional.
class _MessageApp extends StatelessWidget {
  const _MessageApp({this.message, this.loading = false, this.action});

  final String? message;
  final bool loading;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildKekiTheme(),
      home: Scaffold(
        backgroundColor: KekiColors.bg,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading) const CircularProgressIndicator(),
                if (message != null) Text(message!, textAlign: TextAlign.center),
                if (action != null) ...[
                  const SizedBox(height: 16),
                  OutlinedButton(onPressed: action!.$2, child: Text(action!.$1)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
