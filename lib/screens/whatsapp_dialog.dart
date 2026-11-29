// Ventana para escribirle al cliente por WhatsApp desde un pedido: se elige
// el mensaje, se puede ajustar el texto y se abre el chat con todo listo.

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../logic/whatsapp.dart';
import '../models/models.dart';
import '../web/browser.dart';
import '../widgets/common.dart';

/// Abre la ventana de WhatsApp para [order].
Future<void> showWhatsappDialog(BuildContext context, Order order) =>
    showDialog(context: context, builder: (_) => _WhatsappDialog(order: order));

class _WhatsappDialog extends StatefulWidget {
  const _WhatsappDialog({required this.order});

  final Order order;

  @override
  State<_WhatsappDialog> createState() => _WhatsappDialogState();
}

class _WhatsappDialogState extends State<_WhatsappDialog> {
  late final List<WhatsappMessage> _options = messagesFor(widget.order);
  late WhatsappMessage _kind = _initialKind();
  late final _phone = TextEditingController(text: widget.order.phone);
  final _text = TextEditingController();

  /// Mensaje más probable según el estado: listo → avisar; con saldo
  /// después de entregar → recordar; si no, confirmar.
  WhatsappMessage _initialKind() => switch (widget.order.status) {
        OrderStatus.listo => WhatsappMessage.listo,
        OrderStatus.entregado when _options.contains(WhatsappMessage.saldo) =>
          WhatsappMessage.saldo,
        _ => WhatsappMessage.confirmacion,
      };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_text.text.isEmpty) _fill();
  }

  void _fill() => _text.text = whatsappText(
      widget.order, _kind, StoreScope.read(context).businessName);

  @override
  void dispose() {
    _phone.dispose();
    _text.dispose();
    super.dispose();
  }

  void _open() {
    final number = whatsappNumber(_phone.text);
    if (number == null) return;
    final ok = openUrl(whatsappUrl(number, _text.text.trim()));
    if (!ok) {
      showSnack(context, 'El navegador bloqueó la ventana: permite ventanas emergentes.');
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final valid = whatsappNumber(_phone.text) != null;
    return AlertDialog(
      title: Text('WhatsApp · Pedido #${widget.order.number}'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in _options)
                    ChoiceChip(
                      label: Text(k.label),
                      selected: k == _kind,
                      onSelected: (_) => setState(() {
                        _kind = k;
                        _fill();
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _phone,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Celular',
                  helperText: 'Si es de Colombia, basta con las 10 cifras',
                  errorText: valid ? null : 'Escribe un celular (ej. 300 123 4567)',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _text,
                minLines: 6,
                maxLines: 14,
                decoration: const InputDecoration(
                  labelText: 'Mensaje (puedes cambiarlo)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Se abre WhatsApp con el mensaje escrito; lo envías tú.',
                style: TextStyle(fontSize: 12, color: KekiColors.text2),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: valid ? _open : null,
          icon: const Icon(Icons.chat_outlined, size: 18),
          label: const Text('Abrir WhatsApp'),
        ),
      ],
    );
  }
}
