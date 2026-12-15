#!/bin/sh
# Archiva la versión actual en "Versiones anteriores/V<n>" y prepara la siguiente (n+1).
# Ejecutar ANTES de empezar a hacer cambios para una versión nueva.
#
#   scripts/nueva_version.sh
set -e
cd "$(dirname "$0")/.."

ACTUAL=$(cat VERSION | tr -d '[:space:]')
DESTINO="Versiones anteriores/V$ACTUAL"
[ -e "$DESTINO" ] && { echo "✘ Ya existe $DESTINO"; exit 1; }

mkdir -p "$DESTINO"
rsync -a \
  --exclude ".build" --exclude "build" --exclude ".git" --exclude "Versiones anteriores" \
  ./ "$DESTINO/"

SIGUIENTE=$((ACTUAL + 1))
echo "$SIGUIENTE" > VERSION
printf "\n## Versión %s\n\n- \n" "$SIGUIENTE" >> NOVEDADES.md

echo "✔ V$ACTUAL archivada en «$DESTINO»"
echo "✔ Ahora trabajas en la versión $SIGUIENTE (apunta las novedades en NOVEDADES.md)"
