import GubiaCore
import SwiftUI

/// Menús de la barra superior del Mac.
struct ComandosGubia: Commands {
    let app: ModeloApp

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Nuevo proyecto") { app.nuevoProyecto() }
                .keyboardShortcut("n")
                .disabled(app.necesitaBienvenida)
            Button("Nueva carpeta") { app.nuevaCarpeta() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(app.necesitaBienvenida)
            Divider()
            Button("Añadir imagen…") { app.elegirImagenes() }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(app.necesitaBienvenida)
        }

        CommandGroup(replacing: .saveItem) {
            // No hace falta guardar (se guarda solo), pero ⌘S por costumbre guarda al momento.
            Button("Guardar") { app.documento?.guardarAhora() }
                .keyboardShortcut("s")
                .disabled(app.documento == nil)
            Button("Volver a una versión anterior…") { app.mostrarVersiones = true }
                .disabled(app.documento == nil)
        }

        CommandGroup(replacing: .printItem) {
            Button("Imprimir…") { app.mostrarImprimir = true }
                .keyboardShortcut("p")
                .disabled(app.documento == nil)
            Button("Exportar PDF…") { if let d = app.documento { ServicioImpresion.pedirYExportarPDF(d) } }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(app.documento == nil)
        }

        CommandGroup(replacing: .undoRedo) {
            Button("Deshacer") { app.deshacer() }.keyboardShortcut("z")
            Button("Rehacer") { app.rehacer() }.keyboardShortcut("z", modifiers: [.command, .shift])
        }

        CommandGroup(after: .toolbar) {
            Button("Acercar") { app.documento?.lienzo?.fijarZoom((app.documento?.zoom ?? 1) * 1.25) }
                .keyboardShortcut("+")
            Button("Alejar") { app.documento?.lienzo?.fijarZoom((app.documento?.zoom ?? 1) / 1.25) }
                .keyboardShortcut("-")
            Button("Ver las hojas enteras") { app.documento?.lienzo?.ajustarAVentana() }
                .keyboardShortcut("0")
            Button("Tamaño real") { app.documento?.lienzo?.tamanoReal() }
                .keyboardShortcut("1")
            Divider()
        }

        CommandMenu("Herramientas") {
            ForEach(Herramienta.allCases, id: \.self) { h in
                Button(h.nombre + "  (\(String(h.tecla).uppercased()))") { app.documento?.herramienta = h }
                    .disabled(app.documento == nil)
            }
        }
    }
}
