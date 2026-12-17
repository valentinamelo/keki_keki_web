// Dónde se guardan los datos: en la nube (Firestore, `firestore_storage.dart`)
// o en memoria para las pruebas. Cada colección guarda documentos JSON por id.

import 'dart:async';
import 'dart:convert';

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

/// Todos los documentos: colección → (id → documento).
typedef AllDocs = Map<String, Map<String, Map<String, dynamic>>>;

/// Una colección que cambió (por ejemplo, desde otro dispositivo), con
/// todos sus documentos como quedaron.
typedef CollectionChange = ({String collection, Map<String, Map<String, dynamic>> docs});

/// Contrato del almacenamiento: leer todo, guardar y borrar documentos.
abstract class Storage {
  /// Todas las colecciones.
  Future<AllDocs> loadAll();

  Future<void> put(String collection, String id, Map<String, dynamic> doc);

  Future<void> delete(String collection, String id);

  /// Deja exactamente [all] (importar un respaldo, borrar todo).
  Future<void> replaceAll(AllDocs all);

  /// Borra todo.
  Future<void> clear() => replaceAll({});

  /// Colecciones que cambiaron después de [loadAll], también por cambios
  /// hechos desde otro dispositivo.
  Stream<CollectionChange> get changes => const Stream.empty();

  /// Mensajes de error al guardar (sin permiso, sin espacio…).
  Stream<String> get errors => const Stream.empty();
}

/// Almacenamiento en memoria (pruebas). [remote] simula un cambio hecho
/// desde otro dispositivo.
class MemoryStorage extends Storage {
  final AllDocs data = {
    for (final c in kCollections) c: {},
  };

  final StreamController<CollectionChange> _changes = StreamController.broadcast(sync: true);

  @override
  Stream<CollectionChange> get changes => _changes.stream;

  /// Guarda [doc] (o lo borra si es `null`) como si viniera de otro
  /// dispositivo y avisa del cambio.
  void remote(String collection, String id, Map<String, dynamic>? doc) {
    if (doc == null) {
      data[collection]!.remove(id);
    } else {
      data[collection]![id] = _copy(doc);
    }
    _changes.add((collection: collection, docs: Map.of(data[collection]!)));
  }

  static Map<String, dynamic> _copy(Map<String, dynamic> doc) =>
      jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;

  @override
  Future<AllDocs> loadAll() async => {
        for (final e in data.entries) e.key: Map.of(e.value),
      };

  @override
  Future<void> put(String collection, String id, Map<String, dynamic> doc) async =>
      data[collection]![id] = _copy(doc);

  @override
  Future<void> delete(String collection, String id) async => data[collection]!.remove(id);

  @override
  Future<void> replaceAll(AllDocs all) async {
    for (final c in kCollections) {
      data[c] = {
        for (final d in (all[c] ?? const {}).entries) d.key: _copy(d.value),
      };
    }
  }
}
