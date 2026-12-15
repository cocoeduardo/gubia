import GubiaCore
import SwiftUI

/// Diálogo de imprimir: impresora, copias, color o blanco y negro. Sin pasar por PDF ni por el
/// diálogo del sistema.
struct HojaImprimir: View {
    @Environment(\.dismiss) private var cerrar
    let documento: ControladorDocumento
    @State private var opciones = ServicioImpresion.Opciones(impresora: ServicioImpresion.impresoraPorDefecto)
    @State private var previas: [NSImage] = []

    var body: some View {
        let hojas = documento.proyecto.hojas
        VStack(alignment: .leading, spacing: 20) {
            Text("Imprimir «\(documento.nombre)»").font(.title3.bold())
            HStack(alignment: .top, spacing: 22) {
                VStack(spacing: 8) {
                    vistaPrevia(hojas)
                    Text(hojas.numeroDeHojas == 1 ? "1 hoja A4 · tamaño real" : "\(hojas.numeroDeHojas) hojas A4 · tamaño real")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Form {
                    Picker("Impresora", selection: $opciones.impresora) {
                        if ServicioImpresion.impresoras.isEmpty { Text("No hay impresoras").tag(String?.none) }
                        ForEach(ServicioImpresion.impresoras, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                    LabeledContent("Copias") {
                        HStack(spacing: 12) {
                            Button { opciones.copias = max(1, opciones.copias - 1) } label: { Image(systemName: "minus").frame(width: 22, height: 22) }
                                .buttonBorderShape(.circle)
                                .disabled(opciones.copias <= 1)
                                .accessibilityLabel("Una copia menos")
                            Text("\(opciones.copias)").font(.title2.bold()).monospacedDigit().frame(minWidth: 28)
                            Button { opciones.copias = min(20, opciones.copias + 1) } label: { Image(systemName: "plus").frame(width: 22, height: 22) }
                                .buttonBorderShape(.circle)
                                .accessibilityLabel("Una copia más")
                        }
                        .controlSize(.large)
                    }
                    Picker("Tinta", selection: $opciones.blancoYNegro) {
                        Text("Color").tag(false)
                        Text("Blanco y negro").tag(true)
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("Tamaño", value: "Real (100 %)")
                    if hojas.numeroDeHojas > 1 {
                        Toggle("Marcas para unir las hojas con celo", isOn: $opciones.marcasUnion)
                    }
                }
                .formStyle(.columns)
            }
            HStack {
                Spacer()
                Button("Cancelar") { cerrar() }.keyboardShortcut(.cancelAction)
                Button(opciones.copias == 1 ? "Imprimir" : "Imprimir \(opciones.copias) copias") {
                    let o = opciones
                    cerrar()
                    DispatchQueue.main.async { ServicioImpresion.imprimir(documento, opciones: o) }
                }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(opciones.impresora == nil)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 600)
        .task(id: opciones.blancoYNegro) { calcularPrevias() }
    }

    private func vistaPrevia(_ hojas: DisposicionHojas) -> some View {
        let columnas = Array(repeating: GridItem(.fixed(hojas.columnas > 2 ? 44 : 70), spacing: 6), count: hojas.columnas)
        return LazyVGrid(columns: columnas, spacing: 6) {
            ForEach(previas.indices, id: \.self) { i in
                Image(nsImage: previas[i]).resizable().aspectRatio(contentMode: .fit)
                    .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
            }
        }
        .padding(14)
        .frame(width: 190, height: 170)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 18))
    }

    private func calcularPrevias() {
        let p = documento.proyecto
        previas = p.hojas.rectangulosHojas.map {
            DibujoHojas.vistaPrevia(p, hoja: $0, anchoPx: 160, imagen: { documento.imagenPequena($0) },
                                    opciones: .init(blancoYNegro: opciones.blancoYNegro))
        }
    }
}
