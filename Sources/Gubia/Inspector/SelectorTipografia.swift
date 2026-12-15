import SwiftUI

/// Lista de tipografías con su aspecto real y buscador. La lista es "perezosa": solo se dibujan
/// las filas que se ven, así abrir el selector es instantáneo aunque haya miles de fuentes.
struct SelectorTipografia: View {
    let seleccionada: String
    let alElegir: (String) -> Void
    @State private var busqueda = ""
    @State private var ejemplo = "Para Lucía"

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                TextField("Buscar tipografía", text: $busqueda)
                    .textFieldStyle(.roundedBorder)
                TextField("Texto de ejemplo", text: $ejemplo)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
            }
            .padding(12)
            Divider()
            ScrollViewReader { scroll in
                List(familias, id: \.self) { familia in
                    Button { alElegir(familia) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ejemplo.isEmpty ? familia : ejemplo)
                                .font(.custom(familia, size: 24))
                                .lineLimit(1)
                            Text(familia).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(familia == seleccionada ? Color.accentColor.opacity(0.15) : nil)
                    .id(familia)
                }
                .listStyle(.plain)
                .onAppear { scroll.scrollTo(seleccionada, anchor: .center) }
            }
        }
        .frame(width: 320, height: 460)
    }

    private var familias: [String] {
        let t = busqueda.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? Tipografias.familias : Tipografias.familias.filter { $0.localizedStandardContains(t) }
    }
}
