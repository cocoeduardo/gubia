import CoreGraphics

public enum Orientacion: String, Codable, Sendable, CaseIterable {
    case vertical, horizontal
}

public enum Lado: String, Sendable, CaseIterable {
    case arriba, abajo, izquierda, derecha
}

/// Cuadrícula de hojas A4 (columnas × filas). Las medidas son milímetros y el origen está arriba a la izquierda.
public struct DisposicionHojas: Codable, Equatable, Sendable {
    public static let a4 = CGSize(width: 210, height: 297)
    public static let maximoPorLado = 4

    public var orientacion: Orientacion = .vertical
    public var columnas: Int = 1
    public var filas: Int = 1

    public init(orientacion: Orientacion = .vertical, columnas: Int = 1, filas: Int = 1) {
        self.orientacion = orientacion
        self.columnas = columnas
        self.filas = filas
    }

    public var numeroDeHojas: Int { columnas * filas }

    public var tamanoHoja: CGSize {
        orientacion == .vertical ? Self.a4 : CGSize(width: Self.a4.height, height: Self.a4.width)
    }

    public var tamanoTotal: CGSize {
        CGSize(width: tamanoHoja.width * CGFloat(columnas), height: tamanoHoja.height * CGFloat(filas))
    }

    public var limites: CGRect { CGRect(origin: .zero, size: tamanoTotal) }

    /// Rectángulos de cada hoja, por filas (de izquierda a derecha y de arriba abajo).
    public var rectangulosHojas: [CGRect] {
        var r: [CGRect] = []
        for fila in 0..<filas {
            for columna in 0..<columnas {
                r.append(CGRect(x: CGFloat(columna) * tamanoHoja.width,
                                y: CGFloat(fila) * tamanoHoja.height,
                                width: tamanoHoja.width, height: tamanoHoja.height))
            }
        }
        return r
    }

    /// Hoja que contiene el punto (o la más cercana).
    public func hoja(en punto: CGPoint) -> CGRect {
        rectangulosHojas.min { distancia($0, punto) < distancia($1, punto) } ?? limites
    }

    public func puedeAnadir(_ lado: Lado) -> Bool {
        switch lado {
        case .izquierda, .derecha: return columnas < Self.maximoPorLado
        case .arriba, .abajo: return filas < Self.maximoPorLado
        }
    }

    public func puedeQuitar(_ lado: Lado) -> Bool {
        switch lado {
        case .izquierda, .derecha: return columnas > 1
        case .arriba, .abajo: return filas > 1
        }
    }

    /// Añade una fila o columna. Devuelve el desplazamiento que hay que aplicar al contenido
    /// para que se quede donde estaba respecto a las hojas existentes.
    @discardableResult
    public mutating func anadir(_ lado: Lado) -> CGVector {
        guard puedeAnadir(lado) else { return .zero }
        switch lado {
        case .derecha: columnas += 1; return .zero
        case .abajo: filas += 1; return .zero
        case .izquierda: columnas += 1; return CGVector(dx: tamanoHoja.width, dy: 0)
        case .arriba: filas += 1; return CGVector(dx: 0, dy: tamanoHoja.height)
        }
    }

    @discardableResult
    public mutating func quitar(_ lado: Lado) -> CGVector {
        guard puedeQuitar(lado) else { return .zero }
        switch lado {
        case .derecha: columnas -= 1; return .zero
        case .abajo: filas -= 1; return .zero
        case .izquierda: columnas -= 1; return CGVector(dx: -tamanoHoja.width, dy: 0)
        case .arriba: filas -= 1; return CGVector(dx: 0, dy: -tamanoHoja.height)
        }
    }

    /// "21 × 29,7 cm"
    public var textoTamanoTotal: String {
        "\(Unidades.numeroCM(tamanoTotal.width)) × \(Unidades.numeroCM(tamanoTotal.height)) cm"
    }

    private func distancia(_ r: CGRect, _ p: CGPoint) -> CGFloat {
        if r.contains(p) { return 0 }
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return dx * dx + dy * dy
    }
}
