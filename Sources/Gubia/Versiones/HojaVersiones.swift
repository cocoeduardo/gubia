import GubiaCore
import SwiftUI

/// "Volver a una versión anterior": lista de copias automáticas con vista previa.
struct HojaVersiones: View {
    @Environment(\.dismiss) private var cerrar
    @Environment(ModeloApp.self) private var app
    let documento: ControladorDocumento
    @State private var versiones: [Versiones.Version] = []
    @State private var elegida: Versiones.Version?
    @State private var previa: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Versiones anteriores de «\(documento.nombre)»").font(.title3.bold())
                Text("Gubia guarda una copia cada 10 minutos mientras trabajas. Elige una para verla.")
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 20) {
                List(versiones, selection: $elegida) { v in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.fecha(v.fecha)).fontWeight(.semibold)
                        Text(v.fecha.formatted(.relative(presentation: .named))).font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(v)
                    .padding(.vertical, 2)
                }
                .frame(width: 260)
                .overlay {
                    if versiones.isEmpty {
                        Text("Todavía no hay copias.\nAparecerán mientras trabajas.").multilineTextAlignment(.center).foregroundStyle(.secondary)
                    }
                }
                ZStack {
                    RoundedRectangle(cornerRadius: 20).fill(.quaternary.opacity(0.5))
                    if let previa {
                        Image(nsImage: previa).resizable().aspectRatio(contentMode: .fit)
                            .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                            .padding(20)
                    }
                }
            }
            .frame(height: 340)
            HStack {
                Text("Lo que tienes ahora también se guarda, por si te arrepientes.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancelar") { cerrar() }.keyboardShortcut(.cancelAction)
                Button("Recuperar esta versión") {
                    guard let elegida else { return }
                    do { try documento.recuperar(elegida); cerrar() } catch { app.mensajeError = error.localizedDescription }
                }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(elegida == nil)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 760)
        .onAppear {
            documento.guardarAhora()
            versiones = documento.paquete.versiones.lista()
            elegida = versiones.first
        }
        .onChange(of: elegida) { _, v in previa = v.flatMap(vistaPrevia) }
    }

    private func vistaPrevia(_ v: Versiones.Version) -> NSImage? {
        guard let p = try? documento.paquete.versiones.cargar(v) else { return nil }
        return DibujoHojas.vistaPrevia(p, hoja: p.hojas.limites, anchoPx: 600, imagen: { documento.imagenPequena($0) })
    }

    private static func fecha(_ d: Date) -> String {
        d.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Locale(identifier: "es_ES")))
    }
}
