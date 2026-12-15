import AppKit
import GubiaCore
import SwiftUI

@main
struct GubiaApp: App {
    @NSApplicationDelegateAdaptor(DelegadoApp.self) private var delegado

    var body: some Scene {
        Window("Gubia", id: "principal") {
            VistaRaiz()
                .environment(delegado.app)
                .frame(minWidth: Medidas.anchoMinimo, minHeight: Medidas.altoMinimo)
        }
        .defaultSize(width: 1440, height: 900)
        .windowToolbarStyle(.unified)
        .commands { ComandosGubia(app: delegado.app) }

        Settings {
            VistaAjustes().environment(delegado.app)
        }
    }
}

/// Tamaño mínimo de la ventana: barra lateral (200) + lienzo usable (~560) + inspector (260),
/// y que en la barra de herramientas quepan todos los botones (lo comprueban las pruebas).
enum Medidas {
    static let anchoMinimo: CGFloat = 1024
    static let altoMinimo: CGFloat = 620
}

/// Arranque, cierre y modo de pruebas automáticas.
@MainActor
final class DelegadoApp: NSObject, NSApplicationDelegate {
    lazy var app: ModeloApp = {
        if let pruebas = EjecutorPruebas.carpetaSolicitada {
            // Modo pruebas: ajustes y caché aparte, para no tocar los datos de verdad.
            let defaults = UserDefaults(suiteName: "es.cocolab.gubia.pruebas")!
            defaults.removePersistentDomain(forName: "es.cocolab.gubia.pruebas")
            return ModeloApp(ajustes: Ajustes(defaults: defaults), carpetaCache: pruebas.appendingPathComponent("cache"))
        }
        return ModeloApp()
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        ModeloApp.aplicar(app.apariencia)
        if let carpeta = EjecutorPruebas.carpetaSolicitada {
            EjecutorPruebas(app: app, carpeta: carpeta).empezar()
        } else {
            app.actualizaciones.empezar()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Al salir (o al apagar el Mac) se guarda todo.
    func applicationWillTerminate(_ notification: Notification) {
        app.documento?.guardarAhora()
    }

    func applicationWillResignActive(_ notification: Notification) {
        app.documento?.guardarAhora()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        app.recargar()   // por si se ha cambiado algo desde el Finder
    }

    /// Doble clic en un .gubia desde el Finder.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first(where: { $0.pathExtension == PaqueteProyecto.extensionArchivo }) else { return }
        app.seleccionLateral = url
        app.abrir(url)
    }
}
