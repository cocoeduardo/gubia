import GubiaCore
import SwiftUI

/// Ventana principal: barra lateral | lienzo | inspector, con la barra de herramientas arriba.
struct VistaRaiz: View {
    @Environment(ModeloApp.self) private var app
    @State private var mostrarInspector = true
    @State private var anchoVentana: CGFloat = 1440

    var body: some View {
        @Bindable var app = app
        NavigationSplitView {
            VistaBarraLateral()
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 320)
        } detail: {
            ZonaEditor()
                .inspector(isPresented: $mostrarInspector) {
                    VistaInspector()
                        .inspectorColumnWidth(min: 260, ideal: 280, max: 340)
                }
        }
        .toolbar { BarraHerramientas(mostrarInspector: $mostrarInspector, compacta: anchoVentana < 1380) }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { anchoVentana = $0 }
        .navigationTitle(titulo)
        .navigationSubtitle(subtitulo)
        .sheet(isPresented: $app.mostrarImprimir) {
            if let doc = app.documento { HojaImprimir(documento: doc) }
        }
        .sheet(isPresented: $app.mostrarVersiones) {
            if let doc = app.documento { HojaVersiones(documento: doc) }
        }
        .sheet(item: Binding(get: { app.actualizaciones.disponible.map(ActualizacionIdentificable.init) },
                             set: { if $0 == nil { app.actualizaciones.disponible = nil } })) { a in
            HojaActualizacion(actualizacion: a.actualizacion)
        }
        .overlay {
            if app.necesitaBienvenida { VistaBienvenida() }
        }
        .alert("No se ha podido hacer", isPresented: Binding(get: { app.mensajeError != nil }, set: { if !$0 { app.mensajeError = nil } })) {
            Button("Vale") { app.mensajeError = nil }
        } message: {
            Text(app.mensajeError ?? "")
        }
    }

    /// Pinchar en el título permite renombrar el proyecto.
    private var titulo: Binding<String> {
        Binding(get: { app.documento?.nombre ?? "Gubia" },
                set: { nuevo in if let url = app.documento?.paquete.url, !nuevo.isEmpty { app.renombrar(url, a: nuevo) } })
    }

    private var subtitulo: String {
        guard let doc = app.documento else { return "" }
        let carpeta = doc.paquete.url.deletingLastPathComponent()
        let nombreCarpeta = carpeta.standardizedFileURL == app.biblioteca?.raiz ? "Mis tallas" : carpeta.lastPathComponent
        let hojas = doc.proyecto.hojas.numeroDeHojas == 1 ? "1 hoja A4" : "\(doc.proyecto.hojas.numeroDeHojas) hojas A4"
        let estado = switch doc.estadoGuardado {
        case .guardado: "✓ Guardado"
        case .guardando: "Guardando…"
        case .error: "⚠︎ No se pudo guardar"
        }
        return "\(nombreCarpeta) · \(hojas) · \(estado)"
    }
}

private struct ActualizacionIdentificable: Identifiable {
    let actualizacion: ActualizacionDisponible
    var id: String { actualizacion.version }
}

/// El lienzo del proyecto abierto, o un mensaje para empezar.
private struct ZonaEditor: View {
    @Environment(ModeloApp.self) private var app
    @State private var encima = false

    var body: some View {
        if let doc = app.documento {
            LienzoRepresentable(documento: doc, app: app)
                .id(ObjectIdentifier(doc))   // un lienzo nuevo por cada proyecto abierto
                .ignoresSafeArea(.container, edges: .top)
        } else if app.necesitaBienvenida {
            Color.clear
        } else {
            VStack(spacing: 16) {
                Image(systemName: "photo.badge.plus")
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(.secondary)
                Text("Arrastra aquí una imagen para empezar").font(.title2.weight(.semibold))
                Text("Se creará un proyecto nuevo en «\(app.nombreCarpetaActual)».\nTambién puedes elegir un proyecto en la barra lateral.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Elegir imagen…") { app.elegirImagenes() }
                    Button("Nuevo proyecto") { app.nuevoProyecto() }
                        .buttonStyle(.glassProminent)
                }
                .controlSize(.large)
            }
            .padding(40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(encima ? Color.accentColor.opacity(0.08) : .clear)
            .onDrop(of: [.image, .fileURL, .url], isTargeted: $encima) { _ in
                let pb = NSPasteboard(name: .drag)
                Task { await app.importar(await LectorImagenes.leer(pb)) }
                return true
            }
        }
    }
}
