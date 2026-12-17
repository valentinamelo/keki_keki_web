// Importar una factura de compra: la factura electrónica (XML de la DIAN) o
// una foto leída en el navegador (OCR, sin internet). Siempre pasa por una
// revisión línea por línea antes de sumar nada al inventario.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../logic/invoice.dart';
import '../models/models.dart';
import '../web/browser.dart';
import '../widgets/common.dart';
import 'inventory_screen.dart';

/// Pregunta de dónde sale la factura, la lee y abre la revisión.
Future<void> showInvoiceImport(BuildContext context) async {
  final source = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Importar factura'),
      children: [
        _SourceOption(
          icon: Icons.description_outlined,
          title: 'Factura electrónica (XML)',
          subtitle: 'El archivo .xml que llega al correo (si viene en .zip, '
              'ábrelo primero con doble clic). Los datos son exactos.',
          onTap: () => Navigator.pop(context, 'xml'),
        ),
        _SourceOption(
          icon: Icons.photo_camera_outlined,
          title: 'Foto de la factura',
          subtitle: 'Se lee en este computador, sin internet. Es aproximado: '
              'revisa cada línea antes de guardar.',
          onTap: () => Navigator.pop(context, 'foto'),
        ),
      ],
    ),
  );
  if (source == null || !context.mounted) return;

  ParsedInvoice? invoice;
  String? rawText;
  if (source == 'xml') {
    final text = await pickTextFile(accept: '.xml,text/xml');
    if (text == null || !context.mounted) return;
    try {
      invoice = parseDianXml(text);
    } on FormatException catch (e) {
      showSnack(context, '${e.message}. Elige el archivo .xml de la factura.');
      return;
    }
  } else {
    final image = await pickImageDataUrl();
    if (image == null || !context.mounted) return;
    rawText = await _readPhoto(context, image);
    if (rawText == null || !context.mounted) return;
    invoice = parseReceiptText(rawText);
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _InvoiceReview(invoice: invoice!, rawText: rawText),
  );
}

/// Lee la foto mostrando el avance. `null` si falla.
Future<String?> _readPhoto(BuildContext context, String image) async {
  final progress = ValueNotifier<double>(0);
  final nav = Navigator.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      title: const Text('Leyendo la foto…'),
      content: ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (_, v, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(value: v <= 0 ? null : v),
            const SizedBox(height: 10),
            const Text('La primera vez tarda un poco más mientras prepara el lector.',
                style: TextStyle(fontSize: 12.5, color: KekiColors.text2)),
          ],
        ),
      ),
    ),
  );
  try {
    return await recognizeText(image, onProgress: (p) => progress.value = p);
  } catch (e) {
    if (context.mounted) showSnack(context, 'No se pudo leer la foto: $e');
    return null;
  } finally {
    nav.pop();
    progress.dispose();
  }
}

class _SourceOption extends StatelessWidget {
  const _SourceOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 460,
        child: ListTile(
          leading: Icon(icon, color: KekiColors.blueDeep),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),
          onTap: onTap,
        ),
      );
}

// ---------------------------------------------------------------------------
// Revisión
// ---------------------------------------------------------------------------

/// Cómo entra una línea: una presentación existente ([presentationId]), una
/// presentación nueva sacada del tamaño de la descripción, u otra cantidad.
const _newPres = '_nueva';
const _other = '_otra';

class _Row {
  _Row(InvoiceLine line)
      : description = TextEditingController(text: line.description),
        packs = TextEditingController(
            text: line.unit == null ? number(line.qty, decimals: 3) : '1'),
        amount = TextEditingController(text: '${line.amount}'),
        otherQty = TextEditingController(
            text: line.unit == null ? '' : number(line.qty, decimals: 3)),
        otherUnit = line.unit ?? Unit.g,
        size = sizeFromText(line.description),
        soldByMeasure = line.unit != null;

  final TextEditingController description, packs, amount, otherQty;
  Unit otherUnit;

  /// Tamaño del paquete que dice la descripción.
  final ({double qty, Unit unit})? size;

