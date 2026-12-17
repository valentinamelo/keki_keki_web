// Gastos: registro por mes y categoría. Una compra de ingrediente suma la
// cantidad al inventario y actualiza su precio.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../models/models.dart';
import '../web/browser.dart';
import '../widgets/common.dart';
import 'invoice_import.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _category;

  /// Descarga los gastos del mes en CSV (se abre con Excel).
  void _exportCsv(List<Expense> list) {
    final store = StoreScope.read(context);
    String cell(String s) => '"${s.replaceAll('"', '""')}"';
    final b = StringBuffer('Fecha;Categoría;Descripción;Proveedor;Ingrediente;Cantidad;Valor\n');
    for (final e in list) {
      final ing = store.ingredients[e.ingredientId];
      b.writeln([
        '${e.date.year}-${e.date.month.toString().padLeft(2, '0')}-${e.date.day.toString().padLeft(2, '0')}',
        cell(e.category),
        cell(e.description),
        cell(e.supplier),
        cell(ing?.name ?? ''),
        cell(e.isPurchase ? '${number(e.qty)} ${e.unit.symbol}' : ''),
        e.amount,
      ].join(';'));
    }
    // El BOM hace que Excel lea bien las tildes.
    downloadText('gastos-${_month.year}-${_month.month.toString().padLeft(2, '0')}.csv',
        '﻿$b', mime: 'text/csv');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final inMonth = store.expenseList
        .where((e) => e.date.year == _month.year && e.date.month == _month.month)
        .toList();
    final list = inMonth.where((e) => _category == null || e.category == _category).toList();
    final total = list.fold(0, (s, e) => s + e.amount);

    return PageBody(
      title: 'Gastos',
      subtitle: '${monthName(_month)} · ${list.length} registros · ${cop(total)}',
      actions: [
        IconButton(
          tooltip: 'Mes anterior',
          onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          tooltip: 'Mes siguiente',
          onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
          icon: const Icon(Icons.chevron_right),
        ),
        OutlinedButton.icon(
          onPressed: list.isEmpty ? null : () => _exportCsv(list),
          icon: const Icon(Icons.download, size: 18),
          label: const Text('Exportar a Excel'),
        ),
        OutlinedButton.icon(
          onPressed: () => showInvoiceImport(context),
          icon: const Icon(Icons.receipt_long_outlined, size: 18),
          label: const Text('Importar factura'),
        ),
        FilledButton.icon(
          onPressed: () => showExpenseForm(context),
          icon: const Icon(Icons.add),
          label: const Text('Nuevo gasto'),
        ),
      ],
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Todas'),
              selected: _category == null,
              onSelected: (_) => setState(() => _category = null),
            ),
            for (final c in kExpenseCategories)
              if (inMonth.any((e) => e.category == c))
                ChoiceChip(
                  label: Text('$c · ${cop(inMonth.where((e) => e.category == c).fold(0, (s, e) => s + e.amount))}'),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                ),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          child: list.isEmpty
              ? EmptyState(
                  icon: Icons.payments_outlined,
                  title: 'Sin gastos en ${monthName(_month)}',
                  action: FilledButton.icon(
                    onPressed: () => showExpenseForm(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Nuevo gasto'),
                  ),
                )
              : Column(
                  children: [
                    const TableHeader(['Fecha', 'Categoría', 'Descripción', 'Valor', ''],
                        flex: [2, 2, 5, 2, 2]),
                    for (final e in list) _ExpenseRow(expense: e),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.expense});

  final Expense expense;

  @override
  Widget build(BuildContext context) {
    final e = expense;
    final ing = StoreScope.of(context).ingredients[e.ingredientId];
    final detail = [
      if (e.isPurchase)
        '+${friendlyQty(e.qty, e.unit)} de ${ing?.name ?? 'ingrediente borrado'} al inventario',
      if (e.supplier.isNotEmpty) e.supplier,
    ].join(' · ');
    if (isCompact(context)) {
      return MobileRow(
        onTap: () => showExpenseForm(context, expense: e),
        title: Text(e.description),
        lines: [
          Text('${shortDate(e.date)} · ${e.category}'),
          if (detail.isNotEmpty) Text(detail),
        ],
        trailing: Text(cop(e.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          RowAction('Editar', Icons.edit_outlined, () => showExpenseForm(context, expense: e)),
          RowAction('Borrar', Icons.delete_outline, () => _delete(context), color: KekiColors.red),
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: KekiColors.border))),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(shortDate(e.date))),
          Expanded(flex: 2, child: Align(alignment: Alignment.centerLeft, child: Tag(e.category, color: KekiColors.blueDeep))),
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.description),
                if (detail.isNotEmpty)
                  Text(detail, style: const TextStyle(fontSize: 12, color: KekiColors.text2)),
              ],
            ),
          ),
          Expanded(
              flex: 2,
              child: Text(cop(e.amount), style: const TextStyle(fontWeight: FontWeight.w600))),
          Expanded(
            flex: 2,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Editar',
                  onPressed: () => showExpenseForm(context, expense: e),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                IconButton(
                  tooltip: 'Borrar',
                  onPressed: () => _delete(context),
                  icon: const Icon(Icons.delete_outline, size: 20, color: KekiColors.red),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

extension on _ExpenseRow {
  Future<void> _delete(BuildContext context) async {
    final e = expense;
    final ok = await confirm(context,
        title: '¿Borrar este gasto?',
        message: e.isPurchase
            ? 'La cantidad comprada se resta del inventario.'
            : '${e.description} · ${cop(e.amount)}');
    if (ok && context.mounted) {
      await StoreScope.read(context).deleteExpense(e.id);
    }
  }
}

/// Formulario de gasto. Con [purchaseOf] se abre como compra de ese
/// ingrediente.
Future<void> showExpenseForm(BuildContext context,
        {Expense? expense, Ingredient? purchaseOf}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _ExpenseForm(expense: expense, purchaseOf: purchaseOf),
    );

class _ExpenseForm extends StatefulWidget {
  const _ExpenseForm({this.expense, this.purchaseOf});

  final Expense? expense;
  final Ingredient? purchaseOf;

  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  final _formKey = GlobalKey<FormState>();
  late final Expense? _e = widget.expense;
  late final Ingredient? _p = widget.purchaseOf;
  late DateTime _date = _e?.date ?? DateTime.now();
  late String _category = _e?.category ?? (_p != null ? 'Ingredientes' : 'Ingredientes');
  late final _description = TextEditingController(
      text: _e?.description ?? (_p != null ? 'Compra de ${_p.name}' : ''));
  late final _amount = TextEditingController(text: _e == null ? '' : '${_e.amount}');
  late final _supplier = TextEditingController(text: _e?.supplier ?? _p?.supplier ?? '');
  late bool _purchase = _p != null || (_e?.isPurchase ?? false);
  late String? _ingredientId = _p?.id ?? _e?.ingredientId;
  late final _qty = TextEditingController(
      text: _e != null && _e.isPurchase ? number(_e.qty, decimals: 3) : '');
  late Unit _unit = _e?.isPurchase == true ? _e!.unit : _p?.unit ?? Unit.kg;

  /// Presentación comprada (opcional) y cuántos paquetes.
  String? _presentationId;
  final _packs = TextEditingController(text: '1');

  Presentation? _presentationOf(Ingredient? ing) =>
      ing?.presentations.where((p) => p.id == _presentationId).firstOrNull;

  /// Llena cantidad, unidad, valor y proveedor con la presentación elegida.
  void _fillFromPresentation(Ingredient ing) {
    final p = _presentationOf(ing);
    if (p == null) return;
    final n = parseNumber(_packs.text) ?? 1;
    _unit = p.unit;
    _qty.text = number(p.qty * n, decimals: 3);
    _amount.text = '${(p.price * n).round()}';
    if (_supplier.text.trim().isEmpty) _supplier.text = p.store;
  }

  @override
  void dispose() {
    for (final c in [_description, _amount, _supplier, _qty, _packs]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<bool> _save() async {
    if (!_formKey.currentState!.validate()) return false;
    final store = StoreScope.read(context);
    final qty = parseNumber(_qty.text) ?? 0;
    if (_purchase) {
      final ing = store.ingredients[_ingredientId];
      if (ing == null || qty <= 0) {
        showSnack(context, 'Elige el ingrediente y la cantidad comprada');
        return false;
      }
      if (ing.toStockUnit(qty, _unit) == null) {
        showSnack(context, 'No se pueden pasar ${_unit.plural} a ${ing.unit.plural}');
        return false;
      }
    }
    // Si se pagó otro precio por la presentación, queda actualizado.
    final ing = store.ingredients[_ingredientId];
    final pres = _purchase ? _presentationOf(ing) : null;
    final packs = parseNumber(_packs.text) ?? 1;
    if (ing != null && pres != null && packs > 0) {
      final paid = (int.parse(_amount.text) / packs).round();
      if (paid != pres.price) {
        await store.saveIngredient(ing.copyWith(presentations: [
          for (final p in ing.presentations) p.id == pres.id ? p.copyWith(price: paid) : p,
        ]));
      }
    }
    await store.saveExpense(Expense(
      id: _e?.id ?? newId(),
      date: _date,
      category: _category,
      description: _description.text.trim(),
      amount: int.parse(_amount.text),
      supplier: _supplier.text.trim(),
      ingredientId: _purchase ? _ingredientId : null,
      qty: _purchase ? qty : 0,
      unit: _unit,
    ));
    if (mounted) {
      showSnack(context, _purchase ? 'Compra registrada y sumada al inventario' : 'Gasto guardado');
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final labels = store.ingredientLabels();
    final ing = store.ingredients[_ingredientId];
    final qty = parseNumber(_qty.text) ?? 0;
    final amount = int.tryParse(_amount.text) ?? 0;
    final inStock = ing?.toStockUnit(qty, _unit);

    return FormDialog(
      title: _e != null
          ? 'Editar gasto'
          : _p != null
              ? 'Compra de ${_p.name}'
              : 'Nuevo gasto',
      onSave: _save,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FieldRow([
              FieldCell(
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setState(() => _date = d);
                  },
                  icon: const Icon(Icons.event, size: 18),
                  label: Text(dateWithYear(_date)),
                ),
                half: true,
              ),
              FieldCell(
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _category,
                  decoration: const InputDecoration(labelText: 'Categoría'),
                  items: [
                    for (final c in kExpenseCategories) DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (c) => setState(() => _category = c ?? _category),
                ),
                half: true,
              ),
            ], crossAxisAlignment: CrossAxisAlignment.center),
            const SizedBox(height: 12),
            TextFormField(
              controller: _description,
              autofocus: _p == null && _e == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Descripción'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe qué fue' : null,
            ),
            const SizedBox(height: 12),
            FieldRow([
              FieldCell(
                TextFormField(
                  controller: _amount,
                  autofocus: _p != null,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Valor pagado', prefixText: '\$ '),
                  validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0 ? 'Escribe el valor' : null,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              FieldCell(
                TextFormField(
                  controller: _supplier,
                  decoration: const InputDecoration(labelText: 'Proveedor (opcional)'),
                ),
              ),
            ], crossAxisAlignment: CrossAxisAlignment.center),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _purchase,
              onChanged: _p != null ? null : (v) => setState(() => _purchase = v),
              title: const Text('Es compra de un ingrediente'),
              subtitle: const Text('Suma la cantidad al inventario y actualiza su precio'),
            ),
            if (_purchase) ...[
              FieldRow([
                FieldCell(
                  DropdownButtonFormField<String>(
                    initialValue: _ingredientId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Ingrediente'),
                    items: [
                      for (final i in store.ingredientList)
                        DropdownMenuItem(
                            value: i.id,
                            child: Text(labels[i.id]!, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: _p != null
                        ? null
                        : (id) => setState(() {
                            _ingredientId = id;
                            _presentationId = null;
                            _unit = store.ingredients[id]?.unit ?? _unit;
                          }),
                  ),
                  flex: 3,
                ),
              ], crossAxisAlignment: CrossAxisAlignment.center),
              if (ing != null && ing.presentations.isNotEmpty) ...[
                const SizedBox(height: 12),
                FieldRow([
                  FieldCell(
                    DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue: _presentationId,
                      decoration: const InputDecoration(labelText: 'Presentación'),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Otra / escribir la cantidad'),
                        ),
                        for (final p in ing.presentations)
                          DropdownMenuItem<String?>(
                            value: p.id,
                            child: Text(
                              [
                                if (p.preferred) '★',
                                if (p.brand.isNotEmpty) p.brand,
                                '${number(p.qty)} ${p.unit.symbol}',
                                cop(p.price),
                              ].join(' '),
                            ),
                          ),
                      ],
                      onChanged: (id) => setState(() {
                        _presentationId = id;
                        _fillFromPresentation(ing);
                      }),
                    ),
                    flex: 3,
                  ),
                  FieldCell(
                    TextFormField(
                      controller: _packs,
                      enabled: _presentationId != null,
                      decoration: const InputDecoration(labelText: 'Paquetes'),
                      onChanged: (_) => setState(() => _fillFromPresentation(ing)),
                    ),
                    width: 110,
                  ),
                ], crossAxisAlignment: CrossAxisAlignment.center),
              ],
              const SizedBox(height: 12),
              FieldRow([
                FieldCell(
                  TextFormField(
                    controller: _qty,
                    decoration: const InputDecoration(labelText: 'Cantidad'),
                    onChanged: (_) => setState(() {}),
                  ),
                  half: true,
                ),
                FieldCell(
                  DropdownButtonFormField<Unit>(
                    // La clave lo redibuja cuando la presentación cambia la unidad.
                    key: ValueKey(_unit),
                    isExpanded: true,
                    initialValue: _unit,
                    decoration: const InputDecoration(labelText: 'Unidad'),
                    items: [
                      for (final u in Unit.values)
                        DropdownMenuItem(value: u, child: Text(u.symbol)),
                    ],
                    onChanged: (u) => setState(() => _unit = u ?? _unit),
                  ),
                  width: 110,
                  half: true,
                ),
              ], crossAxisAlignment: CrossAxisAlignment.center),
              if (ing != null && inStock != null && inStock > 0 && amount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    ing.presentations.isEmpty
                        ? 'Entran ${friendlyQty(inStock, ing.unit)} · nuevo precio '
                            '${cop(amount / inStock)}/${ing.unit.symbol}'
                            '${ing.costPerUnit > 0 ? ' (antes ${cop(ing.costPerUnit)})' : ''}'
                        : 'Entran ${friendlyQty(inStock, ing.unit)}. '
                            '${_presentationOf(ing) == null ? 'El costo en recetas lo fija la presentación preferida.' : 'Si el valor cambió, se actualiza el precio de esa presentación.'}',
                    style: const TextStyle(fontSize: 12.5, color: KekiColors.blueDeep),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
