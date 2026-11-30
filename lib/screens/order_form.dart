// Formulario para crear o editar un pedido, y la ventana de detalle con las
// acciones (avanzar estado, cobrar, imprimir comanda, cancelar…).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../print/print_html.dart';
import '../web/browser.dart';
import '../widgets/common.dart';
import 'whatsapp_dialog.dart';

/// Abre el formulario de pedido (nuevo si [order] es `null`).
Future<void> showOrderForm(BuildContext context, {Order? order}) =>
    showDialog(context: context, builder: (_) => _OrderForm(order: order));

/// Abre el detalle del pedido [orderId].
Future<void> showOrderDetail(BuildContext context, String orderId) =>
    showDialog(context: context, builder: (_) => _OrderDetail(orderId: orderId));

/// Abre la comanda del pedido para imprimir.
void printComanda(BuildContext context, Order order) {
  final ok = printHtml(comandasHtml([order], StoreScope.read(context)));
  if (!ok) {
    showSnack(context, 'El navegador bloqueó la ventana: permite ventanas emergentes.');
  }
}

/// Línea editable del pedido.
class _LineDraft {
  _LineDraft(
      {this.productId,
      String name = '',
      int qty = 1,
      int price = 0,
      String notes = '',
      this.original = const []})
      : name = TextEditingController(text: name),
        qty = TextEditingController(text: '$qty'),
        price = TextEditingController(text: price == 0 ? '' : '$price'),
        notes = TextEditingController(text: notes),
        choices = {for (final c in original) c.groupId: c.optionId};

  String? productId;

  /// Opción escogida en cada grupo (id del grupo → id de la opción).
  final Map<String, String?> choices;

  /// Opciones con que se guardó la línea (se conservan si el producto
  /// cambió y ya no tiene ese grupo u opción).
  List<OrderChoice> original;

  /// Opciones escogidas según los grupos actuales de [product].
  List<OrderChoice> choicesFor(Product? product) {
    if (product == null) return original;
    final out = <OrderChoice>[];
    for (final g in product.optionGroups) {
      final id = choices[g.id];
      if (id == null) continue;
      final o = g.options.where((o) => o.id == id).firstOrNull;
      if (o != null) {
        out.add(OrderChoice.of(g, o));
        continue;
      }
      // La opción ya no existe en el producto: se conserva como se guardó.
      final old = original.where((c) => c.groupId == g.id && c.optionId == id).firstOrNull;
      if (old != null) out.add(old);
    }
    return out;
  }
  final TextEditingController name;
  final TextEditingController qty;
  final TextEditingController price;
  final TextEditingController notes;

  int get qtyValue => int.tryParse(qty.text) ?? 0;
  int get priceValue => int.tryParse(price.text) ?? 0;

  void dispose() {
    name.dispose();
    qty.dispose();
    price.dispose();
    notes.dispose();
  }
}

class _OrderForm extends StatefulWidget {
  const _OrderForm({this.order});

  final Order? order;

  @override
  State<_OrderForm> createState() => _OrderFormState();
}

class _OrderFormState extends State<_OrderForm> {
  final _formKey = GlobalKey<FormState>();
  late final Order? _o = widget.order;
  late final _client = TextEditingController(text: _o?.client);
  late final _phone = TextEditingController(text: _o?.phone);
  late final _address = TextEditingController(text: _o?.address);
  late final _fee = TextEditingController(
      text: _o == null ? '6000' : '${_o.deliveryFee}');
  /// Abono al crear el pedido. Al editar, los pagos se manejan en el detalle.
  final _deposit = TextEditingController();
  PaymentMethod _method = PaymentMethod.efectivo;

