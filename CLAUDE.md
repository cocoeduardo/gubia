# Gubia — instrucciones para trabajar en este proyecto

App nativa de macOS 27+ (SwiftUI + AppKit) para preparar plantillas de talla de madera en hojas A4:
colocar imágenes sin deformarlas, medir, guías, imán, texto de dedicatorias, varias hojas, imprimir.
El usuario final es el padre de Eduardo (poca soltura con la tecnología): todo debe ser sencillo,
en español y en castellano de España.

## Antes de cambiar nada: archivar la versión actual

La raíz siempre tiene la ÚLTIMA versión. Antes de empezar cambios para una versión nueva:

    scripts/nueva_version.sh

Copia todo a `Versiones anteriores/V<n>/` (código + Gubia.app) y sube `VERSION` a n+1.
Apunta las novedades de la nueva versión en `NOVEDADES.md` (es el texto que verá el usuario
en el aviso de actualización).

## Comprobar y publicar

    swift test              # pruebas del núcleo (rápidas)
    scripts/pruebas.sh      # batería completa: núcleo + app de verdad (fps, memoria, menús, capturas)
    scripts/compilar.sh     # deja Gubia.app en la raíz y build/Gubia.zip (+ .sha256)
    scripts/publicar.sh     # pruebas + compilar + release en GitHub (la app se actualiza sola)
    GUBIA_RED=1 swift test --filter PruebasActualizacionesRed   # tras publicar: la release se descarga y valida bien

`scripts/pruebas.sh` debe acabar en "Todo correcto" antes de publicar. Las capturas quedan en
`build/pruebas/capturas/` (las vistas SwiftUI con cristal no siempre salen fieles en ellas).
Si añades una función, añade su prueba en `Sources/Gubia/PruebasAutomaticas/` (o en
`Tests/GubiaCoreTests/` si es lógica sin interfaz).

## Mapa del código (lee solo la parte que toques)

GubiaCore (sin interfaz, con tests en Tests/GubiaCoreTests):
- `Modelo/Proyecto.swift` — Proyecto, Guia, Herramienta, EstadoVista. Todo en milímetros.
- `Modelo/Objetos.swift` — Objeto (imagen/texto/medida). Las imágenes NUNCA se deforman (`fijarAncho`).
- `Geometria/Unidades.swift` — mm ↔ pt y textos "13,2 cm".
- `Geometria/DisposicionHojas.swift` — cuadrícula de A4, añadir/quitar por cada lado.
- `Geometria/Iman.swift` — snapping a centros, bordes, guías y otros objetos.
- `Almacenamiento/PaqueteProyecto.swift` — carpeta `.gubia` (proyecto.json + imagenes/). Guardado atómico.
- `Almacenamiento/Versiones.swift` — copias automáticas cada 10 min, máximo 20.
- `Almacenamiento/Biblioteca.swift` — carpetas del Finder: crear, mover, renombrar, papelera.
- `Cache/CacheDisco.swift` — caché con límite (LRU). `Cache/CacheImagenes.swift` — copias reducidas en RAM/disco.
- `Ajustes/Ajustes.swift` — UserDefaults (límite de caché, apariencia clara por defecto…).
- `Actualizaciones/Actualizaciones.swift` — comprobar GitHub una vez al día, descargar, verificar SHA-256 e instalar.

Gubia (app):
- `App/GubiaApp.swift` — arranque, ventana, tamaño mínimo (`Medidas`), guardado al salir.
- `App/ModeloApp.swift` — estado global: biblioteca, proyecto abierto, diálogos, cachés.
- `App/ControladorDocumento.swift` — el proyecto abierto: TODO cambio pasa por `editar` (deshacer + autoguardado).
- `App/VistaRaiz.swift`, `App/BarraHerramientas.swift`, `App/Comandos.swift` — ventana, barra y menús.
- `BarraLateral/` — árbol de carpetas, arrastrar para mover, menú contextual, renombrar.
- `Lienzo/` — AppKit + Core Animation para ir a 60 fps:
  `VistaLienzo.swift` (sincronizar con el modelo, zoom), `+Raton` (herramientas), `+Teclado`, `+Arrastre`
  (soltar imágenes, guías desde las reglas), `VistasObjetos.swift`, `Superposicion.swift` (guías, imán,
  selección), `EditorTexto.swift`, `LienzoRepresentable.swift` (reglas en cm, scroll, zoom).
- `Inspector/` — panel derecho (hojas, imagen, texto con selector de tipografías, medida, ver).
- `Imprimir/` — `ServicioImpresion` (tamaño real, copias, B/N, PDF) y `HojaImprimir`.
- `Versiones/`, `Bienvenida/`, `Ajustes/`, `Actualizaciones/` — sus pantallas.
- `Comun/DibujoHojas.swift` — dibuja una hoja para imprimir/exportar/vistas previas.
- `PruebasAutomaticas/` — batería que se ejecuta dentro de la app (`--pruebas <carpeta>`).

## Reglas de rendimiento (no romperlas)

- Al arrastrar o hacer zoom solo se mueven capas; el modelo se toca al soltar (`mouseUp`).
- Nunca cargar fotos enteras para pintarlas: `CacheImagenes.escalon` + `reducir` (máx. 4096 px).
- Al cerrar/cambiar de proyecto: `ControladorDocumento.cerrar()` libera su grupo de la caché de RAM.
- Cada proyecto abierto tiene su propio lienzo (`.id(ObjectIdentifier(doc))`): el anterior se libera entero.
- Imprimir/exportar cargan imágenes sin dejarlas en RAM (`guardarEnMemoria: false`).
