import AppKit
import GubiaCore
import Observation
import UniformTypeIdentifiers

/// Estado global de la app: la biblioteca (carpetas), el proyecto abierto, las cachés y los diálogos.
@MainActor @Observable
final class ModeloApp {
    @ObservationIgnored let ajustes: Ajustes
    @ObservationIgnored let cacheDisco: CacheDisco
    @ObservationIgnored let cacheImagenes: CacheImagenes
    let actualizaciones: ControladorActualizaciones

    private(set) var biblioteca: Biblioteca?
    private(set) var arbol: [NodoBiblioteca] = []
    private(set) var documento: ControladorDocumento?
    /// Lo seleccionado en la barra lateral (carpeta o proyecto).
    var seleccionLateral: URL? {
        didSet {
            guard let url = seleccionLateral, url != oldValue, url.pathExtension == PaqueteProyecto.extensionArchivo else { return }
            abrir(url)
        }
    }
    /// Elemento de la barra lateral cuyo nombre se está escribiendo.
    var renombrando: URL?
    var busqueda = ""
    var mensajeError: String?

    // Diálogos
    var mostrarImprimir = false
    var mostrarVersiones = false

    // Opciones de "Ver" (se guardan en Ajustes)
    var iman: Bool { didSet { ajustes.iman = iman } }
    var mostrarGuias: Bool { didSet { ajustes.mostrarGuias = mostrarGuias; documento?.lienzo?.sincronizar() } }
    var apariencia: Ajustes.Apariencia {
        didSet { ajustes.apariencia = apariencia; Self.aplicar(apariencia) }
    }

    static func aplicar(_ a: Ajustes.Apariencia) {
        NSApp.appearance = switch a {
        case .clara: NSAppearance(named: .aqua)
        case .oscura: NSAppearance(named: .darkAqua)
        case .sistema: nil
        }
    }

    var mostrarZonaSinImprimir: Bool { didSet { ajustes.mostrarZonaSinImprimir = mostrarZonaSinImprimir; documento?.lienzo?.sincronizar() } }

    init(ajustes: Ajustes = Ajustes(), carpetaCache: URL? = nil) {
        self.ajustes = ajustes
        let cache = carpetaCache ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("es.cocolab.gubia/Imagenes", isDirectory: true)
        cacheDisco = CacheDisco(carpeta: cache, limiteBytes: ajustes.limiteCacheBytes)
        cacheImagenes = CacheImagenes(disco: cacheDisco)
        actualizaciones = ControladorActualizaciones(ajustes: ajustes)
        iman = ajustes.iman
        mostrarGuias = ajustes.mostrarGuias
        mostrarZonaSinImprimir = ajustes.mostrarZonaSinImprimir
        apariencia = ajustes.apariencia

        if let carpeta = ajustes.carpetaBiblioteca, FileManager.default.fileExists(atPath: carpeta.path) {
            biblioteca = Biblioteca(raiz: carpeta)
            recargar()
            if let ultimo = ajustes.ultimoProyecto, FileManager.default.fileExists(atPath: ultimo.path),
               ultimo.path.hasPrefix(carpeta.path) {
                seleccionLateral = ultimo
                abrir(ultimo)
            }
        }
        DispatchQueue.global(qos: .utility).async { [cacheDisco] in cacheDisco.recortar() }
    }

    var necesitaBienvenida: Bool { biblioteca == nil }

    // MARK: Biblioteca

    func elegirBiblioteca(_ url: URL) {
        cerrarDocumento()
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        ajustes.carpetaBiblioteca = url
        biblioteca = Biblioteca(raiz: url)
        seleccionLateral = nil
        recargar()
    }

    func recargar() {
        arbol = biblioteca?.arbol() ?? []
    }

    /// Carpeta donde se crean cosas nuevas: la seleccionada, o la del proyecto seleccionado.
    var carpetaActual: URL? {
        guard let raiz = biblioteca?.raiz else { return nil }
        guard let sel = seleccionLateral, FileManager.default.fileExists(atPath: sel.path) else { return raiz }
        return sel.pathExtension == PaqueteProyecto.extensionArchivo ? sel.deletingLastPathComponent() : sel
    }

    var nombreCarpetaActual: String {
        guard let c = carpetaActual else { return "" }
        return c.standardizedFileURL == biblioteca?.raiz ? "Mis tallas" : c.lastPathComponent
    }

    // MARK: Abrir y cerrar proyectos

    func abrir(_ url: URL) {
        guard documento?.paquete.url.standardizedFileURL != url.standardizedFileURL else { return }
        cerrarDocumento()
        do {
            documento = try ControladorDocumento(url: url, cache: cacheImagenes, ajustes: ajustes)
            ajustes.ultimoProyecto = url
        } catch {
            mensajeError = error.localizedDescription
        }
    }