  int get _paid => _o?.deposit ?? int.tryParse(_deposit.text) ?? 0;
  late final _notes = TextEditingController(text: _o?.notes);
  late OrderChannel _channel = _o?.channel ?? OrderChannel.whatsapp;
  late bool _delivery = _o?.delivery ?? false;
  late DateTime _due = _o?.dueAt ??
      DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day + 1, 10);
  late final List<_LineDraft> _lines = _o == null
      ? [_LineDraft()]
      : [
          for (final i in _o.items)
            _LineDraft(
                productId: i.productId,
                name: i.name,
                qty: i.qty,
                price: i.unitPrice,
                notes: i.notes,
                original: i.choices),
        ];

  @override
  void dispose() {
    for (final c in [_client, _phone, _address, _fee, _deposit, _notes]) {
      c.dispose();
    }
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  int get _subtotal => _lines.fold(0, (s, l) => s + l.qtyValue * l.priceValue);
  int get _feeValue => _delivery ? int.tryParse(_fee.text) ?? 0 : 0;

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _due,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _due = DateTime(d.year, d.month, d.day, _due.hour, _due.minute));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_due),
    );
    if (t != null) setState(() => _due = DateTime(_due.year, _due.month, _due.day, t.hour, t.minute));
  }

  Future<bool> _save() async {
    if (!_formKey.currentState!.validate()) return false;
    final products = StoreScope.read(context).products;
    final used = [
      for (final l in _lines)
        if (l.name.text.trim().isNotEmpty && l.qtyValue > 0) l,
    ];
    // Los grupos obligatorios (la cubierta, por ejemplo) deben escogerse.
    for (final l in used) {
      final p = products[l.productId];
      final chosen = l.choicesFor(p).map((c) => c.groupId).toSet();
      for (final g in p?.optionGroups ?? const <OptionGroup>[]) {
        if (g.required && !chosen.contains(g.id)) {
          showSnack(context, 'Escoge «${g.name}» para ${p!.name}');
          return false;
        }
      }
    }
    final items = [
      for (final l in used)
        OrderItem(
          productId: l.productId,
          name: l.name.text.trim(),
          qty: l.qtyValue,
          unitPrice: l.priceValue,
          notes: l.notes.text.trim(),
          choices: l.choicesFor(products[l.productId]),
        ),
    ];
    if (items.isEmpty) {
      showSnack(context, 'Agrega al menos un producto');
      return false;
    }
    final store = StoreScope.read(context);
    final base = _o ??
        Order(
          id: newId(),
          number: 0,
          client: '',
          createdAt: DateTime.now(),
          dueAt: _due,
        );
    final deposit = int.tryParse(_deposit.text) ?? 0;
    final saved = await store.saveOrder(base.copyWith(
      client: _client.text.trim(),
      phone: _phone.text.trim(),
      channel: _channel,
      dueAt: _due,
      delivery: _delivery,
      address: _delivery ? _address.text.trim() : '',
      deliveryFee: _feeValue,
      items: items,
      payments: _o == null && deposit > 0
          ? [Payment(id: newId(), date: DateTime.now(), amount: deposit, method: _method)]
          : null,
      notes: _notes.text.trim(),
    ));
    if (mounted) {
      showSnack(context, _o == null ? 'Pedido #${saved.number} creado' : 'Pedido #${saved.number} actualizado');
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final products = store.productList.where((p) => p.active).toList();
    final digits = [FilteringTextInputFormatter.digitsOnly];

    return FormDialog(
      title: _o == null ? 'Nuevo pedido #${store.nextOrderNumber}' : 'Editar pedido #${_o.number}',
      width: 720,
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    controller: _client,
                    autofocus: _o == null,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Cliente'),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el nombre' : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: _phone,
                    decoration: const InputDecoration(labelText: 'Celular'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<OrderChannel>(
                    isExpanded: true,
                    initialValue: _channel,
                    decoration: const InputDecoration(labelText: 'Llegó por'),
                    items: [
                      for (final c in OrderChannel.values)
                        DropdownMenuItem(value: c, child: Text(c.label)),
                    ],
                    onChanged: (c) => setState(() => _channel = c ?? _channel),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _pickDate,
                    child: IconLabel(Icons.event, 'Entrega: ${shortDate(_due)}'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _pickTime,
                    child: IconLabel(Icons.schedule, 'Hora: ${clock(_due)}'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _delivery,
                    onChanged: (v) => setState(() => _delivery = v),
                    title: const Text('Domicilio'),
                  ),
                ),
              ],
            ),
            if (_delivery) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _address,
                      decoration: const InputDecoration(labelText: 'Dirección'),
                      validator: (v) => _delivery && (v ?? '').trim().isEmpty
                          ? 'Escribe la dirección'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _fee,
                      inputFormatters: digits,
                      decoration: const InputDecoration(
                          labelText: 'Valor domicilio', prefixText: '\$ '),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            const Text('Productos', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (var i = 0; i < _lines.length; i++)
              _LineEditor(
                key: ObjectKey(_lines[i]),
                line: _lines[i],
                products: products,
                onChanged: () => setState(() {}),
                onRemove: _lines.length == 1
                    ? null
                    : () => setState(() => _lines.removeAt(i).dispose()),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _lines.add(_LineDraft())),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Agregar producto'),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    controller: _notes,
                    maxLines: 2,
                    decoration: const InputDecoration(
                        labelText: 'Notas del pedido (opcional)'),
                  ),
                ),
                const SizedBox(width: 10),
                if (_o == null) ...[
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _deposit,
                      inputFormatters: digits,
                      decoration: const InputDecoration(
                          labelText: 'Abono recibido', prefixText: '\$ '),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<PaymentMethod>(
                      isExpanded: true,
                      initialValue: _method,
                      decoration: const InputDecoration(labelText: 'Medio de pago'),
                      items: [
                        for (final m in PaymentMethod.values)
                          DropdownMenuItem(value: m, child: Text(m.label)),
                      ],
                      onChanged: (m) => setState(() => _method = m ?? _method),
                    ),
                  ),
                ] else
                  Expanded(
                    flex: 4,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Pagado: ${cop(_o.deposit)} en ${_o.payments.length} pago(s). '
                        'Los pagos se registran o se borran en el detalle del pedido.',
                        style: const TextStyle(fontSize: 12.5, color: KekiColors.text2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: KekiColors.blueTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Text('Subtotal ${cop(_subtotal)}'),
                  if (_delivery) Text('  ·  Domicilio ${cop(_feeValue)}'),
                  const Spacer(),
                  Text('Total ${cop(_subtotal + _feeValue)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('  ·  Saldo ${cop((_subtotal + _feeValue - _paid).clamp(0, 999999999))}'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LineEditor extends StatelessWidget {
  const _LineEditor({
    super.key,
    required this.line,
    required this.products,
    required this.onChanged,
    this.onRemove,
  });

  final _LineDraft line;
  final List<Product> products;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    final known = products.any((p) => p.id == line.productId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: DropdownButtonFormField<String>(
                  initialValue: known ? line.productId : '_otro',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Producto'),
                  items: [
                    for (final p in products)
                      DropdownMenuItem(
                          value: p.id,
                          child: Text('${p.name} · ${cop(p.price)}',
                              overflow: TextOverflow.ellipsis)),
                    const DropdownMenuItem(
                        value: '_otro', child: Text('Otro (escribir)')),
                  ],
                  onChanged: (id) {
                    if (id == null || id == '_otro') {
                      line.productId = null;
                    } else {
                      final p = products.firstWhere((p) => p.id == id);
                      line.productId = p.id;
                      line.name.text = p.name;
                      line.price.text = '${p.price}';
                      line.choices.clear();
                      line.original = const [];
                    }
                    onChanged();
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 70,
                child: TextFormField(
                  controller: line.qty,
                  inputFormatters: digits,
                  decoration: const InputDecoration(labelText: 'Cant.'),
                  onChanged: (_) => onChanged(),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 120,
                child: TextFormField(
                  controller: line.price,
                  inputFormatters: digits,
                  decoration: const InputDecoration(
                      labelText: 'Precio c/u', prefixText: '\$ '),
                  onChanged: (_) => onChanged(),
                ),
              ),
              IconButton(
                tooltip: 'Quitar',
                onPressed: onRemove,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          if (products.where((p) => p.id == line.productId).firstOrNull
              case final product? when product.optionGroups.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in product.optionGroups)
                  SizedBox(
                    width: 230,
                    child: DropdownButtonFormField<String?>(
                      key: ValueKey('${line.productId}-${g.id}'),
                      isExpanded: true,
                      initialValue: g.options.any((o) => o.id == line.choices[g.id])
                          ? line.choices[g.id]
                          : null,
                      decoration: InputDecoration(
                        labelText: g.required ? '${g.name} *' : g.name,
                        hintText: g.required ? 'Escoger…' : 'Sin ${g.name.toLowerCase()}',
                      ),
                      items: [
                        if (!g.required)
                          DropdownMenuItem<String?>(
                              value: null, child: Text('Sin ${g.name.toLowerCase()}')),
                        for (final o in g.options)
                          DropdownMenuItem<String?>(
                            value: o.id,
                            child: Text(
                              '${o.name}${o.extraPrice > 0 ? ' (+${cop(o.extraPrice)})' : ''}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        line.choices[g.id] = v;
                        // Precio = el del producto + los adicionales escogidos.
                        final extras = line
                            .choicesFor(product)
                            .fold(0, (s, c) => s + c.extraPrice);
                        line.price.text = '${product.price + extras}';
                        onChanged();
                      },
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              if (line.productId == null) ...[
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: line.name,
                    decoration: const InputDecoration(labelText: 'Nombre del producto'),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                flex: 3,
                child: TextFormField(
                  controller: line.notes,
                  decoration: const InputDecoration(
                      labelText: 'Personalización (sabor, mensaje, decoración…)'),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Detalle
// ---------------------------------------------------------------------------

class _OrderDetail extends StatelessWidget {
  const _OrderDetail({required this.orderId});

  final String orderId;

  Future<void> _pay(BuildContext context, Order o) async {
    final ctrl = TextEditingController(text: '${o.balance}');
    var method = PaymentMethod.efectivo;
    final now = DateTime.now();
    var day = dayOf(now);
    final result = await showDialog<(int, PaymentMethod, DateTime)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Registrar pago'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                      labelText: 'Valor recibido',
                      prefixText: '\$ ',
                      helperText: 'Saldo pendiente: ${cop(o.balance)}'),
                ),
                const SizedBox(height: 14),
                const Text('Medio de pago',
                    style: TextStyle(fontSize: 12.5, color: KekiColors.text2)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final m in PaymentMethod.values)
                      ChoiceChip(
                        label: Text(m.label),
                        selected: m == method,
                        onSelected: (_) => setState(() => method = m),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: Text('Fecha: ${relativeDay(day)} · ${shortDate(day)}')),
                    TextButton(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: day,
                          firstDate: DateTime(2020),
                          lastDate: dayOf(now),
                        );
                        if (d != null) setState(() => day = d);
                      },
                      child: const Text('Cambiar fecha'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                final amount = int.tryParse(ctrl.text) ?? 0;
                if (amount <= 0) return;
                // Un pago de otro día queda a la misma hora de ahora.
                final date = sameDay(day, now)
                    ? now
                    : DateTime(day.year, day.month, day.day, now.hour, now.minute);
                Navigator.pop(context, (amount, method, date));
              },
              child: const Text('Registrar'),
            ),
          ],
        ),
      ),
    );
    if (result != null && context.mounted) {
      final (amount, m, date) = result;
      await StoreScope.read(context).addPayment(o, amount, method: m, date: date);
      if (context.mounted) {
        showSnack(context, 'Pago de ${cop(amount)} (${m.label}) registrado');
      }
    }
  }

  Future<void> _deletePayment(BuildContext context, Order o, Payment p) async {
    final ok = await confirm(context,
        title: '¿Borrar este pago?',
        message: '${cop(p.amount)} · ${p.method.label} · ${dateWithYear(p.date)}. '
            'Úsalo si se anotó por error o si devolviste el dinero.');
    if (ok && context.mounted) {
      await StoreScope.read(context).deletePayment(o, p.id);
    }
  }


  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final o = store.orders[orderId];
    if (o == null) {
      return const AlertDialog(content: Text('Este pedido ya no existe.'));
    }
    final next = o.status.next;
    const label = TextStyle(color: KekiColors.text2, fontSize: 12.5);

    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 110, child: Text(k, style: label)),
              Expanded(child: Text(v)),
            ],
          ),
        );

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 12, 0),
      title: Row(
        children: [
          Text('Pedido #${o.number}'),
          const SizedBox(width: 12),
          StatusChip(o.status),
          const Spacer(),
          IconButton(
            tooltip: 'Cerrar',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SizedBox(
        width: 600,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              row('Cliente', '${o.client}${o.phone.isNotEmpty ? ' · ${o.phone}' : ''}'),
              row('Llegó por', o.channel.label),
              row('Entrega', '${relativeDay(o.dueAt)} · ${shortDate(o.dueAt)} · ${clock(o.dueAt)}'),
              row('Forma', o.delivery ? 'Domicilio: ${o.address}' : 'Recoge en tienda'),
              row('Registrado', '${dateWithYear(o.createdAt)} · ${clock(o.createdAt)}'),
              if (o.notes.isNotEmpty) row('Notas', o.notes),
              const Divider(height: 24),
              for (final i in o.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 34, child: Text('${i.qty}×', style: const TextStyle(fontWeight: FontWeight.w700))),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(i.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            if (i.choices.isNotEmpty)
                              Text(i.choicesText,
                                  style: const TextStyle(
                                      fontSize: 12.5, color: KekiColors.blueDeep)),
                            if (i.notes.isNotEmpty)
                              Text(i.notes, style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic)),
                          ],
                        ),
                      ),
                      Text(cop(i.subtotal)),
                    ],
                  ),
                ),
              const Divider(height: 24),
              if (o.deliveryFee > 0) row('Domicilio', cop(o.deliveryFee)),
              row('Total', cop(o.total)),
              row('Abonado', cop(o.deposit)),
              for (final p in o.payments)
                Padding(
                  padding: const EdgeInsets.only(left: 110),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${dateWithYear(p.date)} · ${clock(p.date)} · ${p.method.label}',
                          style: const TextStyle(fontSize: 12.5, color: KekiColors.text2),
                        ),
                      ),
                      Text(cop(p.amount), style: const TextStyle(fontSize: 12.5)),
                      IconButton(
                        tooltip: 'Borrar pago',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _deletePayment(context, o, p),
                        icon: const Icon(Icons.close, size: 16, color: KekiColors.text2),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  const SizedBox(width: 110, child: Text('Saldo', style: label)),
                  Text(o.paid ? 'Pagado ✓' : cop(o.balance),
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: o.paid ? KekiColors.green : KekiColors.red)),
                ],
              ),
              if (o.stockApplied)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text('Los ingredientes de este pedido ya se descontaron del inventario.',
                      style: TextStyle(fontSize: 12, color: KekiColors.text2)),
                ),
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        Wrap(
          spacing: 4,
          children: [
            IconButton(
              tooltip: 'Borrar pedido',
              onPressed: () async {
                final ok = await confirm(context,
                    title: '¿Borrar el pedido #${o.number}?',
                    message: 'Se borra del todo (no cuenta en ventas). Si solo '
                        'no se va a hacer, mejor cancélalo.');
                if (ok && context.mounted) {
                  await StoreScope.read(context).deleteOrder(o.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
              icon: const Icon(Icons.delete_outline, color: KekiColors.red),
            ),
            if (o.status.isOpen)
              TextButton(
                onPressed: () async {
                  final ok = await confirm(context,
                      title: '¿Cancelar el pedido #${o.number}?',
                      message: o.stockApplied
                          ? 'Los ingredientes que se descontaron vuelven al inventario.'
                          : 'El pedido queda como cancelado.',
                      confirmLabel: 'Cancelar pedido');
                  if (ok && context.mounted) {
                    await StoreScope.read(context).setOrderStatus(o, OrderStatus.cancelado);
                  }
                },
                child: const Text('Cancelar pedido', style: TextStyle(color: KekiColors.red)),
              ),
            if (o.status == OrderStatus.cancelado)
              TextButton(
                onPressed: () => StoreScope.read(context).setOrderStatus(o, OrderStatus.pendiente),
                child: const Text('Reabrir'),
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => showWhatsappDialog(context, o),
              icon: const Icon(Icons.chat_outlined, size: 18),
              label: const Text('WhatsApp'),
            ),
            OutlinedButton.icon(
              onPressed: () => printComanda(context, o),
              icon: const Icon(Icons.print_outlined, size: 18),
              label: const Text('Comanda'),
            ),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                showOrderForm(context, order: o);
              },
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Editar'),
            ),
            if (!o.paid && o.status != OrderStatus.cancelado)
              OutlinedButton.icon(
                onPressed: () => _pay(context, o),
                icon: const Icon(Icons.attach_money, size: 18),
                label: const Text('Registrar pago'),
              ),
            if (next != null && o.status != OrderStatus.cancelado)
              FilledButton(
                onPressed: () => StoreScope.read(context).setOrderStatus(o, next),
                child: Text('Marcar como ${next.label}'),
              ),
          ],
        ),
      ],
    );
  }
}
