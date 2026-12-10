# Lector de texto en fotos (OCR), sin internet

Archivos de [Tesseract.js](https://github.com/naptha/tesseract.js) copiados aquí
para que el panel lea fotos de facturas **sin conexión**. No se modificaron.

| Archivo | Paquete npm | Licencia |
|---|---|---|
| `tesseract.min.js`, `worker.min.js` | `tesseract.js@5.1.1` (carpeta `dist`) | Apache-2.0 (`LICENSE-tesseract.js.md`) |
| `tesseract-core-simd-lstm.wasm.js`, `tesseract-core-lstm.wasm.js` | `tesseract.js-core@5.1.1` | Apache-2.0 (`LICENSE-tesseract.js-core.txt`) |
| `lang/spa.traineddata.gz` | `@tesseract.js-data/spa@1.0.0` (carpeta `4.0.0_best_int`) | MIT |

El panel los carga desde `lib/web/browser_web.dart` (`recognizeText`) solo cuando
se lee una foto. Se usa el modo LSTM, por eso solo están esos dos motores: el
navegador usa el de SIMD si lo soporta y si no, el otro.

Para actualizarlos: `npm pack` de esos paquetes y copiar los mismos archivos.
