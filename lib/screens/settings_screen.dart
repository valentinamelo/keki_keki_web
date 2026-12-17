// Ajustes: nombre del negocio, respaldo (exportar/importar), datos de
// ejemplo y borrar todo.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../logic/costing.dart';
import '../web/browser.dart';
import '../widgets/common.dart';

/// Descarga el respaldo completo como JSON y anota la fecha. Se usa desde
/// Ajustes y desde el aviso de Inicio.
Future<void> downloadBackup(BuildContext context) async {
  final store = StoreScope.read(context);
  final now = DateTime.now();
  final stamp = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
  downloadText('keki-respaldo-$stamp.json',
      const JsonEncoder.withIndent('  ').convert(store.exportData(at: now)));
  await store.markBackedUp(now);
  if (context.mounted) showSnack(context, 'Respaldo descargado');
}

/// «Último respaldo: hoy», «… hace 3 días» o «Nunca has descargado…».
String backupStatus(DateTime? last, {DateTime? now}) {
  if (last == null) return 'Nunca has descargado un respaldo.';
  final days = dayOf(now ?? DateTime.now()).difference(dayOf(last)).inDays;
  final when = switch (days) {
    0 => 'hoy',
    1 => 'ayer',
    _ => 'hace $days días (${dateWithYear(last)})',
  };
  return 'Último respaldo: $when.';
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _name = TextEditingController(text: StoreScope.read(context).businessName);
  late final CostSettings _cost = StoreScope.read(context).costSettings;
  late final _hourly = TextEditingController(
      text: _cost.hourlyRate == 0 ? '' : '${_cost.hourlyRate}');
  late final _overhead = TextEditingController(
      text: _cost.overheadRate == 0 ? '' : number(_cost.overheadRate * 100));

  @override
  void dispose() {
    for (final c in [_name, _hourly, _overhead]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveCosts() async {
    final percent = parseNumber(_overhead.text) ?? 0;
    await StoreScope.read(context).setCostSettings(CostSettings(
      hourlyRate: int.tryParse(_hourly.text) ?? 0,
      overheadRate: percent.clamp(0, 500) / 100,
    ));
    if (mounted) showSnack(context, 'Costos guardados: los productos se recalculan');
  }

  Future<void> _import() async {
    final text = await pickTextFile();
    if (text == null || !mounted) return;
    final ok = await confirm(context,
        title: '¿Restaurar este respaldo?',
        message: 'Se reemplaza TODO lo que hay ahora por el contenido del archivo.',
        confirmLabel: 'Restaurar');
    if (!ok || !mounted) return;
    try {
      await StoreScope.read(context)
          .importData(Map<String, dynamic>.from(jsonDecode(text) as Map));
      if (mounted) showSnack(context, 'Respaldo restaurado');
    } catch (e) {
      if (mounted) showSnack(context, 'No se pudo leer el archivo: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return PageBody(
      title: 'Ajustes',
      subtitle: 'Datos del negocio y respaldo de la información',
      children: [
        if (store.onSignOut != null) ...[
          SectionCard(
            title: 'Cuenta',
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Entraste como ${store.account ?? '—'}. Los datos están en la nube '
                    'y se ven igual en el celular y en el computador.',
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await confirm(context,
                        title: '¿Cerrar sesión?',
                        message: 'Para volver a entrar en este dispositivo necesitarás '
                            'tu correo y tu clave.',
                        confirmLabel: 'Cerrar sesión');
                    if (ok) await store.onSignOut!();
                  },
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        SectionCard(
          title: 'Negocio',
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Nombre (sale en las comandas)'),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () async {
                  await store.setBusinessName(_name.text);
                  if (context.mounted) showSnack(context, 'Nombre guardado');
                },
                child: const Text('Guardar'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Costos',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Para que el costo de cada producto incluya algo más que los '
                'ingredientes y el empaque. Si los dejas vacíos, no se suman.',
                style: TextStyle(height: 1.45),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _hourly,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Valor de tu hora de trabajo',
                        prefixText: '\$ ',
                        helperText: 'Lo que quieres ganar por hora',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _overhead,
                      decoration: const InputDecoration(
                        labelText: 'Costos indirectos',
                        suffixText: '%',
                        helperText: 'Gas, luz, agua… sobre los ingredientes',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: FilledButton(
                      onPressed: _saveCosts,
                      child: const Text('Guardar'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Los minutos de trabajo de cada producto se anotan en Productos › Editar.',
                style: TextStyle(fontSize: 12, color: KekiColors.text2),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Respaldo',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Todo se guarda en la nube (Firebase) y se ve igual en todos tus '
                'dispositivos. Por eso, lo que se borra por error se borra en todos. '
                'Descarga un respaldo seguido (por ejemplo, cada semana) y guárdalo '
                'en Drive o en una memoria.',
                style: TextStyle(height: 1.45),
              ),
              const SizedBox(height: 10),
              Text(
                backupStatus(store.lastBackup),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: store.backupDue() ? KekiColors.red : KekiColors.green,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: () => downloadBackup(context),
                    icon: const Icon(Icons.download),
                    label: const Text('Descargar respaldo'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _import,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Restaurar respaldo'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Datos de ejemplo',
          child: Row(
            children: [
              const Expanded(
                child: Text('Carga ingredientes, recetas, productos, pedidos y gastos '
                    'de ejemplo para conocer el panel. Reemplaza lo que haya.'),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: () async {
                  final ok = await confirm(context,
                      title: '¿Cargar datos de ejemplo?',
                      message: 'Se borra lo que hay ahora y se cargan los ejemplos.',
                      confirmLabel: 'Cargar');
                  if (ok && context.mounted) {
                    await StoreScope.read(context).loadSampleData();
                    if (context.mounted) showSnack(context, 'Datos de ejemplo cargados');
                  }
                },
                child: const Text('Cargar ejemplos'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Zona peligrosa',
          child: Row(
            children: [
              const Expanded(
                child: Text('Borra todos los pedidos, recetas, productos, '
                    'inventario y gastos, en todos tus dispositivos.'),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: KekiColors.red),
                onPressed: () async {
                  final ok = await confirm(context,
                      title: '¿Borrar todo?',
                      message: 'No se puede deshacer. Descarga un respaldo antes.',
                      confirmLabel: 'Borrar todo');
                  if (ok && context.mounted) {
                    await StoreScope.read(context).clearAll();
                    if (context.mounted) showSnack(context, 'Se borró todo');
                  }
                },
                child: const Text('Borrar todo'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
