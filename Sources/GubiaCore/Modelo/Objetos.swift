import CoreGraphics
import Foundation

/// Cualquier cosa colocada en las hojas.
public enum Objeto: Codable, Equatable, Identifiable, Sendable {
    case imagen(ObjetoImagen)
    case texto(ObjetoTexto)
    case medida(ObjetoMedida)

    public var id: UUID {
        switch self {
        case .imagen(let o): o.id
        case .texto(let o): o.id
        case .medida(let o): o.id
        }
    }

    /// Rectángulo que ocupa (mm).
    public var marco: CGRect {
        switch self {
        case .imagen(let o): o.marco
        case .texto(let o): o.marco
        case .medida(let o): CGRect(x: min(o.inicio.x, o.fin.x), y: min(o.inicio.y, o.fin.y),
                                   width: abs(o.fin.x - o.inicio.x), height: abs(o.fin.y - o.inicio.y))
        }
    }

    public mutating func desplazar(_ v: CGVector) {
        switch self {
        case .imagen(var o): o.marco = o.marco.offsetBy(dx: v.dx, dy: v.dy); self = .imagen(o)
        case .texto(var o): o.marco = o.marco.offsetBy(dx: v.dx, dy: v.dy); self = .texto(o)
        case .medida(var o):
            o.inicio = CGPoint(x: o.inicio.x + v.dx, y: o.inicio.y + v.dy)
            o.fin = CGPoint(x: o.fin.x + v.dx, y: o.fin.y + v.dy)
            self = .medida(o)
        }
    }

    public var imagen: ObjetoImagen? { if case .imagen(let o) = self { o } else { nil } }
    public var texto: ObjetoTexto? { if case .texto(let o) = self { o } else { nil } }
    public var medida: ObjetoMedida? { if case .medida(let o) = self { o } else { nil } }
}

public struct ObjetoImagen: Codable, Equatable, Sendable {
    public var id = UUID()
    /// Nombre del archivo dentro del proyecto (SHA-256 del contenido).
    public var huella: String
    public var pixeles: CGSize
    public var marco: CGRect

    public init(id: UUID = UUID(), huella: String, pixeles: CGSize, marco: CGRect) {
        self.id = id
        self.huella = huella
        self.pixeles = pixeles
        self.marco = marco
    }

    public var proporcion: CGFloat { pixeles.height > 0 ? pixeles.width / pixeles.height : 1 }

    /// Cambia el ancho manteniendo SIEMPRE la proporción (las imágenes nunca se deforman).
    public mutating func fijarAncho(_ ancho: CGFloat) {
        let centro = marco.centro
        let w = max(ancho, 5)
        marco = CGRect(x: centro.x - w / 2, y: centro.y - w / proporcion / 2, width: w, height: w / proporcion)
    }

    public mutating func fijarAlto(_ alto: CGFloat) {
        fijarAncho(max(alto, 5) * proporcion)
    }

    /// Rectángulo más grande con la proporción de la imagen que cabe dentro de `area`, centrado.
    public static func encajar(proporcion: CGFloat, en area: CGRect) -> CGRect {
        var w = area.width
        var h = w / proporcion
        if h > area.height { h = area.height; w = h * proporcion }
        return CGRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h)
    }
}

public enum AlineacionTexto: String, Codable, Sendable, CaseIterable {
    case izquierda, centro, derecha
}

public struct ObjetoTexto: Codable, Equatable, Sendable {
    public static let tamanoMinimo: CGFloat = 24
    public static let tamanoMaximo: CGFloat = 400

    public var id = UUID()
    public var marco: CGRect
    public var texto: String
    /// Familia visible ("Great Vibes") y nombre PostScript de la variante ("GreatVibes-Regular").
    public var familia: String
    public var fuente: String
    /// Tamaño en puntos tipográficos (lo que mide en papel).
    public var tamano: CGFloat
    public var alineacion: AlineacionTexto = .centro

    public init(id: UUID = UUID(), marco: CGRect, texto: String, familia: String, fuente: String,
                tamano: CGFloat, alineacion: AlineacionTexto = .centro) {
        self.id = id
        self.marco = marco
        self.texto = texto
        self.familia = familia
        self.fuente = fuente
        self.tamano = min(max(tamano, Self.tamanoMinimo), Self.tamanoMaximo)
        self.alineacion = alineacion
    }
}

public struct ObjetoMedida: Codable, Equatable, Sendable {
    public var id = UUID()
    public var inicio: CGPoint
    public var fin: CGPoint

    public init(id: UUID = UUID(), inicio: CGPoint, fin: CGPoint) {
        self.id = id
        self.inicio = inicio
        self.fin = fin
    }

    public var longitud: CGFloat { hypot(fin.x - inicio.x, fin.y - inicio.y) }
    public var texto: String { Unidades.textoCM(longitud) }
    public var puntoMedio: CGPoint { CGPoint(x: (inicio.x + fin.x) / 2, y: (inicio.y + fin.y) / 2) }

    /// Distancia de un punto al segmento (para poder pinchar sobre la línea).
    public func distancia(a p: CGPoint) -> CGFloat {
        let dx = fin.x - inicio.x, dy = fin.y - inicio.y
        let largo2 = dx * dx + dy * dy
        guard largo2 > 0 else { return hypot(p.x - inicio.x, p.y - inicio.y) }
        let t = max(0, min(1, ((p.x - inicio.x) * dx + (p.y - inicio.y) * dy) / largo2))
        return hypot(p.x - (inicio.x + t * dx), p.y - (inicio.y + t * dy))
    }
}
