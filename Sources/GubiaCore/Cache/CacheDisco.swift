import Foundation

/// Caché en disco con límite de tamaño. Cuando se pasa del límite, borra lo que hace más tiempo
/// que no se usa (LRU). El límite lo elige el usuario en Ajustes.
public final class CacheDisco: @unchecked Sendable {
    public let carpeta: URL
    private let cola = DispatchQueue(label: "gubia.cache-disco")
    private var _limite: Int64

    public init(carpeta: URL, limiteBytes: Int64) {
        self.carpeta = carpeta
        self._limite = limiteBytes
        try? FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
    }

    public var limiteBytes: Int64 {
        get { cola.sync { _limite } }
        set { cola.sync { _limite = newValue }; recortar() }
    }

    public func datos(_ clave: String) -> Data? {
        cola.sync {
            let url = urlArchivo(clave)
            guard let d = try? Data(contentsOf: url) else { return nil }
            // Marcar como usado recientemente.
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
            return d
        }
    }

    public func guardar(_ datos: Data, clave: String) {
        cola.sync { try? datos.write(to: urlArchivo(clave), options: .atomic) }
        recortar()
    }

    public func tamanoActual() -> Int64 {
        cola.sync { archivos().reduce(0) { $0 + $1.tamano } }
    }

    public func vaciar() {
        cola.sync { for a in archivos() { try? FileManager.default.removeItem(at: a.url) } }
    }

    /// Borra los archivos menos usados hasta quedar por debajo del límite.
    public func recortar() {
        cola.sync {
            var lista = archivos()
            var total = lista.reduce(0) { $0 + $1.tamano }
            guard total > _limite else { return }
            lista.sort { $0.fecha < $1.fecha }
            for a in lista where total > _limite {
                try? FileManager.default.removeItem(at: a.url)
                total -= a.tamano
            }
        }
    }

    private struct Archivo { var url: URL; var tamano: Int64; var fecha: Date }

    private func archivos() -> [Archivo] {
        let claves: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: claves)) ?? []
        return urls.compactMap { url in
            guard let v = try? url.resourceValues(forKeys: Set(claves)) else { return nil }
            return Archivo(url: url, tamano: Int64(v.fileSize ?? 0), fecha: v.contentModificationDate ?? .distantPast)
        }
    }

    private func urlArchivo(_ clave: String) -> URL {
        let seguro = clave.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "_" }
        return carpeta.appendingPathComponent(String(seguro))
    }
}
