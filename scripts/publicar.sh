#!/bin/sh
# Publica la versión actual en GitHub. Gubia (en el Mac de casa) lo detecta en menos de un día
# y muestra "Hay una actualización disponible" con las novedades de NOVEDADES.md.
#
#   scripts/publicar.sh
#
# Necesita: el archivo REPOSITORIO con "usuario/repositorio" (público) y `gh` con sesión iniciada.
set -e
cd "$(dirname "$0")/.."

VERSION=$(cat VERSION | tr -d '[:space:]')
REPO=$(cat REPOSITORIO 2>/dev/null | tr -d '[:space:]' || true)
[ -n "$REPO" ] || { echo "✘ Falta el archivo REPOSITORIO (por ejemplo: usuario/gubia)"; exit 1; }

if gh release view "v$VERSION" --repo "$REPO" >/dev/null 2>&1; then
  echo "✘ La versión $VERSION ya está publicada. Ejecuta scripts/nueva_version.sh antes de hacer cambios."
  exit 1
fi

echo "━━ Pasando la batería de pruebas ━━"
scripts/pruebas.sh | tail -3

echo "━━ Preparando la publicación ━━"
scripts/compilar.sh | tail -1

# Novedades de esta versión (la sección "## Versión N" de NOVEDADES.md).
NOTAS=build/novedades.md
awk -v v="## Versión $VERSION" '$0==v{dentro=1;next} /^## /{dentro=0} dentro' NOVEDADES.md | sed '/^[[:space:]]*$/d' > "$NOTAS"
[ -s "$NOTAS" ] || { echo "✘ No hay novedades para la versión $VERSION en NOVEDADES.md"; exit 1; }

git add -A
git commit -m "Versión $VERSION" || true
git tag "v$VERSION"
git push origin HEAD --tags

gh release create "v$VERSION" build/Gubia.zip build/Gubia.zip.sha256 \
  --repo "$REPO" --title "Gubia $VERSION" --notes-file "$NOTAS"

echo "✔ Gubia $VERSION publicada en https://github.com/$REPO/releases/tag/v$VERSION"
