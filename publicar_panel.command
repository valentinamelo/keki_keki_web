#!/bin/zsh
# Publica el panel de Keki Keki en internet (Firebase Hosting) y sube las
# reglas de seguridad. Doble clic en este archivo (en Finder).
#
# Después de publicar, el celular y el computador ven la versión nueva al
# recargar la página. Los datos no se tocan: están en Firestore.

cd "$(dirname "$0")" || exit 1

if grep -q "\['PEGA_AQUI_TU_UID'\]" firestore.rules; then
  echo "Falta poner tu UID en firestore.rules (ver README.md)."
  read
  exit 1
fi

echo "Revisando el código…"
flutter analyze || { echo "El análisis encontró problemas."; read; exit 1; }
flutter test || { echo "Alguna prueba falló: no se publica."; read; exit 1; }

echo "Compilando el panel…"
flutter build web --release --no-web-resources-cdn || { echo "No se pudo compilar."; read; exit 1; }

echo "Publicando…"
firebase deploy --only hosting,firestore:rules || { echo "No se pudo publicar."; read; exit 1; }

echo ""
echo "Listo. Recarga el panel en tus dispositivos para ver la versión nueva."
read
