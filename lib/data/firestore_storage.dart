// Datos en la nube (Cloud Firestore): los mismos en el celular y en el
// computador, y al día en tiempo real. Sin internet se sigue trabajando con
// la copia del navegador y los cambios se suben al volver la conexión.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'storage.dart';

/// Escrituras por lote (Firestore permite hasta 500).
const int _kBatchSize = 400;

class FirestoreStorage extends Storage {
  FirestoreStorage(this._db);

  final FirebaseFirestore _db;
  final StreamController<CollectionChange> _changes = StreamController.broadcast();
  final StreamController<String> _errors = StreamController.broadcast();
  final List<StreamSubscription<Object?>> _subs = [];

  /// Ids conocidos por colección (para borrar todo sin volver a leer).
  final Map<String, Set<String>> _known = {for (final c in kCollections) c: {}};

  @override
  Stream<CollectionChange> get changes => _changes.stream;

  @override
  Stream<String> get errors => _errors.stream;

  /// Escucha cada colección: la primera lectura es [loadAll]; las
  /// siguientes (cambios de aquí o de otro dispositivo) van a [changes].
  @override
  Future<AllDocs> loadAll() async {
    await _cancel();
    final result = <String, Map<String, Map<String, dynamic>>>{};
    final first = <Future<void>>[];
    for (final c in kCollections) {
      final done = Completer<void>();
      first.add(done.future);
      _subs.add(_db.collection(c).snapshots().listen(
        (s) {
          final docs = {for (final d in s.docs) d.id: d.data()};
          _known[c] = docs.keys.toSet();
          if (!done.isCompleted) {
            result[c] = docs;
            done.complete();
          } else if (s.docChanges.isNotEmpty) {
            _changes.add((collection: c, docs: docs));
          }
        },
        onError: (Object e) {
          if (!done.isCompleted) {
            done.completeError(e);
          } else {
            _errors.add(describeError(e));
          }
        },
      ));
    }
    await Future.wait(first);
    return result;
  }

  // Las escrituras no se esperan: Firestore las aplica enseguida en la copia
  // local y las sube cuando hay conexión (esperarlas dejaría la pantalla
  // quieta sin internet). Si el servidor las rechaza, se avisa en [errors].

  @override
  Future<void> put(String collection, String id, Map<String, dynamic> doc) async {
    _known[collection]!.add(id);
    _watch(_db.collection(collection).doc(id).set(doc));
  }

  @override
  Future<void> delete(String collection, String id) async {
    _known[collection]!.remove(id);
    _watch(_db.collection(collection).doc(id).delete());
  }

  @override
  Future<void> replaceAll(AllDocs all) async {
    final ops = <void Function(WriteBatch)>[];
    for (final c in kCollections) {
      final keep = all[c] ?? const {};
      for (final id in _known[c]!.where((id) => !keep.containsKey(id))) {
        final ref = _db.collection(c).doc(id);
        ops.add((b) => b.delete(ref));
      }
      for (final d in keep.entries) {
        final ref = _db.collection(c).doc(d.key);
        ops.add((b) => b.set(ref, d.value));
      }
      _known[c] = keep.keys.toSet();
    }
    for (var i = 0; i < ops.length; i += _kBatchSize) {
      final batch = _db.batch();
      for (final op in ops.skip(i).take(_kBatchSize)) {
        op(batch);
      }
      _watch(batch.commit());
    }
  }

  void _watch(Future<void> write) {
    write.catchError((Object e) => _errors.add(describeError(e)));
  }

  Future<void> _cancel() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
  }

  /// Deja de escuchar (al cerrar sesión).
  Future<void> close() async {
    await _cancel();
    await _changes.close();
    await _errors.close();
  }
}

/// Mensaje en español para un error de Firestore.
String describeError(Object e) {
  final code = e is FirebaseException ? e.code : '';
  return switch (code) {
    'permission-denied' => 'Esta cuenta no tiene permiso para guardar en el panel.',
    'resource-exhausted' => 'Se pasó el límite gratis de Firebase por hoy. Intenta mañana.',
    'unavailable' => 'No hay conexión con Firebase. Se reintentará solo.',
    _ => 'No se pudo guardar: $e',
  };
}
