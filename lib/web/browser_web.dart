// Funciones del navegador con package:web.

import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Descarga [content] como archivo [fileName].
void downloadText(String fileName, String content,
    {String mime = 'application/json'}) {
  final blob = web.Blob(
    [content.toJS].toJS,
    web.BlobPropertyBag(type: '$mime;charset=utf-8'),
  );
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName;
  web.document.body!.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(url);
}

/// Abre el selector de archivos y devuelve el texto del archivo elegido, o
/// `null` si se cancela.
Future<String?> pickTextFile({String accept = '.json'}) {
  final completer = Completer<String?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = accept;
  input.onchange = (web.Event _) {
    final file = input.files?.item(0);
    if (file == null) {
      completer.complete(null);
      return;
    }
    file.text().toDart.then(
          (t) => completer.complete(t.toDart),
          onError: (Object e) => completer.completeError(e),
        );
  }.toJS;
  input.oncancel = (web.Event _) {
    if (!completer.isCompleted) completer.complete(null);
  }.toJS;
  input.click();
  return completer.future;
}

/// Abre [html] en una pestaña nueva; la página se imprime sola al cargar.
/// Devuelve `false` si el navegador bloqueó la pestaña.
bool printHtml(String html) {
  final blob = web.Blob(
    [html.toJS].toJS,
    web.BlobPropertyBag(type: 'text/html;charset=utf-8'),
  );
  final url = web.URL.createObjectURL(blob);
  final win = web.window.open(url, '_blank');
  return win != null;
}

/// Abre [url] en una pestaña nueva (por ejemplo, un chat de WhatsApp).
/// Devuelve `false` si el navegador la bloqueó.
bool openUrl(String url) => web.window.open(url, '_blank') != null;

/// Pide al navegador que no borre los datos del panel cuando le falte
/// espacio (almacenamiento persistente). Si no lo permite, no pasa nada.
void requestPersistentStorage() {
  try {
    web.window.navigator.storage.persist();
  } catch (_) {}
}
