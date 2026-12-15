#!/bin/sh
# Compila Gubia en modo "release" y deja Gubia.app en la raíz del proyecto.
# También prepara Gubia.zip y Gubia.zip.sha256 en build/ para publicar en GitHub.
#
#   scripts/compilar.sh
set -e
cd "$(dirname "$0")/.."

VERSION=$(cat VERSION | tr -d '[:space:]')
REPO=$(cat REPOSITORIO 2>/dev/null | tr -d '[:space:]' || true)

echo "▸ Compilando Gubia $VERSION…"
swift build -c release --arch arm64 2>&1 | grep -E "error|warning: |Compiling|Build" || true
BIN=$(swift build -c release --arch arm64 --show-bin-path)/Gubia
[ -f "$BIN" ] || { echo "✘ No se ha generado el ejecutable"; exit 1; }

[ -f Recursos/AppIcon.icns ] || swift scripts/generar_icono.swift Recursos

APP=Gubia.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Gubia"
cp Recursos/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
sed -e "s/__VERSION__/$VERSION/g" -e "s#__REPOSITORIO__#$REPO#g" Recursos/Info.plist > "$APP/Contents/Info.plist"

# Firma local ("ad hoc"): suficiente para usarla en casa.
codesign --force --deep --sign - "$APP" >/dev/null

mkdir -p build
rm -f build/Gubia.zip build/Gubia.zip.sha256
ditto -c -k --keepParent "$APP" build/Gubia.zip
shasum -a 256 build/Gubia.zip | awk '{print $1 "  Gubia.zip"}' > build/Gubia.zip.sha256

echo "✔ Gubia.app $VERSION lista en $(pwd)/$APP"
