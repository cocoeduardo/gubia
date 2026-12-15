import GubiaCore
import SwiftUI

/// Barra de herramientas: Seleccionar / Texto / Medir / Zoom, Añadir imagen, zoom e Imprimir.
struct BarraHerramientas: ToolbarContent {
    @Environment(ModeloApp.self) private var app
    @Binding var mostrarInspector: Bool
    /// Con la ventana estrecha, solo iconos (para que Imprimir y el zoom no se escondan).
    var compacta = false

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("Herramienta", selection: herramienta) {
                ForEach(Herramienta.allCases, id: \.self) { h in
                    Label(h.nombre, systemImage: h.simbolo).tag(h)
                        .help("\(h.nombre) (\(String(h.tecla).uppercased()))")
                }
            }
            .pickerStyle(.segmented)
            .labelStyle(EstiloEtiqueta(compacta: compacta))
            .disabled(app.documento == nil)
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Button { app.elegirImagenes() } label: {
                Label("Añadir imagen", systemImage: "photo.badge.plus")
            }
            .labelStyle(EstiloEtiqueta(compacta: compacta))
            .help("Añadir una imagen del Mac (también puedes arrastrarla)")
            .disabled(app.necesitaBienvenida)

            ControlGroup {
                Button { app.documento?.lienzo?.fijarZoom((app.documento?.zoom ?? 1) / 1.25) } label: {
                    Label("Alejar", systemImage: "minus")
                }
                Button { app.documento?.lienzo?.ajustarAVentana() } label: {
                    Text(textoZoom).monospacedDigit().frame(minWidth: 44)
                }
                .help("Ver las hojas enteras")
                Button { app.documento?.lienzo?.fijarZoom((app.documento?.zoom ?? 1) * 1.25) } label: {
                    Label("Acercar", systemImage: "plus")
                }
            }
            .disabled(app.documento == nil)

            Button { app.mostrarImprimir = true } label: {
                Label("Imprimir", systemImage: "printer")
            }
            .labelStyle(.titleAndIcon)
            .buttonStyle(.glassProminent)
            .disabled(app.documento == nil)
        }

        ToolbarItem(placement: .primaryAction) {
            Button { mostrarInspector.toggle() } label: {
                Label("Inspector", systemImage: "sidebar.right")
            }
            .help("Mostrar u ocultar el panel de la derecha")
        }
    }

    private var herramienta: Binding<Herramienta> {
        Binding(get: { app.documento?.herramienta ?? .seleccionar },
                set: { app.documento?.herramienta = $0 })
    }

    private var textoZoom: String {
        guard let z = app.documento?.zoom else { return "—" }
        return "\(Int((z * 100).rounded())) %"
    }
}

/// Icono y texto, o solo icono cuando no hay sitio.
struct EstiloEtiqueta: LabelStyle {
    let compacta: Bool
    func makeBody(configuration: Configuration) -> some View {
        if compacta {
            configuration.icon
        } else {
            HStack(spacing: 5) { configuration.icon; configuration.title }
        }
    }
}
