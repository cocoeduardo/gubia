import GubiaCore
import SwiftUI

/// Panel de la derecha. Muestra lo que tiene sentido según lo seleccionado.
struct VistaInspector: View {
    @Environment(ModeloApp.self) private var app

    var body: some View {
        ScrollView {
            if let doc = app.documento {
                VStack(alignment: .leading, spacing: 20) {
                    SeccionHojas(documento: doc)
                    Divider()
                    switch doc.objetoSeleccionado {
                    case .imagen(let i)?: SeccionImagen(documento: doc, imagen: i)
                    case .texto(let t)?: SeccionTexto(documento: doc, texto: t)
                    case .medida(let m)?: SeccionMedida(documento: doc, medida: m)
                    case nil: AyudaHerramienta(herramienta: doc.herramienta, varios: doc.seleccion.count > 1)
                    }
                    Divider()
                    SeccionVer(documento: doc)
                }
                .padding(16)
            } else {
                Text("Abre o crea un proyecto para ver sus opciones.")
                    .foregroundStyle(.secondary)
                    .padding(16)
            }
        }
    }
}

struct TituloSeccion: View {
    let texto: String
    init(_ texto: String) { self.texto = texto }
    var body: some View { Text(texto).font(.headline) }
}

// MARK: - Hojas

private struct SeccionHojas: View {
    let documento: ControladorDocumento

    var body: some View {
        let hojas = documento.proyecto.hojas
        VStack(alignment: .leading, spacing: 10) {
            TituloSeccion("Hojas")
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(.quaternary.opacity(0.6))
                VStack(spacing: 8) {
                    botonLado(.arriba)
                    HStack(spacing: 8) {
                        botonLado(.izquierda)
                        Esquema(hojas: hojas)
                        botonLado(.derecha)
                    }
                    botonLado(.abajo)
                }
                .padding(10)
            }
            .frame(height: 170)

            Picker("Orientación", selection: Binding(get: { hojas.orientacion }, set: { documento.fijarOrientacion($0) })) {
                Text("Vertical").tag(Orientacion.vertical)
                Text("Horizontal").tag(Orientacion.horizontal)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            LabeledContent("Tamaño total", value: hojas.textoTamanoTotal)
            if hojas.numeroDeHojas > 1 {
                Menu("Quitar hojas") {
                    ForEach(Lado.allCases, id: \.self) { lado in
                        Button("Quitar por \(nombre(lado))") { documento.quitarHoja(lado) }
                            .disabled(!hojas.puedeQuitar(lado))
                    }
                }
            }
        }
    }

    private func botonLado(_ lado: Lado) -> some View {
        Button { documento.anadirHoja(lado) } label: {
            Image(systemName: "plus").font(.system(size: 12, weight: .bold)).frame(width: 26, height: 26)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .help("Añadir hoja por \(nombre(lado))")
        .disabled(!documento.proyecto.hojas.puedeAnadir(lado))
    }

    private func nombre(_ lado: Lado) -> String {
        switch lado {
        case .arriba: "arriba"
        case .abajo: "abajo"
        case .izquierda: "la izquierda"
        case .derecha: "la derecha"
        }
    }

    /// Dibujo pequeño de la cuadrícula de hojas.
    private struct Esquema: View {
        let hojas: DisposicionHojas
        var body: some View {
            let escala = min(84 / hojas.tamanoTotal.width, 84 / hojas.tamanoTotal.height)
            let celda = CGSize(width: hojas.tamanoHoja.width * escala, height: hojas.tamanoHoja.height * escala)
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                ForEach(0..<hojas.filas, id: \.self) { fila in
                    GridRow {
                        ForEach(0..<hojas.columnas, id: \.self) { col in
                            Rectangle().fill(.white)
                                .overlay(Rectangle().stroke(Color.accentColor, lineWidth: 1.5))
                                .overlay(Text("\(fila * hojas.columnas + col + 1)").font(.system(size: 9)).foregroundStyle(.black.opacity(0.6)))
                                .frame(width: celda.width, height: celda.height)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Imagen

private struct SeccionImagen: View {
    let documento: ControladorDocumento
    let imagen: ObjetoImagen

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TituloSeccion("Imagen")
            HStack(alignment: .bottom, spacing: 6) {
                CampoCM(titulo: "Ancho", valor: imagen.marco.width / 10) { documento.fijarAnchoImagen(cm: $0) }
                Image(systemName: "lock.fill").foregroundStyle(Color.accentColor).padding(.bottom, 7)
                    .help("La proporción está bloqueada: la imagen nunca se deforma")
                CampoCM(titulo: "Alto", valor: imagen.marco.height / 10) { documento.fijarAltoImagen(cm: $0) }
            }
            Text("La imagen nunca se deforma: al cambiar el ancho, el alto se ajusta solo.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Ajustar a la hoja") { documento.ajustarImagenALaHoja() }
                Button("Centrar") { documento.centrarImagen() }
            }
            Button("Cambiar imagen…") {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.image]
                guard panel.runModal() == .OK, let url = panel.url, let datos = try? Data(contentsOf: url) else { return }
                Task { try? await documento.cambiarImagen(datos) }
            }
            Button("Borrar imagen", role: .destructive) { documento.borrarSeleccion() }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
    }
}

/// Campo numérico en centímetros.
struct CampoCM: View {
    let titulo: String
    let valor: CGFloat
    let alCambiar: (Double) -> Void
    @State private var texto = ""
    @FocusState private var enfocado: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titulo).font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                TextField(titulo, text: $texto)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .focused($enfocado)
                    .onSubmit(aplicar)
                    .onChange(of: enfocado) { _, ahora in if !ahora { aplicar() } }
                Text("cm").foregroundStyle(.secondary)
            }
        }
        .onAppear { texto = formato(valor) }
        .onChange(of: valor) { _, nuevo in if !enfocado { texto = formato(nuevo) } }
    }

