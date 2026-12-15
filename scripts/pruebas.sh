#!/bin/sh
# Batería de pruebas completa de Gubia. Lánzala antes de publicar cada versión.
#
#   scripts/pruebas.sh
#
# 1. Pruebas del núcleo (swift test): guardado, carpetas, cachés, versiones, actualizaciones…
# 2. Compila Gubia.app.
# 3. Abre la app en modo pruebas (biblioteca temporal, sin tocar tus datos) y prueba de verdad:
#    carpetas, arrastrar imágenes, texto, medidas, hojas, guías, guardado, imprimir, exportar,
#    menús, diálogos, tamaños de ventana, modo oscuro, fluidez (fps) y memoria.
#    Las capturas quedan en build/pruebas/capturas para revisarlas.
set -e
cd "$(dirname "$0")/.."

echo "━━ 1/3 Pruebas del núcleo ━━"
swift test 2>&1 | grep -E "✔ Suite|✘|error|passed after|failed" || true
swift test >/dev/null 2>&1 || { echo "✘ Fallan pruebas del núcleo (ejecuta: swift test)"; exit 1; }

echo "━━ 2/3 Compilando ━━"
scripts/compilar.sh | tail -1

echo "━━ 3/3 Pruebas de la app ━━"
SALIDA="$(pwd)/build/pruebas"
set +e
Gubia.app/Contents/MacOS/Gubia --pruebas "$SALIDA" > build/pruebas.log 2>&1
CODIGO=$?
set -e
cat "$SALIDA/resumen.txt" 2>/dev/null || { echo "✘ La app no terminó las pruebas. Mira build/pruebas.log"; exit 1; }
[ $CODIGO -eq 0 ] && echo "✔ Todo correcto" || echo "✘ Hay pruebas que fallan"
exit $CODIGO
