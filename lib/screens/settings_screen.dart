// Ajustes: nombre del negocio, respaldo (exportar/importar), datos de
// ejemplo y borrar todo.

import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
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

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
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
          title: 'Respaldo',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Todo se guarda en este navegador, en esta dirección. Si borras los '
                'datos del navegador, usas otro navegador u otro computador, no '
                'los verás. Descarga un respaldo seguido (por ejemplo, cada semana) '
                'y guárdalo en Drive o en una memoria.',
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
                    'inventario y gastos de este navegador.'),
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
