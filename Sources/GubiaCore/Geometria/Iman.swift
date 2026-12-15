import CoreGraphics

/// Línea a la que se ha "pegado" algo con el imán. Se dibuja en rosa en el lienzo.
public struct LineaIman: Equatable, Sendable {
    public enum Eje: Sendable { case vertical, horizontal }
    public var eje: Eje
    /// Posición en mm (x para verticales, y para horizontales).
    public var posicion: CGFloat
    public var etiqueta: String?

    public init(eje: Eje, posicion: CGFloat, etiqueta: String? = nil) {
        self.eje = eje
        self.posicion = posicion
        self.etiqueta = etiqueta
    }
}

/// Posibles destinos del imán en cada eje.
public struct DestinosIman: Sendable {
    public struct Destino: Sendable {
        public var valor: CGFloat
        public var etiqueta: String?
    }
    public var x: [Destino] = []
    public var y: [Destino] = []

    public init() {}

    /// Bordes y centros de las hojas, guías y bordes/centros de otros objetos.
    public static func para(disposicion: DisposicionHojas, guias: [Guia], otros: [CGRect]) -> DestinosIman {
        var d = DestinosIman()
        let total = disposicion.limites
        d.x.append(Destino(valor: total.midX, etiqueta: disposicion.numeroDeHojas > 1 ? "Centro de las hojas" : "Centro de la hoja"))
        d.y.append(Destino(valor: total.midY, etiqueta: disposicion.numeroDeHojas > 1 ? "Centro de las hojas" : "Centro de la hoja"))
        for hoja in disposicion.rectangulosHojas {
            d.x += [hoja.minX, hoja.maxX].map { Destino(valor: $0) }
            d.y += [hoja.minY, hoja.maxY].map { Destino(valor: $0) }
            if disposicion.numeroDeHojas > 1 {
                d.x.append(Destino(valor: hoja.midX, etiqueta: "Centro de la hoja"))
                d.y.append(Destino(valor: hoja.midY, etiqueta: "Centro de la hoja"))
            }
        }
        for guia in guias {
            switch guia.eje {
            case .vertical: d.x.append(Destino(valor: guia.posicion, etiqueta: "Guía"))
            case .horizontal: d.y.append(Destino(valor: guia.posicion, etiqueta: "Guía"))
            }
        }
        for r in otros {
            d.x += [r.minX, r.midX, r.maxX].map { Destino(valor: $0) }
            d.y += [r.minY, r.midY, r.maxY].map { Destino(valor: $0) }
        }
        return d
    }
}

public struct ResultadoIman: Equatable, Sendable {
    public var desplazamiento: CGVector
    public var lineas: [LineaIman]
}

public enum Iman {
    /// Ajusta un rectángulo que se está moviendo: prueba sus bordes y su centro contra los destinos.
    /// `umbral` está en mm (el lienzo lo calcula a partir del zoom, para que siempre sean ~6 píxeles).
    public static func ajustar(_ rect: CGRect, destinos: DestinosIman, umbral: CGFloat) -> ResultadoIman {
        var lineas: [LineaIman] = []
        let dx = mejor(anclas: [rect.minX, rect.midX, rect.maxX], destinos: destinos.x, umbral: umbral)
        let dy = mejor(anclas: [rect.minY, rect.midY, rect.maxY], destinos: destinos.y, umbral: umbral)
        if let dx { lineas.append(LineaIman(eje: .vertical, posicion: dx.destino.valor, etiqueta: dx.destino.etiqueta)) }
        if let dy { lineas.append(LineaIman(eje: .horizontal, posicion: dy.destino.valor, etiqueta: dy.destino.etiqueta)) }
        return ResultadoIman(desplazamiento: CGVector(dx: dx?.delta ?? 0, dy: dy?.delta ?? 0), lineas: lineas)
    }

    /// Ajusta un único punto (esquinas al redimensionar, extremos de una medida).
    public static func ajustar(_ punto: CGPoint, destinos: DestinosIman, umbral: CGFloat) -> (CGPoint, [LineaIman]) {
        var p = punto
        var lineas: [LineaIman] = []
        if let dx = mejor(anclas: [punto.x], destinos: destinos.x, umbral: umbral) {
            p.x += dx.delta
            lineas.append(LineaIman(eje: .vertical, posicion: dx.destino.valor, etiqueta: dx.destino.etiqueta))
        }
        if let dy = mejor(anclas: [punto.y], destinos: destinos.y, umbral: umbral) {
            p.y += dy.delta
            lineas.append(LineaIman(eje: .horizontal, posicion: dy.destino.valor, etiqueta: dy.destino.etiqueta))
        }
        return (p, lineas)
    }

    private static func mejor(anclas: [CGFloat], destinos: [DestinosIman.Destino], umbral: CGFloat)
        -> (delta: CGFloat, destino: DestinosIman.Destino)? {
        var mejor: (delta: CGFloat, destino: DestinosIman.Destino)?
        for ancla in anclas {
            for destino in destinos {
                let delta = destino.valor - ancla
                guard abs(delta) <= umbral else { continue }
                // A igual distancia, gana el destino con etiqueta (centros y guías).
                if let m = mejor {
                    let mejora = abs(delta) < abs(m.delta) - 0.0001
                    let empate = abs(abs(delta) - abs(m.delta)) <= 0.0001 && destino.etiqueta != nil && m.destino.etiqueta == nil
                    if !(mejora || empate) { continue }
                }
                mejor = (delta, destino)
            }
        }
        return mejor
    }
}
