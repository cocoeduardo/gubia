import Foundation

/// Elemento del árbol de la barra lateral: una carpeta normal del Finder o un proyecto .gubia.
public struct NodoBiblioteca: Identifiable, Hashable, Sendable {
    public enum Tipo: Sendable { case carpeta, proyecto }
    public var id: URL { url }
    public var url: URL
    public var tipo: Tipo
    /// nil para proyectos (así la lista no les pone flecha de desplegar).
    public var hijos: [NodoBiblioteca]?

    public var nombre: String {
        tipo == .proyecto ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent
    }
}

/// La "base de archivos": una carpeta elegida por el usuario. Todo son carpetas y archivos normales,
/// así que lo que se hace en el Finder aparece en la app y al revés.
public struct Biblioteca: Sendable {
    public enum Fallo: Error, LocalizedError {
        case dentroDeSiMisma, yaExiste(String), nombreVacio

        public var errorDescription: String? {
            switch self {
            case .dentroDeSiMisma: "No se puede mover una carpeta dentro de sí misma."
            case .yaExiste(let n): "Ya hay algo que se llama «\(n)» en esa carpeta."
            case .nombreVacio: "El nombre no puede estar vacío."
            }
        }
    }

    public let raiz: URL
    public init(raiz: URL) { self.raiz = raiz.standardizedFileURL }

    // MARK: Leer el árbol

    public func arbol() -> [NodoBiblioteca] { hijos(de: raiz) }

    private func hijos(de carpeta: URL) -> [NodoBiblioteca] {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: [.isDirectoryKey],
                                                options: [.skipsHiddenFiles, .skipsPackageDescendants])) ?? []
        let nodos: [NodoBiblioteca] = urls.compactMap { url in
            if url.pathExtension == PaqueteProyecto.extensionArchivo {
                return NodoBiblioteca(url: url, tipo: .proyecto, hijos: nil)
            }
            let esCarpeta = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            return esCarpeta ? NodoBiblioteca(url: url, tipo: .carpeta, hijos: hijos(de: url)) : nil
        }
        // Carpetas primero, luego proyectos; cada grupo por orden alfabético "natural".
        return nodos.sorted { a, b in
            if a.tipo != b.tipo { return a.tipo == .carpeta }
            return a.nombre.localizedStandardCompare(b.nombre) == .orderedAscending
        }
    }

    // MARK: Operaciones

    @discardableResult
    public func crearCarpeta(_ nombre: String = "Carpeta nueva", en padre: URL? = nil) throws -> URL {
        let url = Self.urlLibre(en: padre ?? raiz, nombre: try Self.limpiar(nombre), ext: nil)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }

    @discardableResult
    public func crearProyecto(_ nombre: String, en padre: URL? = nil, proyecto: Proyecto = Proyecto()) throws -> URL {
        let url = Self.urlLibre(en: padre ?? raiz, nombre: try Self.limpiar(nombre), ext: PaqueteProyecto.extensionArchivo)
        _ = try PaqueteProyecto.crear(en: url, proyecto: proyecto)
        return url
    }

    /// Cambia el nombre conservando la extensión. Devuelve la nueva URL.
    public func renombrar(_ url: URL, a nombre: String) throws -> URL {
        let limpio = try Self.limpiar(nombre)
        let ext = url.pathExtension.isEmpty ? nil : url.pathExtension
        var destino = url.deletingLastPathComponent().appendingPathComponent(limpio)
        if let ext { destino.appendPathExtension(ext) }
        if destino.standardizedFileURL == url.standardizedFileURL { return url }
        // Permitir cambiar solo mayúsculas/minúsculas.
        if FileManager.default.fileExists(atPath: destino.path),
           destino.path.lowercased() != url.path.lowercased() {
            throw Fallo.yaExiste(limpio)
        }
        try FileManager.default.moveItem(at: url, to: destino)
        return destino
    }

    /// Mueve un proyecto o carpeta a otra carpeta (si el nombre está cogido, añade " 2").
    public func mover(_ url: URL, a carpeta: URL) throws -> URL {
        let origen = url.standardizedFileURL, destinoPadre = carpeta.standardizedFileURL
        if destinoPadre.path == origen.path || destinoPadre.path.hasPrefix(origen.path + "/") {
            throw Fallo.dentroDeSiMisma
        }
        if origen.deletingLastPathComponent().standardizedFileURL.path == destinoPadre.path { return url }
        let ext = origen.pathExtension.isEmpty ? nil : origen.pathExtension
        let nombre = ext == nil ? origen.lastPathComponent : origen.deletingPathExtension().lastPathComponent
        let destino = Self.urlLibre(en: destinoPadre, nombre: nombre, ext: ext)
        try FileManager.default.moveItem(at: origen, to: destino)
        return destino
    }

    public func duplicar(_ url: URL) throws -> URL {
        let ext = url.pathExtension.isEmpty ? nil : url.pathExtension
        let base = (ext == nil ? url.lastPathComponent : url.deletingPathExtension().lastPathComponent) + " copia"
        let destino = Self.urlLibre(en: url.deletingLastPathComponent(), nombre: base, ext: ext)
        try FileManager.default.copyItem(at: url, to: destino)
        return destino
    }

    /// A la Papelera del Mac (se puede recuperar).
    public func aLaPapelera(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    // MARK: Utilidades

    static func limpiar(_ nombre: String) throws -> String {
        let limpio = nombre
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let sinPuntoInicial = limpio.hasPrefix(".") ? String(limpio.drop { $0 == "." }) : limpio
        guard !sinPuntoInicial.isEmpty else { throw Fallo.nombreVacio }
        return sinPuntoInicial
    }

    /// "Mirlo", "Mirlo 2", "Mirlo 3"…
    static func urlLibre(en carpeta: URL, nombre: String, ext: String?) -> URL {
        func url(_ n: String) -> URL {
            let u = carpeta.appendingPathComponent(n)
            return ext.map { u.appendingPathExtension($0) } ?? u
        }
        var candidata = url(nombre)
        var n = 2
        while FileManager.default.fileExists(atPath: candidata.path) {
            candidata = url("\(nombre) \(n)")
            n += 1
        }
        return candidata
    }

    /// "Talla 14 dic 2026"
    public static func nombrePorDefecto(fecha: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d MMM yyyy"
        return "Talla " + f.string(from: fecha).replacingOccurrences(of: ".", with: "")
    }
}
