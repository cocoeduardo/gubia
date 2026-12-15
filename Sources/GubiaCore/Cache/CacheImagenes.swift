import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Versiones reducidas de las imágenes para pintarlas en pantalla.
///
/// Una foto de 12 megapíxeles ocupa ~48 MB descomprimida; en pantalla casi nunca hacen falta más de
/// 2048 píxeles. Por eso:
///  - En memoria se guardan solo copias reducidas, con un tope total (NSCache las suelta si el Mac
///    necesita RAM) y agrupadas por proyecto para liberarlas al cerrar el proyecto.
///  - En disco se guardan esas copias reducidas para no tener que volver a decodificar la foto
///    original (la caché de disco tiene el límite de Ajustes).
public final class CacheImagenes: @unchecked Sendable {
    /// Tamaños que se generan (lado mayor, en píxeles).
    public static let escalones = [256, 512, 1024, 2048, 4096]

    private final class Caja {
        let imagen: CGImage
        init(_ i: CGImage) { imagen = i }
    }

    private let memoria = NSCache<NSString, Caja>()
    private let disco: CacheDisco?
    private let cerrojo = NSLock()
    private var clavesPorGrupo: [String: Set<String>] = [:]

    public init(limiteMemoriaBytes: Int = 200 * 1024 * 1024, disco: CacheDisco?) {
        memoria.totalCostLimit = limiteMemoriaBytes
        self.disco = disco
    }

    /// Escalón adecuado para mostrar algo de `pixelesNecesarios` sin pasarse del original.
    public static func escalon(para pixelesNecesarios: CGFloat, original: CGSize) -> Int {
        let ladoOriginal = Int(max(original.width, original.height))
        let necesario = Int(pixelesNecesarios.rounded(.up))
        let e = escalones.first { $0 >= necesario } ?? escalones.last!
        return min(e, max(ladoOriginal, 1))
    }

    /// Imagen ya en memoria (no bloquea nunca).
    public func enMemoria(huella: String, lado: Int) -> CGImage? {
        memoria.object(forKey: Self.clave(huella, lado) as NSString)?.imagen
    }

    /// Devuelve la copia reducida: memoria → disco → decodificar el original. Llamar fuera del hilo principal.
    /// Con `guardarEnMemoria: false` (imprimir/exportar) la imagen no se queda ocupando RAM.
    public func cargar(huella: String, original: URL, lado: Int, grupo: String, guardarEnMemoria: Bool = true) -> CGImage? {
        let clave = Self.clave(huella, lado)
        if let i = enMemoria(huella: huella, lado: lado) { return i }

        var imagen: CGImage?
        if let datos = disco?.datos(clave), let fuente = CGImageSourceCreateWithData(datos as CFData, nil) {
            imagen = CGImageSourceCreateImageAtIndex(fuente, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        }
        if imagen == nil {
            imagen = Self.reducir(original, lado: lado)
            if let imagen, let datos = Self.png(imagen) { disco?.guardar(datos, clave: clave) }
        }
        guard let imagen else { return nil }
        guard guardarEnMemoria else { return imagen }
        memoria.setObject(Caja(imagen), forKey: clave as NSString, cost: imagen.bytesPerRow * imagen.height)
        cerrojo.lock(); clavesPorGrupo[grupo, default: []].insert(clave); cerrojo.unlock()
        return imagen
    }

    /// Libera de la memoria todo lo de un proyecto (al cerrarlo o cambiar a otro).
    public func liberar(grupo: String) {
        cerrojo.lock()
        let claves = clavesPorGrupo.removeValue(forKey: grupo) ?? []
        cerrojo.unlock()
        for c in claves { memoria.removeObject(forKey: c as NSString) }
    }

    public func liberarTodo() {
        cerrojo.lock(); clavesPorGrupo.removeAll(); cerrojo.unlock()
        memoria.removeAllObjects()
    }

    /// Decodifica directamente a tamaño reducido (sin cargar nunca la foto entera en memoria).
    public static func reducir(_ url: URL, lado: Int) -> CGImage? {
        guard let fuente = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let opciones: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: lado
        ]
        return CGImageSourceCreateThumbnailAtIndex(fuente, 0, opciones as CFDictionary)
    }

    static func png(_ imagen: CGImage) -> Data? {
        let datos = NSMutableData()
        guard let destino = CGImageDestinationCreateWithData(datos, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destino, imagen, nil)
        return CGImageDestinationFinalize(destino) ? datos as Data : nil
    }

    static func clave(_ huella: String, _ lado: Int) -> String { "\(huella)-\(lado)" }
}