    private func aplicar() {
        let limpio = texto.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        if let v = Double(limpio), v > 0.4, v < 500 { alCambiar(v) } else { texto = formato(valor) }
    }

    private func formato(_ v: CGFloat) -> String { Unidades.numeroCM(v * 10) }
}

// MARK: - Texto

private struct SeccionTexto: View {
    let documento: ControladorDocumento
    let texto: ObjetoTexto
    @State private var mostrarSelector = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TituloSeccion("Texto")

            VStack(alignment: .leading, spacing: 4) {
                Text("Tipografía").font(.caption).foregroundStyle(.secondary)
                Button { mostrarSelector = true } label: {
                    HStack {
                        Text(texto.familia).font(.custom(texto.fuente, size: 20)).lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10).frame(height: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(.background, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.quaternary))
                .popover(isPresented: $mostrarSelector, arrowEdge: .leading) {
                    SelectorTipografia(seleccionada: texto.familia) { familia in
                        let estilo = Tipografias.estiloNormal(de: familia)
                        documento.cambiarTexto(agrupar: "fuente") { $0.familia = familia; $0.fuente = estilo?.postscript ?? familia }
                    }
                }
            }

            let estilos = Tipografias.estilos(de: texto.familia)
            if estilos.count > 1 {
                Picker("Estilo", selection: Binding(get: { texto.fuente }, set: { ps in documento.cambiarTexto(agrupar: "estilo") { $0.fuente = ps } })) {
                    ForEach(estilos) { e in Text(e.nombre).tag(e.postscript) }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Tamaño").fontWeight(.medium)
                    Spacer()
                    Text("\(Int(texto.tamano)) pt").font(.title3.weight(.semibold)).monospacedDigit()
                }
                Slider(value: Binding(get: { Double(texto.tamano) },
                                      set: { v in documento.cambiarTexto(agrupar: "tamano") { $0.tamano = CGFloat(v.rounded()) } }),
                       in: Double(ObjetoTexto.tamanoMinimo)...Double(ObjetoTexto.tamanoMaximo)) {
                    Text("Tamaño")
                } minimumValueLabel: { Text("\(Int(ObjetoTexto.tamanoMinimo))").font(.caption) }
                  maximumValueLabel: { Text("\(Int(ObjetoTexto.tamanoMaximo))").font(.caption) }
                Text("Altura de las mayúsculas ≈ \(Unidades.alturaMayusculasCM(puntos: texto.tamano))")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Picker("Alineación", selection: Binding(get: { texto.alineacion }, set: { a in documento.cambiarTexto(agrupar: "alineacion") { $0.alineacion = a } })) {
                Image(systemName: "text.alignleft").tag(AlineacionTexto.izquierda)
                Image(systemName: "text.aligncenter").tag(AlineacionTexto.centro)
                Image(systemName: "text.alignright").tag(AlineacionTexto.derecha)
            }
            .pickerStyle(.segmented)

            Button("Borrar texto", role: .destructive) { documento.borrarSeleccion() }
                .buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
    }
}

// MARK: - Medida

private struct SeccionMedida: View {
    let documento: ControladorDocumento
    let medida: ObjetoMedida

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TituloSeccion("Medida")
            Text(medida.texto).font(.system(size: 34, weight: .bold)).monospacedDigit()
            Text("Arrastra los puntos de los extremos para cambiarla. Las medidas también se imprimen.")
                .font(.caption).foregroundStyle(.secondary)
            Button("Borrar medida", role: .destructive) { documento.borrarSeleccion() }
                .buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
    }
}

// MARK: - Ayuda y Ver

private struct AyudaHerramienta: View {
    let herramienta: Herramienta
    let varios: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TituloSeccion(varios ? "Varios objetos" : herramienta.nombre)
            Text(varios ? "Arrástralos para moverlos juntos, o pulsa ⌫ para borrarlos." : ayuda)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var ayuda: String {
        switch herramienta {
        case .seleccionar: "Pincha en una imagen o un texto para moverlo. Tira de las esquinas para cambiar el tamaño. Con ⌘ pulsada se desactiva el imán."
        case .texto: "Dibuja una caja en la hoja y escribe dentro. Doble clic en un texto para cambiarlo."
        case .medir: "Pincha en el punto A y arrastra hasta el punto B. Con ⇧ la línea va recta."
        case .zoom: "Clic para acercar (⌥ clic para alejar). Pincha y arrastra a la derecha o a la izquierda para hacer zoom poco a poco."
        }
    }
}

private struct SeccionVer: View {
    @Environment(ModeloApp.self) private var app
    let documento: ControladorDocumento

    var body: some View {
        @Bindable var app = app
        VStack(alignment: .leading, spacing: 10) {
            TituloSeccion("Ver")
            Toggle("Imán (alinear solo)", isOn: $app.iman)
            Toggle("Mostrar guías", isOn: $app.mostrarGuias)
            Toggle("Mostrar zona que no imprime", isOn: $app.mostrarZonaSinImprimir)
            if !documento.proyecto.guias.isEmpty {
                Button("Borrar todas las guías") { documento.borrarGuias() }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
            }
            Text("Para sacar una guía, pincha en una regla y arrastra hacia la hoja. Para quitarla, arrástrala de vuelta a la regla.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.switch)
    }
}
