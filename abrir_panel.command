#!/bin/zsh
# Abre el panel de Keki Keki en Chrome desde este computador, en
# http://localhost:8787, para probar cambios antes de publicarlos con
# publicar_panel.command. Usa los MISMOS datos de la nube (Firebase).
#
# Doble clic en este archivo (en Finder). La primera vez, y cada vez que
# cambie el código, compila la versión web (tarda menos de un minuto).
# Deja esta ventana de Terminal abierta mientras usas el panel.
#
# Hasta la v1.2.0 los datos vivían en el navegador en esta dirección: se
# pasan a la nube con Ajustes › Descargar respaldo (versión vieja) y
# Restaurar respaldo (versión nueva).

cd "$(dirname "$0")" || exit 1
PORT=8787
URL="http://localhost:$PORT"

if [ ! -f build/web/main.dart.js ] || \
   [ -n "$(find lib web assets pubspec.yaml -newer build/web/main.dart.js -print -quit)" ]; then
  echo "Compilando el panel…"
  flutter build web --release --no-web-resources-cdn || { echo "No se pudo compilar."; read; exit 1; }
fi

if ! lsof -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1; then
  python3 -m http.server $PORT --bind 127.0.0.1 --directory build/web >/dev/null 2>&1 &
  SERVER=$!
  sleep 1
fi

if [ -d "/Applications/Google Chrome.app" ]; then
  open -a "Google Chrome" "$URL"
else
  open "$URL"
fi

echo ""
echo "Panel de Keki Keki abierto en $URL"
echo "Deja esta ventana abierta mientras lo usas. Para cerrarlo: Ctrl + C."
[ -n "$SERVER" ] && wait $SERVER
