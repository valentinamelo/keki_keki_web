// Funciones del navegador (descargar, abrir archivo, imprimir). En las
// pruebas, que no corren en un navegador, se usa una versión vacía.

export 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';
