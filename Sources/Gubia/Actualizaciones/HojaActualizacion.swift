import GubiaCore
import SwiftUI

/// "Hay una actualización disponible" con las novedades.
struct HojaActualizacion: View {
    @Environment(ModeloApp.self) private var app
    let actualizacion: ActualizacionDisponible

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                IconoApp(tamano: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hay una actualización disponible").font(.title3.bold())
                    Text("Gubia \(actualizacion.version) · tienes la \(ControladorActualizaciones.versionActual)")
                        .foregroundStyle(.secondary)
                }
            }
            if !actualizacion.novedades.isEmpty {
                Text("Novedades").font(.headline)
                ScrollView {
                    Text(LocalizedStringKey(actualizacion.novedades))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 220)
                .padding(12)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
            }
            if case .error(let mensaje) = app.actualizaciones.estado {
                Text(mensaje).foregroundStyle(.red)
            }
            HStack {
                Button("Omitir esta versión") { app.actualizaciones.omitir() }
                Spacer()
                Button("Más tarde") { app.actualizaciones.disponible = nil }
                    .keyboardShortcut(.cancelAction)
                Button {
                    Task { await app.actualizaciones.instalar { app.documento?.guardarAhora() } }
                } label: {
                    if app.actualizaciones.estado == .descargando {
                        ProgressView().controlSize(.small).padding(.horizontal, 20)
                    } else {
                        Text("Actualizar ahora")
                    }
                }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(app.actualizaciones.estado == .descargando)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 480)
    }
}