    /// Guarda y libera toda la memoria del proyecto abierto.
    func cerrarDocumento() {
        documento?.cerrar()
        documento = nil
    }

    // MARK: Operaciones de la barra lateral

    func ejecutar(_ accion: () throws -> Void) {
        do { try accion() } catch { mensajeError = error.localizedDescription }
        recargar()
    }

    func nuevoProyecto() {
        guard let b = biblioteca else { return }
        ejecutar {
            let url = try b.crearProyecto(Biblioteca.nombrePorDefecto(), en: carpetaActual)
            recargar()
            seleccionLateral = url
            renombrando = url
        }
    }

    func nuevaCarpeta() {
        guard let b = biblioteca else { return }
        ejecutar {
            let url = try b.crearCarpeta("Carpeta nueva", en: carpetaActual)
            recargar()
            seleccionLateral = url
            renombrando = url
        }
    }

    func renombrar(_ url: URL, a nombre: String) {
        guard let b = biblioteca else { return }
        renombrando = nil
        let estabaAbierto = documento?.paquete.url.standardizedFileURL == url.standardizedFileURL
        ejecutar {
            if estabaAbierto { cerrarDocumento() }
            let nueva = try b.renombrar(url, a: nombre)
            actualizarRutas(de: url, a: nueva, abrir: estabaAbierto)
        }
    }

    /// Mueve proyectos o carpetas a otra carpeta (arrastrar en la barra lateral o "Mover a").
    func mover(_ urls: [URL], a carpeta: URL) {
        guard let b = biblioteca else { return }
        ejecutar {
            for url in urls {
                let abierto = documento.map { $0.paquete.url.standardizedFileURL.path.hasPrefix(url.standardizedFileURL.path) } ?? false
                let rutaAbierta = documento?.paquete.url
                if abierto { cerrarDocumento() }
                let nueva = try b.mover(url, a: carpeta)
                if abierto, let rutaAbierta {
                    let reubicado = URL(fileURLWithPath: rutaAbierta.path.replacingOccurrences(of: url.path, with: nueva.path))
                    actualizarRutas(de: rutaAbierta, a: reubicado, abrir: true)
                } else if seleccionLateral == url {
                    seleccionLateral = nueva
                }
            }
        }
    }

    func duplicar(_ url: URL) {
        guard let b = biblioteca else { return }
        ejecutar { _ = try b.duplicar(url) }
    }

    func aLaPapelera(_ url: URL) {
        guard let b = biblioteca else { return }
        ejecutar {
            if let abierto = documento?.paquete.url, abierto.path.hasPrefix(url.path) { cerrarDocumento() }
            try b.aLaPapelera(url)
            if seleccionLateral.map({ $0.path.hasPrefix(url.path) }) == true { seleccionLateral = nil }
        }
    }

    func mostrarEnFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func actualizarRutas(de vieja: URL, a nueva: URL, abrir debeAbrir: Bool) {
        recargar()
        if seleccionLateral == vieja { seleccionLateral = nueva }
        if debeAbrir { abrir(nueva); seleccionLateral = nueva }
        if ajustes.ultimoProyecto == vieja { ajustes.ultimoProyecto = nueva }
    }

    // MARK: Imágenes

    /// Panel para elegir imágenes del Finder. Si no hay proyecto abierto, crea uno.
    func elegirImagenes() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.message = "Elige la imagen que quieres poner en la hoja"
        guard panel.runModal() == .OK else { return }
        let datos = panel.urls.compactMap { try? Data(contentsOf: $0) }
        Task { await importar(datos) }
    }

    /// Importa imágenes en el proyecto abierto (o en uno nuevo si no hay ninguno).
    func importar(_ datos: [Data], centro: CGPoint? = nil) async {
        guard !datos.isEmpty else { return }
        if documento == nil { nuevoProyecto() }
        guard let doc = documento else { return }
        for d in datos {
            do { try await doc.importarImagen(d, centro: centro) } catch { mensajeError = error.localizedDescription }
        }
    }

    // MARK: Caché

    func cambiarLimiteCache(gb: Double) {
        ajustes.limiteCacheGB = gb
        let bytes = ajustes.limiteCacheBytes
        DispatchQueue.global(qos: .utility).async { [cacheDisco] in cacheDisco.limiteBytes = bytes }
    }

    func vaciarCache() {
        cacheImagenes.liberarTodo()
        cacheDisco.vaciar()
    }

    // MARK: Deshacer

    func deshacer() {
        if NSApp.keyWindow?.firstResponder is NSText { NSApp.sendAction(Selector(("undo:")), to: nil, from: nil); return }
        documento?.deshacer.undo()
    }

    func rehacer() {
        if NSApp.keyWindow?.firstResponder is NSText { NSApp.sendAction(Selector(("redo:")), to: nil, from: nil); return }
        documento?.deshacer.redo()
    }
}
