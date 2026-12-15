import GubiaCore
import SwiftUI

/// Ajustes (⌘,): carpeta de las tallas, límite de la caché y actualizaciones.
struct VistaAjustes: View {
    @Environment(ModeloApp.self) private var app
    @State private var limiteGB = 1.0
    @State private var usoCache: Int64 = 0
    @State private var buscarActualizaciones = true

    var body: some View {
        @Bindable var app = app
        Form {
            Section("Aspecto") {
                Picker("Modo", selection: $app.apariencia) {
                    ForEach(Ajustes.Apariencia.allCases, id: \.self) { Text($0.nombre).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section("Mis tallas") {
                LabeledContent("Carpeta") {
                    Text(app.biblioteca?.raiz.path ?? "—").lineLimit(1).truncationMode(.middle)
                }
                HStack {
                    Button("Cambiar carpeta…") { cambiarCarpeta() }
                    Button("Mostrar en el Finder") { if let r = app.biblioteca?.raiz { app.mostrarEnFinder(r) } }
                }
            }

            Section {
                Picker("Espacio máximo", selection: $limiteGB) {
                    ForEach(Ajustes.opcionesCacheGB, id: \.self) { gb in
                        Text(gb < 1 ? "\(Int(gb * 1024)) MB" : "\(Int(gb)) GB").tag(gb)
                    }
                }
                .onChange(of: limiteGB) { _, gb in app.cambiarLimiteCache(gb: gb); medir() }
                LabeledContent("Usado ahora", value: ByteCountFormatter.string(fromByteCount: usoCache, countStyle: .file))
                Button("Vaciar caché") { app.vaciarCache(); medir() }
            } header: {
                Text("Caché")
            } footer: {
                Text("Copias reducidas de las imágenes para que todo vaya rápido. Nunca pasa del límite: cuando se llena, se borra lo que hace más tiempo que no se usa. Tus proyectos no se tocan.")
            }

            Section("Actualizaciones") {
                Toggle("Buscar actualizaciones una vez al día", isOn: $buscarActualizaciones)
                    .onChange(of: buscarActualizaciones) { _, v in app.ajustes.buscarActualizaciones = v }
                LabeledContent("Versión instalada", value: ControladorActualizaciones.versionActual)
                HStack {
                    Button("Buscar ahora") { Task { await app.actualizaciones.comprobar(manual: true) } }
                    switch app.actualizaciones.estado {
                    case .buscando: ProgressView().controlSize(.small)
                    case .alDia: Text("Tienes la última versión.").foregroundStyle(.secondary)
                    case .error(let m): Text(m).foregroundStyle(.red)
                    default: EmptyView()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .onAppear {
            limiteGB = app.ajustes.limiteCacheGB
            buscarActualizaciones = app.ajustes.buscarActualizaciones
            medir()
        }
    }

    private func medir() {
        let cache = app.cacheDisco
        Task.detached { let t = cache.tamanoActual(); await MainActor.run { usoCache = t } }
    }

    private func cambiarCarpeta() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Elegir"
        if panel.runModal() == .OK, let url = panel.url { app.elegirBiblioteca(url) }
    }
}
