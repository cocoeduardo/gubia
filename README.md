# Gubia

Plantillas de talla de madera en hojas A4 para macOS 27 o superior.

## Día a día (en este Mac, el de desarrollo)

| Quiero… | Comando |
|---|---|
| Empezar cambios para una versión nueva | `scripts/nueva_version.sh` |
| Probar todo | `scripts/pruebas.sh` |
| Tener la app compilada en la raíz | `scripts/compilar.sh` |
| Publicar la actualización para casa | `scripts/publicar.sh` |

El detalle de cómo está organizado el código está en `CLAUDE.md`.

## Instalar en el Mac de casa (solo la primera vez)

1. Copia `Gubia.app` a la carpeta **Aplicaciones** del Mac de casa (AirDrop o un pendrive).
2. La primera vez, macOS avisa de que la app no viene de la App Store: abre **Ajustes del Sistema ›
   Privacidad y seguridad** y pulsa **Abrir igualmente** junto a Gubia. Solo hace falta una vez.
3. Al abrirla, elige la carpeta donde se guardarán las tallas.

A partir de ahí, Gubia busca actualizaciones una vez al día y avisa con las novedades: basta con
pulsar **Actualizar ahora**.

## Dónde se guardan las cosas

- Las tallas: en la carpeta elegida, como carpetas normales del Finder. Cada proyecto es un archivo
  `.gubia` (por dentro, su composición y una copia de sus imágenes).
- Copias reducidas de las imágenes (caché): `~/Library/Caches/es.cocolab.gubia`, con el límite que
  se elija en **Gubia › Ajustes** (1 GB por defecto).
