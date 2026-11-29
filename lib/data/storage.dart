// Dónde se guardan los datos: en el navegador (IndexedDB, con Hive) o en
// memoria para las pruebas. Cada colección guarda documentos JSON por id.

import 'dart:convert';

import 'package:hive_ce_flutter/hive_flutter.dart';

/// Colecciones que maneja el panel.
const List<String> kCollections = [
  'ingredientes',
  'movimientos',
  'recetas',
  'productos',
  'pedidos',
  'gastos',
  'ajustes',
];

/// Contrato del almacenamiento: leer todo, guardar y borrar documentos.
abstract class Storage {
  /// Todas las colecciones: nombre → (id → documento).
  Future<Map<String, Map<String, Map<String, dynamic>>>> loadAll();

  Future<void> put(String collection, String id, Map<String, dynamic> doc);

  Future<void> delete(String collection, String id);

  /// Borra todo (antes de importar un respaldo).
  Future<void> clear();
}

/// Guarda en IndexedDB del navegador. Los datos quedan en ESE navegador y
/// en esa dirección (por ejemplo http://localhost:8080).
class HiveStorage implements Storage {
  final Map<String, Box<String>> _boxes = {};

  /// Abre las cajas de Hive; se llama una vez al iniciar la app.
  Future<void> open() async {
    await Hive.initFlutter();
    for (final c in kCollections) {
      _boxes[c] = await Hive.openBox<String>('keki_$c');
    }
  }

  @override
  Future<Map<String, Map<String, Map<String, dynamic>>>> loadAll() async => {
        for (final c in kCollections)
          c: {
            for (final key in _boxes[c]!.keys)
              key as String: Map<String, dynamic>.from(
                  jsonDecode(_boxes[c]!.get(key)!) as Map),
          },
      };

  @override
  Future<void> put(String collection, String id, Map<String, dynamic> doc) =>
      _boxes[collection]!.put(id, jsonEncode(doc));

  @override
  Future<void> delete(String collection, String id) =>
      _boxes[collection]!.delete(id);

  @override
  Future<void> clear() async {
    for (final b in _boxes.values) {
      await b.clear();
    }
  }
}

/// Almacenamiento en memoria (pruebas).
class MemoryStorage implements Storage {
  final Map<String, Map<String, Map<String, dynamic>>> data = {
    for (final c in kCollections) c: {},
  };

  @override
  Future<Map<String, Map<String, Map<String, dynamic>>>> loadAll() async => {
        for (final e in data.entries) e.key: Map.of(e.value),
      };

  @override
  Future<void> put(String collection, String id, Map<String, dynamic> doc) async =>
      data[collection]![id] = jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;

  @override
  Future<void> delete(String collection, String id) async =>
      data[collection]!.remove(id);

  @override
  Future<void> clear() async {
    for (final c in data.values) {
      c.clear();
    }
  }
}
