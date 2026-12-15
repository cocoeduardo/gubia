import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Un proyecto en disco: una carpeta "Nombre.gubia" que el Finder muestra como un único archivo.
///
///     Mirlo.gubia/
///       proyecto.json        ← la composición (se reescribe de forma atómica en cada guardado)
///       imagenes/<huella>.jpg ← imágenes originales, nunca se modifican
///       versiones/<fecha>.json ← copias automáticas (ver Versiones.swift)
public struct PaqueteProyecto: Sendable {
    public static let extensionArchivo = "gubia"
    public static let tipo = UTType(exportedAs: "es.cocolab.gubia.proyecto", conformingTo: .package)

    public enum Fallo: Error, LocalizedError {
        case noSePuedeLeer(URL)
        case formatoMasNuevo(Int)
        case imagenNoValida

        public var errorDescription: String? {
            switch self {
            case .noSePuedeLeer(let url): "No se puede abrir «\(url.deletingPathExtension().lastPathComponent)»."
            case .formatoMasNuevo: "Este proyecto se hizo con una versión más nueva de Gubia. Actualiza la aplicación."
            case .imagenNoValida: "Ese archivo no es una imagen que Gubia pueda leer."
            }
        }
    }

    public let url: URL
    public init(url: URL) { self.url = url }

    public var urlDocumento: URL { url.appendingPathComponent("proyecto.json") }
    public var urlImagenes: URL { url.appendingPathComponent("imagenes", isDirectory: true) }
    public var urlVersiones: URL { url.appendingPathComponent("versiones", isDirectory: true) }
    public var nombre: String { url.deletingPathExtension().lastPathComponent }
    public var versiones: Versiones { Versiones(carpeta: urlVersiones) }

    // MARK: Crear, leer, guardar

    public static func crear(en url: URL, proyecto: Proyecto = Proyecto()) throws -> PaqueteProyecto {
        let paquete = PaqueteProyecto(url: url)
        try FileManager.default.createDirectory(at: paquete.urlImagenes, withIntermediateDirectories: true)
        try paquete.guardar(proyecto)
        return paquete
    }

    public func cargar() throws -> Proyecto {
        guard let datos = try? Data(contentsOf: urlDocumento) else { throw Fallo.noSePuedeLeer(url) }
        let proyecto = try Self.decodificar(datos)
        guard proyecto.formato <= Proyecto.formatoActual else { throw Fallo.formatoMasNuevo(proyecto.formato) }
        return proyecto
    }

    /// Escritura atómica: se escribe un archivo temporal y se cambia por el bueno de golpe.
    /// Si el Mac se apaga a mitad, el archivo anterior queda intacto.
    public func guardar(_ proyecto: Proyecto) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try Self.codificar(proyecto).write(to: urlDocumento, options: .atomic)
    }

    static func codificar(_ p: Proyecto) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try e.encode(p)
    }

    static func decodificar(_ d: Data) throws -> Proyecto {
        try JSONDecoder().decode(Proyecto.self, from: d)
    }

    // MARK: Imágenes

    public struct ImagenGuardada: Sendable, Equatable {
        public var huella: String
        public var pixeles: CGSize
    }

    /// Copia la imagen dentro del proyecto (si no estaba ya) y devuelve su huella y su tamaño en píxeles.
    public func importarImagen(_ datos: Data) throws -> ImagenGuardada {
        guard let fuente = CGImageSourceCreateWithData(datos as CFData, nil),
              CGImageSourceGetCount(fuente) > 0,
              let pixeles = Self.tamanoPixeles(fuente) else { throw Fallo.imagenNoValida }
        let huella = SHA256.hash(data: datos).map { String(format: "%02x", $0) }.joined()
        let ext = (CGImageSourceGetType(fuente).flatMap { UTType($0 as String)?.preferredFilenameExtension }) ?? "img"
        try FileManager.default.createDirectory(at: urlImagenes, withIntermediateDirectories: true)
        let destino = urlImagenes.appendingPathComponent("\(huella).\(ext)")
        if !FileManager.default.fileExists(atPath: destino.path) {
            try datos.write(to: destino, options: .atomic)
        }
        return ImagenGuardada(huella: huella, pixeles: pixeles)
    }

    public func urlImagen(_ huella: String) -> URL? {
        let archivos = (try? FileManager.default.contentsOfDirectory(at: urlImagenes, includingPropertiesForKeys: nil)) ?? []
        return archivos.first { $0.deletingPathExtension().lastPathComponent == huella }
    }

    /// Borra las imágenes que ya no usa ni el proyecto ni ninguna versión guardada.
    public func limpiarImagenes(enUso: Set<String>) {
        let usadas = enUso.union(versiones.imagenesUsadas())
        let archivos = (try? FileManager.default.contentsOfDirectory(at: urlImagenes, includingPropertiesForKeys: nil)) ?? []
        for archivo in archivos where !usadas.contains(archivo.deletingPathExtension().lastPathComponent) {
            try? FileManager.default.removeItem(at: archivo)
        }
    }

    /// Tamaño real en píxeles, teniendo en cuenta la orientación EXIF (fotos de móvil giradas).
    static func tamanoPixeles(_ fuente: CGImageSource) -> CGSize? {
        guard let p = CGImageSourceCopyPropertiesAtIndex(fuente, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? CGFloat,
              let h = p[kCGImagePropertyPixelHeight] as? CGFloat, w > 0, h > 0 else { return nil }
        let orientacion = p[kCGImagePropertyOrientation] as? Int ?? 1
        return orientacion >= 5 ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
    }
}
