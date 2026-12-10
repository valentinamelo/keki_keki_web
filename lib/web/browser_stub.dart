// Versión vacía de las funciones del navegador, para las pruebas.

/// Descarga [content] como archivo [fileName].
void downloadText(String fileName, String content, {String mime = 'application/json'}) {}

/// Abre el selector de archivos y devuelve el texto del archivo elegido.
/// En las pruebas devuelve [pickedTextForTests].
Future<String?> pickTextFile({String accept = '.json'}) async => pickedTextForTests;

/// Texto que «elige» [pickTextFile] en las pruebas.
String? pickedTextForTests;

/// Abre el selector de imágenes y devuelve la imagen como `data:` URL.
/// En las pruebas devuelve [pickedImageForTests].
Future<String?> pickImageDataUrl() async => pickedImageForTests;

/// Imagen que «elige» [pickImageDataUrl] en las pruebas.
String? pickedImageForTests;

/// Lee el texto de una imagen (OCR). En las pruebas devuelve [ocrTextForTests].
Future<String?> recognizeText(String imageDataUrl,
    {void Function(double progress)? onProgress}) async {
  onProgress?.call(1);
  return ocrTextForTests;
}

/// Texto que «lee» [recognizeText] en las pruebas.
String? ocrTextForTests;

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
