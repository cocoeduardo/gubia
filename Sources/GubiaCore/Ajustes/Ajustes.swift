import Foundation

/// Preferencias guardadas en UserDefaults. Se puede crear con otro "suite" para las pruebas.
public final class Ajustes: @unchecked Sendable {
    public static let opcionesCacheGB: [Double] = [0.5, 1, 2, 5]

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private enum Clave {
        static let biblioteca = "carpetaBiblioteca"
        static let cacheGB = "limiteCacheGB"
        static let actualizarSolo = "buscarActualizaciones"
        static let ultimaComprobacion = "ultimaComprobacionActualizaciones"
        static let versionOmitida = "versionOmitida"
        static let ultimoProyecto = "ultimoProyecto"
        static let mostrarZonaSinImprimir = "mostrarZonaSinImprimir"
        static let iman = "iman"
        static let mostrarGuias = "mostrarGuias"
        static let ultimaFuente = "ultimaFuente"
        static let ultimaFamilia = "ultimaFamilia"
        static let apariencia = "apariencia"
    }

    public var carpetaBiblioteca: URL? {
        get { defaults.string(forKey: Clave.biblioteca).map { URL(fileURLWithPath: $0, isDirectory: true) } }
        set { defaults.set(newValue?.path, forKey: Clave.biblioteca) }
    }

    /// Límite de la caché de disco en GB (por defecto 1 GB).
    public var limiteCacheGB: Double {
        get { let v = defaults.double(forKey: Clave.cacheGB); return v > 0 ? v : 1 }
        set { defaults.set(newValue, forKey: Clave.cacheGB) }
    }

    public var limiteCacheBytes: Int64 { Int64(limiteCacheGB * 1_073_741_824) }

    public var buscarActualizaciones: Bool {
        get { defaults.object(forKey: Clave.actualizarSolo) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Clave.actualizarSolo) }
    }

    public var ultimaComprobacion: Date? {
        get { defaults.object(forKey: Clave.ultimaComprobacion) as? Date }
        set { defaults.set(newValue, forKey: Clave.ultimaComprobacion) }
    }

    public var versionOmitida: String? {
        get { defaults.string(forKey: Clave.versionOmitida) }
        set { defaults.set(newValue, forKey: Clave.versionOmitida) }
    }

    public var ultimoProyecto: URL? {
        get { defaults.string(forKey: Clave.ultimoProyecto).map { URL(fileURLWithPath: $0) } }
        set { defaults.set(newValue?.path, forKey: Clave.ultimoProyecto) }
    }

    public var mostrarZonaSinImprimir: Bool {
        get { defaults.object(forKey: Clave.mostrarZonaSinImprimir) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Clave.mostrarZonaSinImprimir) }
    }

    public var iman: Bool {
        get { defaults.object(forKey: Clave.iman) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Clave.iman) }
    }

    public var mostrarGuias: Bool {
        get { defaults.object(forKey: Clave.mostrarGuias) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Clave.mostrarGuias) }
    }

    public enum Apariencia: String, CaseIterable, Sendable {
        case clara, oscura, sistema
        public var nombre: String { switch self { case .clara: "Claro"; case .oscura: "Oscuro"; case .sistema: "Automático" } }
    }

    /// Claro por defecto.
    public var apariencia: Apariencia {
        get { defaults.string(forKey: Clave.apariencia).flatMap(Apariencia.init) ?? .clara }
        set { defaults.set(newValue.rawValue, forKey: Clave.apariencia) }
    }

    /// Última tipografía usada, para que el siguiente texto salga igual.
    public var ultimaFuente: (familia: String, fuente: String)? {
        get {
            guard let f = defaults.string(forKey: Clave.ultimaFamilia), let n = defaults.string(forKey: Clave.ultimaFuente) else { return nil }
            return (f, n)
        }
        set {
            defaults.set(newValue?.familia, forKey: Clave.ultimaFamilia)
            defaults.set(newValue?.fuente, forKey: Clave.ultimaFuente)
        }
    }
}
