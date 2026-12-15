import Foundation

/// Copias automáticas de un proyecto ("Volver a una versión anterior…").
/// Solo se guarda la composición (JSON, unos pocos KB): las imágenes se comparten con el proyecto.
public struct Versiones: Sendable {
    public static let maximo = 20
    public static let intervalo: TimeInterval = 10 * 60

    public struct Version: Identifiable, Hashable, Sendable {
        public var id: String { url.lastPathComponent }
        public var url: URL
        public var fecha: Date
    }

    public let carpeta: URL
    public init(carpeta: URL) { self.carpeta = carpeta }

    /// De la más nueva a la más antigua.
    public func lista() -> [Version] {
        let archivos = (try? FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil)) ?? []
        return archivos
            .filter { $0.pathExtension == "json" }
            .compactMap { url in Self.fecha(de: url).map { Version(url: url, fecha: $0) } }
            .sorted { $0.fecha > $1.fecha }
    }

    public func cargar(_ v: Version) throws -> Proyecto {
        try PaqueteProyecto.decodificar(Data(contentsOf: v.url))
    }

    /// Guarda una copia si han pasado 10 minutos desde la última y el contenido ha cambiado.
    @discardableResult
    public func copiarSiToca(_ proyecto: Proyecto, ahora: Date = Date()) throws -> Bool {
        if let ultima = lista().first {
            guard ahora.timeIntervalSince(ultima.fecha) >= Self.intervalo else { return false }
            if let anterior = try? cargar(ultima), anterior.mismoContenido(que: proyecto) { return false }
        }
        try copiar(proyecto, ahora: ahora)
        return true
    }

    /// Guarda una copia ya (por ejemplo, antes de recuperar una versión anterior).
    public func copiar(_ proyecto: Proyecto, ahora: Date = Date()) throws {
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let url = carpeta.appendingPathComponent(Self.nombre(para: ahora))
        try PaqueteProyecto.codificar(proyecto).write(to: url, options: .atomic)
        podar()
    }

    public func imagenesUsadas() -> Set<String> {
        lista().reduce(into: Set<String>()) { r, v in
            if let p = try? cargar(v) { r.formUnion(p.imagenesUsadas) }
        }
    }

    /// Deja solo las 20 más recientes.
    func podar() {
        for v in lista().dropFirst(Self.maximo) { try? FileManager.default.removeItem(at: v.url) }
    }

    private static let formato: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmss.SSS"
        return f
    }()

    static func nombre(para fecha: Date) -> String { formato.string(from: fecha) + ".json" }
    static func fecha(de url: URL) -> Date? { formato.date(from: url.deletingPathExtension().lastPathComponent) }
}
