// Mensajes de WhatsApp para los clientes: confirmar el pedido, avisar que
// está listo y recordar el saldo. El panel solo arma el texto y el enlace
// wa.me; WhatsApp se abre en el computador y el mensaje lo envía la dueña.

import '../core/format.dart';
import '../models/models.dart';

/// Mensajes que se pueden enviar desde un pedido.
enum WhatsappMessage {
  confirmacion('Confirmar pedido'),
  listo('Avisar que está listo'),
  saldo('Recordar saldo');

  const WhatsappMessage(this.label);
  final String label;
}

/// Número para wa.me (solo dígitos, con indicativo), o `null` si [phone] no
/// sirve para WhatsApp. Un celular colombiano de 10 cifras (300 123 4567)
/// recibe el 57 delante; uno que empieza por «+» se deja como está.
String? whatsappNumber(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 10 && digits.startsWith('3')) return '57$digits';
  if (digits.length == 12 && digits.startsWith('573')) return digits;
  if (phone.trim().startsWith('+') && digits.length >= 10) return digits;
  return null;
}

/// Mensajes que tienen sentido para [order]: el de saldo solo si debe algo.
List<WhatsappMessage> messagesFor(Order order) => [
      WhatsappMessage.confirmacion,
      WhatsappMessage.listo,
      if (order.balance > 0) WhatsappMessage.saldo,
    ];

/// Texto del mensaje [kind] para [order], firmado por [business].
String whatsappText(Order order, WhatsappMessage kind, String business) {
  final name = order.client.trim();
  final hello = name.isEmpty ? '¡Hola!' : '¡Hola, $name!';
  final money = 'Total ${cop(order.total)} · Abonado ${cop(order.deposit)}'
      ' · Saldo ${order.paid ? 'pagado ✓' : cop(order.balance)}';
  final when = '${shortDate(order.dueAt)} a las ${clock(order.dueAt)}';
  return switch (kind) {
    WhatsappMessage.confirmacion => [
        '$hello Te confirmamos tu pedido #${order.number} en $business 🧁',
        '',
        for (final i in order.items)
          '• ${i.qty}× ${i.name}${[
            if (i.choices.isNotEmpty) i.choicesText,
            if (i.notes.isNotEmpty) i.notes,
          ].map((t) => ' ($t)').join()}',
        '',
        order.delivery
            ? 'Entrega a domicilio el $when en ${order.address}.'
            : 'Lo recoges el $when.',
        money,
        '',
        '¡Gracias por tu pedido!',
      ].join('\n'),
    WhatsappMessage.listo => [
        '$hello Tu pedido #${order.number} ya está listo 🎂',
        order.delivery
            ? 'Pronto sale hacia ${order.address}.'
            : 'Ya puedes pasar a recogerlo.',
        if (!order.paid) 'Queda un saldo de ${cop(order.balance)}.',
        '',
        '— $business',
      ].join('\n'),
    WhatsappMessage.saldo => [
        '$hello Te recordamos que del pedido #${order.number} queda un saldo '
            'de ${cop(order.balance)} (total ${cop(order.total)}, abonado '
            '${cop(order.deposit)}).',
        'Cuando hagas el pago nos confirmas por aquí. ¡Gracias!',
        '',
        '— $business',
      ].join('\n'),
  };
}

/// Enlace que abre el chat con [number] y el [text] ya escrito.
String whatsappUrl(String number, String text) =>
    'https://wa.me/$number?text=${Uri.encodeComponent(text)}';
