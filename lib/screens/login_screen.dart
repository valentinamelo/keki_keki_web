// Entrar al panel con correo y clave. Las cuentas se crean en la consola de
// Firebase (no hay registro desde aquí): solo entra la dueña.

import 'package:flutter/material.dart';

import '../core/theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onSignIn, required this.onResetPassword});

  /// Entra con correo y clave; devuelve un mensaje de error o `null`.
  final Future<String?> Function(String email, String password) onSignIn;

  /// Envía el correo para cambiar la clave; devuelve un error o `null`.
  final Future<String?> Function(String email) onResetPassword;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Escribe tu correo y tu clave.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    final error = await widget.onSignIn(_email.text.trim(), _password.text);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  Future<void> _reset() async {
    if (_email.text.trim().isEmpty) {
      setState(() => _error = 'Escribe tu correo y vuelve a tocar «Olvidé mi clave».');
      return;
    }
    setState(() => _busy = true);
    final error = await widget.onResetPassword(_email.text.trim());
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
        _info = error == null ? 'Te enviamos un correo para cambiar la clave.' : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KekiColors.bg,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Image.asset('assets/logo.png', height: 72),
                      const SizedBox(height: 12),
                      const Text('Panel de administración',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(labelText: 'Correo'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        obscureText: _hide,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _busy ? null : _signIn(),
                        decoration: InputDecoration(
                          labelText: 'Clave',
                          suffixIcon: IconButton(
                            tooltip: _hide ? 'Mostrar clave' : 'Ocultar clave',
                            onPressed: () => setState(() => _hide = !_hide),
                            icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(_error!, style: const TextStyle(color: KekiColors.red)),
                      ],
                      if (_info != null) ...[
                        const SizedBox(height: 12),
                        Text(_info!, style: const TextStyle(color: KekiColors.green)),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _signIn,
                        child: _busy
                            ? const SizedBox(
                                width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Entrar'),
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: _busy ? null : _reset,
                        child: const Text('Olvidé mi clave'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
