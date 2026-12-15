import SwiftUI

/// Primer arranque: elegir la carpeta donde se guardan las tallas. La app se ve detrás, aclarada.
struct VistaBienvenida: View {
    @Environment(ModeloApp.self) private var app
    @State private var carpeta = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Tallas", isDirectory: true)

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
            VStack(spacing: 18) {
                IconoApp(tamano: 104)
                Text("Te damos la bienvenida a Gubia")
                    .font(.system(size: 26, weight: .bold))
                Text("Antes de empezar, elige la carpeta donde se guardarán tus tallas. Gubia usa carpetas normales del Finder: siempre podrás abrirlas y copiarlas.")
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Image(systemName: "folder").foregroundStyle(Color.accentColor)
                    Text(rutaCorta).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Elegir carpeta…", action: elegir)
                        .buttonBorderShape(.capsule)
                }
                .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8)
                .background(.quaternary.opacity(0.6), in: Capsule())
                Button {
                    app.elegirBiblioteca(carpeta)
                } label: {
                    Text("Empezar").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.extraLarge)
                .keyboardShortcut(.defaultAction)
                Text("Podrás cambiarla más adelante en Ajustes.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(EdgeInsets(top: 40, leading: 44, bottom: 34, trailing: 44))
            .frame(width: 550)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 32))
        }
    }

    private var rutaCorta: String {
        let fm = FileManager.default
        return "\(fm.displayName(atPath: carpeta.deletingLastPathComponent().path)) › \(carpeta.lastPathComponent)"
    }

    private func elegir() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Elegir"
        panel.message = "Elige o crea la carpeta donde se guardarán tus tallas"
        if panel.runModal() == .OK, let url = panel.url { carpeta = url }
    }
}

/// Icono de la app (el mismo del Dock).
struct IconoApp: View {
    let tamano: CGFloat
    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .frame(width: tamano, height: tamano)
    }
}
