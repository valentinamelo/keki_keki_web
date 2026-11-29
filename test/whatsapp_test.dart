// Pruebas de los mensajes de WhatsApp: números y textos.

import 'package:flutter_test/flutter_test.dart';
import 'package:keki_admin_web/logic/whatsapp.dart';
import 'package:keki_admin_web/models/models.dart';

Order pedido({int deposit = 20000, bool delivery = false}) => Order(
      id: 'o1',
      number: 7,
      client: 'Laura Gómez',
      phone: '300 123 4567',
      createdAt: DateTime(2026, 12, 1),
      dueAt: DateTime(2026, 12, 3, 15, 30),
      delivery: delivery,
      address: delivery ? 'Cra 15 # 82-30' : '',
      deliveryFee: delivery ? 8000 : 0,
      items: const [
        OrderItem(name: 'Torta de chocolate', qty: 1, unitPrice: 37000, notes: 'Feliz día'),
        OrderItem(name: 'Cupcakes x6', qty: 2, unitPrice: 21000),
      ],
      payments: [Payment(id: 'p1', date: DateTime(2026, 12, 1), amount: deposit)],
    );

void main() {
  test('el celular se arma con el indicativo de Colombia', () {
    expect(whatsappNumber('300 123 4567'), '573001234567');
    expect(whatsappNumber('(311) 555-0101'), '573115550101');
    expect(whatsappNumber('+57 315 222 3344'), '573152223344');
    expect(whatsappNumber('573152223344'), '573152223344');
    expect(whatsappNumber('+1 305 555 1234'), '13055551234');
    expect(whatsappNumber(''), isNull);
    expect(whatsappNumber('601 345 6789'), isNull, reason: 'fijo de Bogotá');
    expect(whatsappNumber('12345'), isNull);
  });

  test('la confirmación lleva productos, entrega y saldo', () {
    final t = whatsappText(pedido(), WhatsappMessage.confirmacion, 'Keki Keki');
    expect(t, startsWith('¡Hola, Laura Gómez! Te confirmamos tu pedido #7 en Keki Keki'));
    expect(t, contains('• 1× Torta de chocolate (Feliz día)'));
    expect(t, contains('• 2× Cupcakes x6'));
    expect(t, contains('Lo recoges el jue 3 dic. a las 3:30 p. m.'));
    expect(t, contains('Total \$79.000 · Abonado \$20.000 · Saldo \$59.000'));

    final dom = whatsappText(pedido(delivery: true), WhatsappMessage.confirmacion, 'Keki Keki');
    expect(dom, contains('Entrega a domicilio el jue 3 dic. a las 3:30 p. m. en Cra 15 # 82-30.'));
    expect(dom, contains('Total \$87.000'));
  });

  test('listo y saldo dependen de lo que falta por pagar', () {
    final debe = pedido();
    expect(whatsappText(debe, WhatsappMessage.listo, 'Keki Keki'),
        contains('Queda un saldo de \$59.000.'));
    expect(messagesFor(debe), contains(WhatsappMessage.saldo));

    final pagado = pedido(deposit: 79000);
    expect(whatsappText(pagado, WhatsappMessage.listo, 'Keki Keki'),
        isNot(contains('saldo')));
    expect(messagesFor(pagado), isNot(contains(WhatsappMessage.saldo)));
    expect(whatsappText(pagado, WhatsappMessage.confirmacion, 'Keki Keki'),
        contains('Saldo pagado ✓'));
  });

  test('el enlace codifica el texto', () {
    expect(whatsappUrl('573001234567', '¡Hola! #7 & más'),
        'https://wa.me/573001234567?text=%C2%A1Hola!%20%237%20%26%20m%C3%A1s');
  });
}
