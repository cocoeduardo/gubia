import CryptoKit
import Foundation

/// Número de versión: "3", "v3", "3.1", "3.1.2". Se comparan número a número.
public struct NumeroVersion: Comparable, CustomStringConvertible, Sendable {
    public let partes: [Int]

    public init?(_ texto: String) {
        let limpio = texto.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        let partes = limpio.split(separator: ".").map { Int($0) }
        guard !partes.isEmpty, partes.allSatisfy({ $0 != nil }) else { return nil }
        self.partes = partes.map { $0! }
    }

    public var description: String { partes.map(String.init).joined(separator: ".") }

    public static func < (a: NumeroVersion, b: NumeroVersion) -> Bool {
        for i in 0..<max(a.partes.count, b.partes.count) {
            let x = i < a.partes.count ? a.partes[i] : 0
            let y = i < b.partes.count ? b.partes[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    public static func == (a: NumeroVersion, b: NumeroVersion) -> Bool { !(a < b) && !(b < a) }
}

/// Lo que devuelve la API de GitHub para una "release".
public struct PublicacionGitHub: Decodable, Sendable {
    public struct Adjunto: Decodable, Sendable {
        public let name: String
        public let browser_download_url: URL
    }
    public let tag_name: String
    public let name: String?
    public let body: String?
    public let draft: Bool?
    public let prerelease: Bool?
    public let assets: [Adjunto]
}

/// Una actualización lista para ofrecer al usuario.
public struct ActualizacionDisponible: Equatable, Sendable {
    public var version: String
    public var novedades: String
    public var urlZip: URL
    public var urlSuma: URL
}

/// Comprueba en GitHub si hay una versión más nueva. La app lo llama una vez al día.
public struct ComprobadorActualizaciones: Sendable {
    public static let nombreZip = "Gubia.zip"
    public static let nombreSuma = "Gubia.zip.sha256"

    public let repositorio: String          // "usuario/repositorio"
    public let versionActual: String
    public var descargar: @Sendable (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }

    public init(repositorio: String, versionActual: String) {
        self.repositorio = repositorio
        self.versionActual = versionActual
    }

    public static func tocaComprobar(ultima: Date?, ahora: Date = Date()) -> Bool {
        guard let ultima else { return true }
        return ahora.timeIntervalSince(ultima) >= 24 * 3600
    }

    public func comprobar() async throws -> ActualizacionDisponible? {
        var peticion = URLRequest(url: URL(string: "https://api.github.com/repos/\(repositorio)/releases/latest")!)
        peticion.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        peticion.setValue("Gubia", forHTTPHeaderField: "User-Agent")
        peticion.timeoutInterval = 20
        let (datos, respuesta) = try await descargar(peticion)
        if let http = respuesta as? HTTPURLResponse, http.statusCode == 404 { return nil }
        return try Self.interpretar(datos, versionActual: versionActual)
    }

    public static func interpretar(_ datos: Data, versionActual: String) throws -> ActualizacionDisponible? {
        let p = try JSONDecoder().decode(PublicacionGitHub.self, from: datos)
        guard p.draft != true, p.prerelease != true,
              let nueva = NumeroVersion(p.tag_name), let actual = NumeroVersion(versionActual), nueva > actual,
              let zip = p.assets.first(where: { $0.name == nombreZip }),
              let suma = p.assets.first(where: { $0.name == nombreSuma }) else { return nil }
        return ActualizacionDisponible(version: nueva.description,
                                       novedades: p.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                                       urlZip: zip.browser_download_url, urlSuma: suma.browser_download_url)
    }
}

/// Descarga, comprueba e instala una actualización.
///
/// 1. Descarga Gubia.zip y su suma SHA-256 publicada junto a él.
/// 2. Comprueba que la suma coincide (si no, no instala nada).
/// 3. Descomprime y comprueba que dentro hay una Gubia.app con versión más nueva.
/// 4. Lanza un pequeño script que espera a que Gubia se cierre, cambia la app y la vuelve a abrir.
public struct InstaladorActualizaciones: Sendable {
    public enum Fallo: Error, LocalizedError {
        case sumaNoCoincide, zipNoValido, appNoEncontrada, versionNoValida

        public var errorDescription: String? {
            switch self {
            case .sumaNoCoincide: "La descarga está dañada. Prueba más tarde."
            case .zipNoValido: "No se pudo descomprimir la actualización."
            case .appNoEncontrada: "La actualización no contiene la aplicación."
            case .versionNoValida: "La actualización no es más nueva que la versión instalada."
            }
        }
    }

    public var descargar: @Sendable (URL) async throws -> Data = { try await URLSession.shared.data(from: $0).0 }

    public init() {}

    /// Deja la nueva app preparada en una carpeta temporal y devuelve su URL.
    public func preparar(_ a: ActualizacionDisponible, versionActual: String) async throws -> URL {
        let zip = try await descargar(a.urlZip)
        let sumaTexto = String(decoding: try await descargar(a.urlSuma), as: UTF8.self)
        guard Self.sumaCorrecta(zip, texto: sumaTexto) else { throw Fallo.sumaNoCoincide }

        let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("gubia-actualizacion-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let archivoZip = carpeta.appendingPathComponent("Gubia.zip")
        try zip.write(to: archivoZip)
        guard try Self.ejecutar("/usr/bin/ditto", ["-x", "-k", archivoZip.path, carpeta.path]) == 0 else { throw Fallo.zipNoValido }

        let app = carpeta.appendingPathComponent("Gubia.app")
        guard let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              let version = info["CFBundleShortVersionString"] as? String else { throw Fallo.appNoEncontrada }
        guard let nueva = NumeroVersion(version), let actual = NumeroVersion(versionActual), nueva > actual else {
            throw Fallo.versionNoValida
        }
        return app
    }

    /// Script que sustituye la app instalada por la nueva cuando Gubia se cierra, y la reabre.
    public static func scriptSustitucion(nueva: URL, instalada: URL, pid: Int32) -> String {
        func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        return """
        #!/bin/sh
        while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done
        rm -rf \(q(instalada.path + ".anterior"))
        mv \(q(instalada.path)) \(q(instalada.path + ".anterior")) && \
        mv \(q(nueva.path)) \(q(instalada.path)) && \
        rm -rf \(q(instalada.path + ".anterior"))
        /usr/bin/xattr -dr com.apple.quarantine \(q(instalada.path)) 2>/dev/null
        open \(q(instalada.path))
        """
    }

    /// Lanza el script en segundo plano (sobrevive al cierre de la app).
    public static func lanzarSustitucion(nueva: URL, instalada: URL) throws {
        let script = FileManager.default.temporaryDirectory.appendingPathComponent("gubia-instalar-\(UUID().uuidString).sh")
        try scriptSustitucion(nueva: nueva, instalada: instalada, pid: ProcessInfo.processInfo.processIdentifier)
            .write(to: script, atomically: true, encoding: .utf8)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = [script.path]
        try p.run()
    }

    public static func sumaCorrecta(_ datos: Data, texto: String) -> Bool {
        guard let esperada = texto.split(whereSeparator: { $0 == " " || $0 == "\n" }).first?.lowercased() else { return false }
        let real = SHA256.hash(data: datos).map { String(format: "%02x", $0) }.joined()
        return esperada == real
    }

    static func ejecutar(_ programa: String, _ argumentos: [String]) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: programa)
        p.arguments = argumentos
        try p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }
}
