// Versión vacía de las funciones del navegador, para las pruebas.

/// Descarga [content] como archivo [fileName].
void downloadText(String fileName, String content, {String mime = 'application/json'}) {}

/// Abre el selector de archivos y devuelve el texto del archivo elegido.
Future<String?> pickTextFile({String accept = '.json'}) async => null;

/// Abre [html] en una pestaña nueva y lanza la impresión.
/// Devuelve `false` si el navegador bloqueó la pestaña.
bool printHtml(String html) => false;

/// Abre [url] en una pestaña nueva. Devuelve `false` si se bloqueó.
bool openUrl(String url) {
  lastOpenedUrl = url;
  return true;
}

/// Último enlace abierto con [openUrl] (para revisarlo en las pruebas).
String? lastOpenedUrl;

/// Pide al navegador almacenamiento persistente.
void requestPersistentStorage() {}
