import GubiaCore
import SwiftUI

/// Carpetas y proyectos, como el Finder. Se puede arrastrar un proyecto o una carpeta sobre otra
/// carpeta para moverlo (o sobre "Mis tallas" para sacarlo a la raíz).
struct VistaBarraLateral: View {
    @Environment(ModeloApp.self) private var app
    @State private var destino: URL?

    var body: some View {
        @Bindable var app = app
        List(selection: $app.seleccionLateral) {
            Section {
                OutlineGroup(arbolFiltrado, children: \.hijos) { nodo in
                    FilaBiblioteca(nodo: nodo, destino: $destino)
                }
            } header: {
                Text("Mis tallas")
                    .padding(.vertical, 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(destino == app.biblioteca?.raiz ? Color.accentColor.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 6))
                    .dropDestination(for: URL.self) { urls, _ in
                        guard let raiz = app.biblioteca?.raiz else { return false }
                        app.mover(urls, a: raiz)
                        return true
                    } isTargeted: { destino = $0 ? app.biblioteca?.raiz : nil }
            }
        }
        .listStyle(.sidebar)
        .searchable(text: $app.busqueda, placement: .sidebar, prompt: "Buscar tallas")
        .safeAreaInset(edge: .bottom) { pie }
        .contextMenu(forSelectionType: URL.self) { _ in
            Button("Nueva carpeta") { app.nuevaCarpeta() }
            Button("Nuevo proyecto") { app.nuevoProyecto() }
        }
    }

    private var pie: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let raiz = app.biblioteca?.raiz {
                Text("Guardado en: \(FileManager.default.displayName(atPath: raiz.deletingLastPathComponent().path)) › \(raiz.lastPathComponent)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            HStack {
                Button { app.nuevaCarpeta() } label: { Label("Carpeta", systemImage: "folder.badge.plus") }
                    .help("Nueva carpeta (⇧⌘N)")
                Button { app.nuevoProyecto() } label: { Label("Proyecto", systemImage: "doc.badge.plus") }
                    .help("Nuevo proyecto (⌘N)")
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.regular)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Con la búsqueda, solo los proyectos cuyo nombre coincide (en una lista plana).
    private var arbolFiltrado: [NodoBiblioteca] {
        let texto = app.busqueda.trimmingCharacters(in: .whitespaces)
        guard !texto.isEmpty else { return app.arbol }
        func proyectos(_ nodos: [NodoBiblioteca]) -> [NodoBiblioteca] {
            nodos.flatMap { n in n.tipo == .proyecto ? [n] : proyectos(n.hijos ?? []) }
        }
        return proyectos(app.arbol).filter { $0.nombre.localizedStandardContains(texto) }
    }
}

/// Una fila: icono, nombre (editable al renombrar), arrastrar y soltar, y menú contextual.
private struct FilaBiblioteca: View {
    @Environment(ModeloApp.self) private var app
    let nodo: NodoBiblioteca
    @Binding var destino: URL?
    @State private var nombre = ""
    @FocusState private var enfocado: Bool

    var body: some View {
        Group {
            if app.renombrando == nodo.url {
                TextField("Nombre", text: $nombre)
                    .textFieldStyle(.roundedBorder)
                    .focused($enfocado)
                    .onAppear { nombre = nodo.nombre; enfocado = true }
                    .onSubmit { app.renombrar(nodo.url, a: nombre) }
                    .onExitCommand { app.renombrando = nil }
                    .onChange(of: enfocado) { _, ahora in if !ahora && app.renombrando == nodo.url { app.renombrar(nodo.url, a: nombre) } }
            } else {
                Label(nodo.nombre, systemImage: nodo.tipo == .carpeta ? "folder" : "doc.richtext")
            }
        }
        .tag(nodo.url)
        .draggable(nodo.url)
        .modifier(DestinoCarpeta(nodo: nodo, destino: $destino))
        .contextMenu { menu }
    }

    @ViewBuilder private var menu: some View {
        if nodo.tipo == .proyecto {
            Button("Abrir") { app.seleccionLateral = nodo.url }
        }
        Button("Renombrar") { app.renombrando = nodo.url }
        Button("Duplicar") { app.duplicar(nodo.url) }
        Menu("Mover a") { MenuMoverA(origen: nodo.url) }
        Button("Mostrar en el Finder") { app.mostrarEnFinder(nodo.url) }
        if nodo.tipo == .proyecto {
            Divider()
            Button("Volver a una versión anterior…") {
                app.seleccionLateral = nodo.url
                app.mostrarVersiones = true
            }
        }
        Divider()
        Button("Trasladar a la Papelera", role: .destructive) { app.aLaPapelera(nodo.url) }
    }
}

/// Las carpetas aceptan proyectos y carpetas soltados encima (se resaltan en azul).
private struct DestinoCarpeta: ViewModifier {
    @Environment(ModeloApp.self) private var app
    let nodo: NodoBiblioteca
    @Binding var destino: URL?

    func body(content: Content) -> some View {
        if nodo.tipo == .carpeta {
            content
                .padding(.vertical, 1)
                .background(destino == nodo.url ? Color.accentColor.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .dropDestination(for: URL.self) { urls, _ in
                    app.mover(urls.filter { $0 != nodo.url }, a: nodo.url)
                    return true
                } isTargeted: { destino = $0 ? nodo.url : (destino == nodo.url ? nil : destino) }
        } else {
            content
        }
    }
}

/// Submenú "Mover a" con todas las carpetas.
private struct MenuMoverA: View {
    @Environment(ModeloApp.self) private var app
    let origen: URL

    var body: some View {
        if let raiz = app.biblioteca?.raiz {
            Button("Mis tallas") { app.mover([origen], a: raiz) }
                .disabled(origen.deletingLastPathComponent().standardizedFileURL == raiz)
        }
        ForEach(carpetas(app.arbol, nivel: 0), id: \.0.url) { nodo, nivel in
            Button(String(repeating: "    ", count: nivel) + nodo.nombre) { app.mover([origen], a: nodo.url) }
                .disabled(nodo.url == origen || nodo.url.path.hasPrefix(origen.path + "/")
                          || origen.deletingLastPathComponent().standardizedFileURL == nodo.url.standardizedFileURL)
        }
    }

    private func carpetas(_ nodos: [NodoBiblioteca], nivel: Int) -> [(NodoBiblioteca, Int)] {
        nodos.filter { $0.tipo == .carpeta }.flatMap { [($0, nivel)] + carpetas($0.hijos ?? [], nivel: nivel + 1) }
    }
}