  /// Vendido por peso o volumen (no por paquetes).
  final bool soldByMeasure;
  bool include = true;
  String? ingredientId;

  /// Id de presentación, [_newPres] u [_other].
  String mode = _other;

  void dispose() {
    for (final c in [description, packs, amount, otherQty]) {
      c.dispose();
    }
  }
}

class _InvoiceReview extends StatefulWidget {
  const _InvoiceReview({required this.invoice, this.rawText});

  final ParsedInvoice invoice;
  final String? rawText;

  @override
  State<_InvoiceReview> createState() => _InvoiceReviewState();
}

class _InvoiceReviewState extends State<_InvoiceReview> {
  late final _supplier = TextEditingController(text: widget.invoice.supplier);
  late final _number = TextEditingController(text: widget.invoice.number);
  late DateTime _date = widget.invoice.date ?? DateTime.now();
  final List<_Row> _rows = [];
  final List<_Row> _removed = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final store = StoreScope.read(context);
    for (final line in widget.invoice.lines) {
      final row = _Row(line);
      final m = suggestMatch(line.description, store.ingredients, store.invoiceMatches);
      row.ingredientId = m?.ingredientId;
      row.include = m != null;
      _pickMode(row, store.ingredients[row.ingredientId], m?.presentationId);
      _rows.add(row);
    }
  }

  @override
  void dispose() {
    _supplier.dispose();
    _number.dispose();
    for (final r in [..._rows, ..._removed]) {
      r.dispose();
    }
    super.dispose();
  }

  /// Elige cómo entra la línea según el ingrediente y lo que sugiere.
  void _pickMode(_Row row, Ingredient? ing, String? presentationId) {
    if (row.soldByMeasure || ing == null) {
      row.mode = _other;
    } else if (presentationId != null) {
      row.mode = presentationId;
    } else if (row.size != null) {
      row.mode = _newPres;
    } else {
      row.mode = _other;
    }
  }

  /// Lo que entra al inventario con esta línea, o `null` si falta algo.
  ({double qty, Unit unit})? _entry(_Row r, Ingredient? ing) {
    if (ing == null) return null;
    final packs = parseNumber(r.packs.text) ?? 0;
    if (r.mode == _other) {
      final q = parseNumber(r.otherQty.text) ?? 0;
      return q > 0 ? (qty: q, unit: r.otherUnit) : null;
    }
    if (r.mode == _newPres) {
      return r.size == null || packs <= 0 ? null : (qty: r.size!.qty * packs, unit: r.size!.unit);
    }
    final p = ing.presentations.where((p) => p.id == r.mode).firstOrNull;
    return p == null || packs <= 0 ? null : (qty: p.qty * packs, unit: p.unit);
  }

  Future<void> _createIngredient(_Row r) async {
    final amount = int.tryParse(r.amount.text) ?? 0;
    final packs = parseNumber(r.packs.text) ?? 1;
    final desc = r.description.text;
    final size = r.size;
    final created = await showIngredientForm(
      context,
      initialName: guessIngredientName(desc),
      initialPresentation: size == null
          ? null
          : Presentation(
              id: newId(),
              brand: guessBrand(desc, guessIngredientName(desc)),
              qty: size.qty,
              unit: size.unit,
              price: packs > 0 ? (amount / packs).round() : amount,
              store: _supplier.text.trim(),
              preferred: true,
            ),
    );
    if (created == null || !mounted) return;
    setState(() {
      r.ingredientId = created.id;
      r.include = true;
      _pickMode(r, created, suggestPresentation(desc, created));
    });
  }

  Future<void> _save() async {
    final store = StoreScope.read(context);
    final rows = <InvoicePurchase>[];
    for (final r in _rows.where((r) => r.include)) {
      final ing = store.ingredients[r.ingredientId];
      final entry = _entry(r, ing);
      final amount = int.tryParse(r.amount.text) ?? 0;
      if (ing == null || entry == null || amount <= 0) {
        showSnack(context,
            'Completa «${r.description.text}» (ingrediente, cantidad y valor) o desmárcala');
        return;
      }
      if (ing.toStockUnit(entry.qty, entry.unit) == null) {
        showSnack(context,
            '«${r.description.text}»: no se pueden pasar ${entry.unit.plural} a ${ing.unit.plural}');
        return;
      }
      final packs = parseNumber(r.packs.text) ?? 1;
      rows.add(InvoicePurchase(
        description: r.description.text.trim(),
        amount: amount,
        ingredientId: ing.id,
        presentationId: r.mode == _newPres || r.mode == _other ? null : r.mode,
        newPresentation: r.mode == _newPres
            ? Presentation(
                id: newId(),
                brand: guessBrand(r.description.text, ing.name),
                qty: r.size!.qty,
                unit: r.size!.unit,
                price: 0,
                store: _supplier.text.trim(),
              )
            : null,
        packs: packs,
        qty: entry.qty,
        unit: entry.unit,
      ));
    }
    if (rows.isEmpty) {
      showSnack(context, 'Marca al menos una línea para registrar');
      return;
    }
    setState(() => _saving = true);
    final skipped = await store.importInvoice(
      rows: rows,
      date: _date,
      supplier: _supplier.text.trim(),
      number: _number.text.trim(),
    );
    if (!mounted) return;
    Navigator.pop(context);
    showSnack(
        context,
        skipped.isEmpty
            ? 'Se registraron ${rows.length} compras y se sumaron al inventario'
            : 'Se registraron ${rows.length - skipped.length}; no se pudo: ${skipped.join(', ')}');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final ingredients = store.ingredientList;
    final included = _rows.where((r) => r.include);
    final sum = included.fold(0, (s, r) => s + (int.tryParse(r.amount.text) ?? 0));
    final total = widget.invoice.total;

    return AlertDialog(
      title: const Text('Revisar factura'),
      content: SizedBox(
        width: 900,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _supplier,
                      decoration: const InputDecoration(labelText: 'Proveedor'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _number,
                      decoration: const InputDecoration(labelText: 'N.º de factura'),
                    ),
                  ),
                  const SizedBox(width: 10),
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
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Revisa cada línea: el ingrediente, cómo entra al inventario (la '
                'presentación o la cantidad) y el valor pagado. Las líneas sin '
                'marcar no se guardan. Lo que corrijas se recuerda para la próxima factura.',
                style: TextStyle(fontSize: 12.5, color: KekiColors.text2),
              ),
              const SizedBox(height: 10),
              if (_rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('No se encontraron productos. Agrega las líneas a mano.',
                      style: TextStyle(color: KekiColors.amber)),
                ),
              for (final r in _rows) _rowCard(r, ingredients, store.ingredients),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() =>
                      _rows.add(_Row(InvoiceLine(description: '', amount: 0))..include = true)),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Agregar línea'),
                ),
              ),
              if (widget.rawText != null)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Ver el texto leído de la foto',
                      style: TextStyle(fontSize: 13.5)),
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      color: KekiColors.bg,
                      child: SelectableText(widget.rawText!,
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                    ),
                  ],
                ),
              const Divider(height: 24),
              Wrap(
                spacing: 20,
                children: [
                  Text('${included.length} línea(s) marcadas · ${cop(sum)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (total != null)
                    Text(
                      'Total de la factura: ${cop(total)}'
                      '${total != sum ? ' (diferencia ${cop(total - sum)})' : ' ✓'}',
                      style: TextStyle(
                          color: total == sum ? KekiColors.green : KekiColors.text2),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancelar')),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.inventory_2_outlined, size: 18),
          label: Text('Registrar ${included.length} compra(s)'),
        ),
      ],
    );
  }

  Widget _rowCard(_Row r, List<Ingredient> ingredients, Map<String, Ingredient> byId) {
    final labels = StoreScope.of(context).ingredientLabels();
    final ing = byId[r.ingredientId];
    final entry = _entry(r, ing);
    final amount = int.tryParse(r.amount.text) ?? 0;
    final inStock = entry == null ? null : ing!.toStockUnit(entry.qty, entry.unit);
    final String info;
    if (!r.include) {
      info = 'No se guarda';
    } else if (ing == null) {
      info = 'Elige el ingrediente o créalo';
    } else if (entry == null) {
      info = 'Falta la cantidad';
    } else if (inStock == null) {
      info = 'No se pueden pasar ${entry.unit.plural} a ${ing.unit.plural}';
    } else {
      info = 'Entran ${friendlyQty(inStock, ing.unit)}'
          '${amount > 0 && inStock > 0 ? ' · ${unitPrice(amount / inStock)} por ${ing.unit.symbol}' : ''}';
    }
    final digits = [FilteringTextInputFormatter.digitsOnly];

    return Opacity(
      opacity: r.include ? 1 : 0.55,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        decoration: BoxDecoration(
          border: Border.all(color: KekiColors.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Checkbox(
                  value: r.include,
                  onChanged: (v) => setState(() => r.include = v ?? false),
                ),
                Expanded(
                  flex: 5,
                  child: TextField(
                    controller: r.description,
                    decoration: const InputDecoration(labelText: 'En la factura'),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 80,
                  child: TextField(
                    controller: r.packs,
                    enabled: r.mode != _other,
                    decoration: const InputDecoration(labelText: 'Paquetes'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 130,
                  child: TextField(
                    controller: r.amount,
                    inputFormatters: digits,
                    decoration: const InputDecoration(labelText: 'Valor', prefixText: '\$ '),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                IconButton(
                  tooltip: 'Quitar línea',
                  onPressed: () => setState(() {
                    _rows.remove(r);
                    _removed.add(r);
                  }),
                  icon: const Icon(Icons.close, size: 18, color: KekiColors.text2),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 48, right: 40),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String?>(
                      key: ValueKey('ing-${r.ingredientId}'),
                      isExpanded: true,
                      initialValue: ing?.id,
                      decoration: const InputDecoration(labelText: 'Ingrediente'),
                      items: [
                        const DropdownMenuItem<String?>(
                            value: '_crear', child: Text('➕ Crear ingrediente…')),
                        for (final i in ingredients)
                          DropdownMenuItem<String?>(
                              value: i.id,
                              child: Text(labels[i.id]!, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (id) {
                        if (id == '_crear') {
                          _createIngredient(r);
                          return;
                        }
                        setState(() {
                          r.ingredientId = id;
                          r.include = id != null;
                          final i = byId[id];
                          _pickMode(r, i, i == null ? null : suggestPresentation(r.description.text, i));
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('mode-${r.ingredientId}-${r.mode}'),
                      isExpanded: true,
                      initialValue: r.mode,
                      decoration: const InputDecoration(labelText: 'Entra como'),
                      items: [
                        for (final p in ing?.presentations ?? const <Presentation>[])
                          DropdownMenuItem(
                              value: p.id,
                              child: Text(presentationLabel(p), overflow: TextOverflow.ellipsis)),
                        if (r.size != null && ing != null && !r.soldByMeasure)
                          DropdownMenuItem(
                            value: _newPres,
                            child: Text(
                              'Nueva: ${[guessBrand(r.description.text, ing.name), '${number(r.size!.qty)} ${r.size!.unit.symbol}'].where((t) => t.isNotEmpty).join(' ')}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        const DropdownMenuItem(value: _other, child: Text('Otra cantidad…')),
                      ],
                      onChanged: (v) => setState(() => r.mode = v ?? _other),
                    ),
                  ),
                  if (r.mode == _other) ...[
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: r.otherQty,
                        decoration: const InputDecoration(labelText: 'Cantidad'),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 90,
                      child: DropdownButtonFormField<Unit>(
                        isExpanded: true,
                        initialValue: r.otherUnit,
                        decoration: const InputDecoration(labelText: 'Unidad'),
                        items: [
                          for (final u in Unit.values)
                            DropdownMenuItem(value: u, child: Text(u.symbol)),
                        ],
                        onChanged: (u) => setState(() => r.otherUnit = u ?? r.otherUnit),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 48, top: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(info,
                    style: TextStyle(
                        fontSize: 12.5,
                        color: r.include && (ing == null || entry == null || inStock == null)
                            ? KekiColors.amber
                            : KekiColors.blueDeep)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
