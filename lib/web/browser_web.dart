// Funciones del navegador con package:web.

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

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

/// Abre el selector de imágenes (o la cámara en el celular) y devuelve la
/// imagen como `data:` URL, o `null` si se cancela. La imagen no sale del
/// navegador.
Future<String?> pickImageDataUrl() {
  final completer = Completer<String?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/*';
  input.onchange = (web.Event _) {
    final file = input.files?.item(0);
    if (file == null) {
      completer.complete(null);
      return;
    }
    final reader = web.FileReader();
    reader.onload = (web.Event _) {
      completer.complete((reader.result as JSString?)?.toDart);
    }.toJS;
    reader.onerror = (web.Event _) {
      completer.completeError('No se pudo leer la imagen');
    }.toJS;
    reader.readAsDataURL(file);
  }.toJS;
  input.oncancel = (web.Event _) {
    if (!completer.isCompleted) completer.complete(null);
  }.toJS;
  input.click();
  return completer.future;
}

// --- Lector de texto en fotos (Tesseract.js, en web/ocr, sin internet) -----

extension type _Tesseract(JSObject _) implements JSObject {
  external JSPromise<_OcrWorker> createWorker(JSString lang, JSNumber oem, JSObject options);
}

extension type _OcrWorker(JSObject _) implements JSObject {
  external JSPromise<_OcrResult> recognize(JSString image);
  external JSPromise<JSAny?> terminate();
}

extension type _OcrResult(JSObject _) implements JSObject {
  external _OcrData get data;
}

extension type _OcrData(JSObject _) implements JSObject {
  external JSString get text;
}

Future<void>? _ocrScript;

/// Carga `ocr/tesseract.min.js` una sola vez.
Future<void> _loadOcr() => _ocrScript ??= () {
      final done = Completer<void>();
      final script = web.HTMLScriptElement()
        ..src = 'ocr/tesseract.min.js'
        ..async = true;
      script.onload = (web.Event _) {
        done.complete();
      }.toJS;
      script.onerror = (web.Event _) {
        _ocrScript = null;
        done.completeError('No se encontró el lector de fotos (ocr/tesseract.min.js)');
      }.toJS;
      web.document.head!.append(script);
      return done.future;
    }();

/// Lee el texto de una imagen con Tesseract, en español y sin internet (los
/// archivos están en `web/ocr`). [onProgress] recibe el avance de 0 a 1.
Future<String?> recognizeText(String imageDataUrl,
    {void Function(double progress)? onProgress}) async {
  await _loadOcr();
  final tesseract = _Tesseract(globalContext['Tesseract']! as JSObject);
  String abs(String path) => Uri.base.resolve(path).toString();
  final options = JSObject()
    ..['workerPath'] = abs('ocr/worker.min.js').toJS
    ..['corePath'] = abs('ocr/').toJS
    ..['langPath'] = abs('ocr/lang').toJS
    ..['logger'] = (JSObject m) {
      final status = (m['status'] as JSString?)?.toDart ?? '';
      final p = (m['progress'] as JSNumber?)?.toDartDouble ?? 0;
      // Solo el reconocimiento cuenta para la barra (cargar es casi instantáneo).
      if (status.contains('recognizing')) onProgress?.call(p);
    }.toJS;
  // 1 = solo el motor LSTM (el de los archivos incluidos).
  final worker = await tesseract.createWorker('spa'.toJS, 1.toJS, options).toDart;
  try {
    final result = await worker.recognize(imageDataUrl.toJS).toDart;
    return result.data.text.toDart;
  } finally {
    await worker.terminate().toDart;
  }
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
