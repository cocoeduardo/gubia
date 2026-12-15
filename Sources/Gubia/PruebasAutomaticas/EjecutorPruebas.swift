import AppKit
import GubiaCore
import QuartzCore

/// Batería de pruebas de la app de verdad (ventana, lienzo, menús, impresión…).
/// Se lanza con:  Gubia.app/Contents/MacOS/Gubia --pruebas <carpeta>
/// Usa una biblioteca y unos ajustes temporales: no toca los datos reales.
/// Deja en <carpeta>: resumen.txt, informe.json y capturas/*.png. Sale con código 1 si algo falla.
///
/// Las pruebas en sí están en PruebasAutomaticas/Pruebas*.swift.
@MainActor
final class EjecutorPruebas {
    static var carpetaSolicitada: URL? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--pruebas"), i + 1 < args.count else { return nil }
        return URL(fileURLWithPath: args[i + 1], isDirectory: true)
    }

    struct Resultado: Codable {
        var grupo: String
        var nombre: String
        var ok: Bool
        var detalle: String
        var milisegundos: Double
    }

    struct Fallo: Error, CustomStringConvertible {
        let description: String
        init(_ d: String) { description = d }
    }

    let app: ModeloApp
    let carpeta: URL
    var resultados: [Resultado] = []
    var grupo = ""

    init(app: ModeloApp, carpeta: URL) {
        self.app = app
        self.carpeta = carpeta
    }

    var capturas: URL { carpeta.appendingPathComponent("capturas", isDirectory: true) }
    var ventana: NSWindow? { NSApp.windows.first { $0.isVisible && $0.contentView != nil && !($0 is NSPanel) } }

    func empezar() {
        setvbuf(stdout, nil, _IONBF, 0)   // que el registro salga al momento aunque algo falle
        try? FileManager.default.removeItem(at: carpeta)
        try? FileManager.default.createDirectory(at: capturas, withIntermediateDirectories: true)
        Task {
            await esperarVentana()
            await ejecutarTodas()
            let fallos = escribirInforme()
            exit(fallos == 0 ? 0 : 1)
        }
    }

    private func ejecutarTodas() async {
        await pruebasBibliotecaYArchivos()
        await pruebasLienzo()
        await pruebasGuardado()
        await pruebasImpresion()
        await pruebasInterfaz()
        await pruebasRendimiento()
    }

    // MARK: Herramientas para escribir pruebas

    /// Ejecuta una prueba: si lanza un error o devuelve false, cuenta como fallo.
    func prueba(_ nombre: String, _ cuerpo: () async throws -> String) async {
        let inicio = CACurrentMediaTime()
        var r = Resultado(grupo: grupo, nombre: nombre, ok: true, detalle: "", milisegundos: 0)
        do { r.detalle = try await cuerpo() } catch { r.ok = false; r.detalle = "\(error)" }
        r.milisegundos = (CACurrentMediaTime() - inicio) * 1000
        resultados.append(r)
        print("\(r.ok ? "✔" : "✘") [\(grupo)] \(nombre)\(r.detalle.isEmpty ? "" : " — \(r.detalle)")")
    }

    func comprobar(_ condicion: Bool, _ mensaje: @autoclosure () -> String) throws {
        if !condicion { throw Fallo(mensaje()) }
    }

    func esperar(_ segundos: Double) async {
        try? await Task.sleep(for: .seconds(segundos))
    }

    /// Espera hasta que se cumpla algo (máximo `limite` segundos).
    func esperarHasta(_ limite: Double = 3, _ condicion: () -> Bool) async -> Bool {
        let fin = Date().addingTimeInterval(limite)
        while Date() < fin {
            if condicion() { return true }
            await esperar(0.05)
        }
        return condicion()
    }

    func documento() throws -> ControladorDocumento {
        guard let d = app.documento else { throw Fallo("No hay ningún proyecto abierto") }
        return d
    }

    func lienzo() throws -> VistaLienzo {
        guard let l = app.documento?.lienzo else { throw Fallo("El lienzo no está en pantalla") }
        return l
    }

    private func esperarVentana() async {
        _ = await esperarHasta(10) { ventana != nil }
        ventana?.setFrame(NSRect(x: 60, y: 60, width: 1440, height: 900), display: true)
        await esperar(0.5)
    }

    /// Captura de la ventana entera (incluida la barra de herramientas).
    @discardableResult
    func capturar(_ nombre: String) -> URL? {
        guard let v = ventana, let marco = v.contentView?.superview else { return nil }
        marco.layoutSubtreeIfNeeded()
        guard let rep = marco.bitmapImageRepForCachingDisplay(in: marco.bounds) else { return nil }
        marco.cacheDisplay(in: marco.bounds, to: rep)
        let url = capturas.appendingPathComponent("\(nombre).png")
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        return url
    }

    /// PNG de prueba de ancho × alto píxeles (degradado con formas, para que pese como una foto).
    static func imagenDePrueba(ancho: Int, alto: Int, tono: CGFloat = 0.3) -> Data {
        autoreleasepool { crearImagen(ancho: ancho, alto: alto, tono: tono) }
    }

    private static func crearImagen(ancho: Int, alto: Int, tono: CGFloat) -> Data {
        let ctx = CGContext(data: nil, width: ancho, height: alto, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let degradado = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                   colors: [CGColor(red: tono, green: 0.5, blue: 0.8, alpha: 1), CGColor(red: 0.9, green: 0.6, blue: tono, alpha: 1)] as CFArray,
                                   locations: [0, 1])!
        ctx.drawLinearGradient(degradado, start: .zero, end: CGPoint(x: ancho, y: alto), options: [])
        ctx.setStrokeColor(CGColor(gray: 0.1, alpha: 1))
        ctx.setLineWidth(CGFloat(ancho) / 80)
        ctx.strokeEllipse(in: CGRect(x: ancho / 5, y: alto / 5, width: ancho * 3 / 5, height: alto * 3 / 5))
        let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
        return rep.representation(using: .png, properties: [:])!
    }

    /// Memoria que usa la app ahora mismo (la misma cifra que el Monitor de Actividad).
    static func memoriaMB() -> Double {
        var info = task_vm_info_data_t()
        var cuenta = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(cuenta)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &cuenta) }
        }
        return r == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    // MARK: Informe

    private func escribirInforme() -> Int {
        let fallos = resultados.filter { !$0.ok }.count
        var texto = "Pruebas de Gubia \(ControladorActualizaciones.versionActual) — \(Date().formatted())\n"
        texto += "\(resultados.count - fallos) de \(resultados.count) pruebas correctas\n\n"
        var ultimoGrupo = ""
        for r in resultados {
            if r.grupo != ultimoGrupo { texto += "\n\(r.grupo)\n"; ultimoGrupo = r.grupo }
            texto += "  \(r.ok ? "✔" : "✘") \(r.nombre)\(r.detalle.isEmpty ? "" : " — \(r.detalle)")\n"
        }
        texto += "\nCapturas en: \(capturas.path)\n"
        try? texto.write(to: carpeta.appendingPathComponent("resumen.txt"), atomically: true, encoding: .utf8)
        let e = JSONEncoder(); e.outputFormatting = .prettyPrinted
        try? e.encode(resultados).write(to: carpeta.appendingPathComponent("informe.json"))
        print("\n" + texto)
        return fallos
    }
}

