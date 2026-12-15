import CoreGraphics
import Foundation

/// Un proyecto de talla: hojas, objetos colocados encima y guías. Todas las medidas en milímetros,
/// con el origen arriba a la izquierda de la primera hoja.
public struct Proyecto: Codable, Equatable, Sendable {
    public static let formatoActual = 1

    public var formato: Int = Proyecto.formatoActual
    public var hojas = DisposicionHojas()
    public var objetos: [Objeto] = []
    public var guias: [Guia] = []
    public var vista = EstadoVista()

    public init() {}

    public func objeto(_ id: UUID) -> Objeto? { objetos.first { $0.id == id } }

    public mutating func modificar(_ id: UUID, _ cambio: (inout Objeto) -> Void) {
        guard let i = objetos.firstIndex(where: { $0.id == id }) else { return }
        cambio(&objetos[i])
    }

    /// Mueve todo el contenido (al añadir hojas por arriba o por la izquierda).
    public mutating func desplazarTodo(_ v: CGVector) {
        guard v != .zero else { return }
        for i in objetos.indices { objetos[i].desplazar(v) }
        for i in guias.indices {
            guias[i].posicion += guias[i].eje == .vertical ? v.dx : v.dy
        }
    }

    /// Huellas de todas las imágenes que usa el proyecto.
    public var imagenesUsadas: Set<String> {
        Set(objetos.compactMap { if case .imagen(let i) = $0 { return i.huella } else { return nil } })
    }

    /// Igual que `==` pero sin tener en cuenta el zoom ni la posición de la vista.
    public func mismoContenido(que otro: Proyecto) -> Bool {
        hojas == otro.hojas && objetos == otro.objetos && guias == otro.guias
    }
}

/// Lo que el usuario estaba viendo, para volver a abrirlo igual.
public struct EstadoVista: Codable, Equatable, Sendable {
    /// 0 significa "ajustar a la ventana".
    public var zoom: CGFloat = 0
    public var centro: CGPoint?
    public var herramienta: Herramienta = .seleccionar

    public init() {}
}

public enum Herramienta: String, Codable, Sendable, CaseIterable {
    case seleccionar, texto, medir, zoom

    public var nombre: String {
        switch self {
        case .seleccionar: "Seleccionar"
        case .texto: "Texto"
        case .medir: "Medir"
        case .zoom: "Zoom"
        }
    }

    public var simbolo: String {
        switch self {
        case .seleccionar: "cursorarrow"
        case .texto: "textformat"
        case .medir: "ruler"
        case .zoom: "magnifyingglass"
        }
    }

    /// Tecla rápida (como en Illustrator).
    public var tecla: Character {
        switch self {
        case .seleccionar: "v"
        case .texto: "t"
        case .medir: "m"
        case .zoom: "z"
        }
    }
}

public struct Guia: Codable, Equatable, Identifiable, Sendable {
    public enum Eje: String, Codable, Sendable { case vertical, horizontal }
    public var id = UUID()
    public var eje: Eje
    public var posicion: CGFloat

    public init(id: UUID = UUID(), eje: Eje, posicion: CGFloat) {
        self.id = id
        self.eje = eje
        self.posicion = posicion
    }
}