/// Mide fotogramas reales de la pantalla mientras se ejecuta una animación paso a paso.
@MainActor
final class MedidorFotogramas: NSObject {
    private var marcas: [CFTimeInterval] = []
    private var enlace: CADisplayLink?
    private var paso: ((Int) -> Void)?
    private var total = 0
    private var continuacion: CheckedContinuation<Void, Never>?

    struct Resultado {
        var fps: Double
        var porcentajeLentos: Double
        var peorMs: Double
        var hz: Double
        var texto: String { String(format: "%.0f fps de media (pantalla a %.0f Hz), peor fotograma %.0f ms, %.1f %% lentos", fps, hz, peorMs, porcentajeLentos) }
    }

    /// Llama a `paso` una vez por fotograma durante `fotogramas` fotogramas y mide los tiempos.
    func medir(en vista: NSView, fotogramas: Int, paso: @escaping (Int) -> Void) async -> Resultado {
        self.paso = paso
        total = fotogramas
        marcas = []
        await withCheckedContinuation { c in
            continuacion = c
            enlace = vista.displayLink(target: self, selector: #selector(fotograma(_:)))
            enlace?.add(to: .main, forMode: .common)
        }
        let intervalos = zip(marcas.dropFirst(), marcas).map { $0 - $1 }
        let media = intervalos.reduce(0, +) / Double(max(intervalos.count, 1))
        let objetivo = enlace.map { $0.duration > 0 ? $0.duration : 1.0 / 60 } ?? 1.0 / 60
        let lentos = intervalos.filter { $0 > max(objetivo * 1.9, 1.0 / 40) }.count
        enlace = nil
        return Resultado(fps: 1 / max(media, 0.0001),
                         porcentajeLentos: Double(lentos) / Double(max(intervalos.count, 1)) * 100,
                         peorMs: (intervalos.max() ?? 0) * 1000, hz: 1 / objetivo)
    }

    @objc private func fotograma(_ enlace: CADisplayLink) {
        marcas.append(enlace.timestamp)
        if marcas.count > total {
            enlace.invalidate()
            continuacion?.resume()
            continuacion = nil
            return
        }
        paso?(marcas.count)
    }
}
