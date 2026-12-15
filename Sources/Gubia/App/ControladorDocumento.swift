import AppKit
import GubiaCore
import Observation

/// El proyecto abierto. Todas las modificaciones pasan por `editar`, que:
///  1. registra el paso para Deshacer (⌘Z),
///  2. programa el guardado automático (medio segundo después del último cambio).
@MainActor @Observable
final class ControladorDocumento {
    enum EstadoGuardado: Equatable { case guardado, guardando, error(String) }

    let paquete: PaqueteProyecto
    private(set) var proyecto: Proyecto
    var seleccion: Set<UUID> = []
    var herramienta: Herramienta {
        didSet { proyecto.vista.herramienta = herramienta; lienzo?.herramientaCambiada() }
    }
    private(set) var estadoGuardado: EstadoGuardado = .guardado
    /// Zoom actual del lienzo (1 = 100 %). Lo actualiza el lienzo.
    var zoom: CGFloat = 1

    @ObservationIgnored let deshacer = UndoManager()
    @ObservationIgnored let cache: CacheImagenes
    /// Identifica las imágenes de este proyecto en la caché de memoria, para liberarlas al cerrar.
    @ObservationIgnored let grupoCache = UUID().uuidString
    @ObservationIgnored weak var lienzo: VistaLienzo?
    @ObservationIgnored private var tareaGuardado: Task<Void, Never>?
    @ObservationIgnored private var ultimoGrupo: (clave: String, fecha: Date)?
    @ObservationIgnored private let ajustes: Ajustes

    init(url: URL, cache: CacheImagenes, ajustes: Ajustes) throws {
        let paquete = PaqueteProyecto(url: url)
        let cargado = try paquete.cargar()
        self.paquete = paquete
        proyecto = cargado
        herramienta = cargado.vista.herramienta
        self.cache = cache
        self.ajustes = ajustes
        deshacer.levelsOfUndo = 100
        // Cada cambio es un paso de Deshacer propio (no se agrupan por evento del sistema).
        deshacer.groupsByEvent = false
        _ = try? paquete.versiones.copiarSiToca(proyecto)
    }

    var nombre: String { paquete.nombre }

    // MARK: Editar, deshacer y guardar

    /// Aplica un cambio con Deshacer. Si `agrupar` coincide con el cambio anterior (por ejemplo, mover
    /// un deslizador), se deshace todo de una vez.
    func editar(_ nombre: String, agrupar: String? = nil, _ cambio: (inout Proyecto) -> Void) {
        let antes = proyecto
        cambio(&proyecto)
        guard proyecto != antes else { return }
        let ahora = Date()
        let mismoGrupo = agrupar != nil && ultimoGrupo?.clave == agrupar && ahora.timeIntervalSince(ultimoGrupo!.fecha) < 1.5
        if !mismoGrupo { registrarDeshacer(antes, nombre) }
        ultimoGrupo = agrupar.map { ($0, ahora) }
        programarGuardado()
        lienzo?.sincronizar()
    }

    private func registrarDeshacer(_ antes: Proyecto, _ nombre: String) {
        let agrupar = !deshacer.isUndoing && !deshacer.isRedoing
        if agrupar { deshacer.beginUndoGrouping() }
        defer { if agrupar { deshacer.endUndoGrouping() } }
        deshacer.registerUndo(withTarget: self) { yo in
            let actual = yo.proyecto
            yo.proyecto = antes
            yo.seleccion = yo.seleccion.filter { antes.objeto($0) != nil }
            yo.registrarDeshacer(actual, nombre)
            yo.programarGuardado()
            yo.lienzo?.sincronizar()
        }
        deshacer.setActionName(nombre)
    }

    func programarGuardado() {
        estadoGuardado = .guardando
        tareaGuardado?.cancel()
        tareaGuardado = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.guardarAhora()
        }
    }

    /// Guarda ya (al cerrar, al cambiar de proyecto, al salir de la app o con ⌘S).
    func guardarAhora() {
        tareaGuardado?.cancel()
        tareaGuardado = nil
        do {
            try paquete.guardar(proyecto)
            _ = try? paquete.versiones.copiarSiToca(proyecto)
            estadoGuardado = .guardado
        } catch {
            estadoGuardado = .error(error.localizedDescription)
        }
    }

    /// Guarda, borra imágenes que ya no se usan y libera la memoria del proyecto.
    func cerrar() {
        lienzo?.terminarEdicionTexto()
        guardarAhora()
        paquete.limpiarImagenes(enUso: proyecto.imagenesUsadas)
        cache.liberar(grupo: grupoCache)
        deshacer.removeAllActions()
        lienzo = nil
    }

    /// Zoom y herramienta: se guardan, pero no cuentan para Deshacer.
    func guardarVista(zoom: CGFloat) {
        self.zoom = zoom
        guard abs(proyecto.vista.zoom - zoom) > 0.001 else { return }
        proyecto.vista.zoom = zoom
        programarGuardado()
    }

    // MARK: Selección

    var objetoSeleccionado: Objeto? {
        seleccion.count == 1 ? proyecto.objeto(seleccion.first!) : nil
    }

    func seleccionar(_ ids: Set<UUID>) {
        guard ids != seleccion else { return }
        seleccion = ids
        lienzo?.sincronizar()
    }

    // MARK: Objetos

    func importarImagen(_ datos: Data, centro: CGPoint? = nil) async throws {
        let paquete = self.paquete
        let guardada = try await Task.detached(priority: .userInitiated) { try paquete.importarImagen(datos) }.value
        let hoja = centro.map { proyecto.hojas.hoja(en: $0) } ?? proyecto.hojas.rectangulosHojas[0]
        var marco = ObjetoImagen.encajar(proporcion: guardada.pixeles.width / guardada.pixeles.height, en: hoja.insetBy(dx: 15, dy: 15))
        if let centro { marco.origin = CGPoint(x: centro.x - marco.width / 2, y: centro.y - marco.height / 2) }
        let imagen = ObjetoImagen(huella: guardada.huella, pixeles: guardada.pixeles, marco: marco)
        editar("Añadir imagen") { $0.objetos.append(.imagen(imagen)) }
        herramienta = .seleccionar
        seleccionar([imagen.id])
    }

    /// Sustituye la imagen seleccionada por otra, manteniendo el ancho y el centro.
    func cambiarImagen(_ datos: Data) async throws {
        guard let actual = objetoSeleccionado?.imagen else { return }
        let paquete = self.paquete
        let guardada = try await Task.detached { try paquete.importarImagen(datos) }.value
        editar("Cambiar imagen") { p in
            p.modificar(actual.id) { o in
                guard var i = o.imagen else { return }
                i.huella = guardada.huella
                i.pixeles = guardada.pixeles
                i.fijarAncho(actual.marco.width)
                o = .imagen(i)
            }
        }
    }

    @discardableResult
    func anadirTexto(en marco: CGRect) -> UUID {
        let fuente = ajustes.ultimaFuente ?? Tipografias.porDefecto
        let texto = ObjetoTexto(marco: marco, texto: "", familia: fuente.familia, fuente: fuente.fuente, tamano: 72)
        editar("Añadir texto") { $0.objetos.append(.texto(texto)) }
        seleccionar([texto.id])
        return texto.id
    }

    /// Mientras se escribe: un único paso de Deshacer por caja de texto.
    func escribir(_ texto: String, en id: UUID, alto: CGFloat? = nil) {
        editar("Escribir", agrupar: "texto-\(id)") { p in
            p.modificar(id) { o in
                guard var t = o.texto else { return }
                t.texto = texto
                if let alto, alto > t.marco.height { t.marco.size.height = alto }
                o = .texto(t)
            }
        }
    }

    func anadirMedida(desde a: CGPoint, hasta b: CGPoint) {
        let m = ObjetoMedida(inicio: a, fin: b)
        editar("Medir") { $0.objetos.append(.medida(m)) }
    }

    func borrarSeleccion() {
        guard !seleccion.isEmpty else { return }
        let ids = seleccion
        editar("Borrar") { $0.objetos.removeAll { ids.contains($0.id) } }
        seleccionar([])
    }

    func desplazar(_ ids: Set<UUID>, _ v: CGVector, nombre: String = "Mover") {
        guard v != .zero else { return }
        editar(nombre, agrupar: nombre == "Mover con flechas" ? "flechas" : nil) { p in
            for id in ids { p.modificar(id) { $0.desplazar(v) } }
        }
    }

    func fijarMarco(_ id: UUID, _ marco: CGRect) {
        editar("Cambiar tamaño") { p in
            p.modificar(id) { o in
                switch o {
                case .imagen(var i): i.marco = marco; o = .imagen(i)
                case .texto(var t): t.marco = marco; o = .texto(t)
                case .medida: break
                }
            }
        }
    }

    func fijarExtremos(_ id: UUID, inicio: CGPoint, fin: CGPoint) {
        editar("Cambiar medida") { p in
            p.modificar(id) { o in
                guard var m = o.medida else { return }
                m.inicio = inicio; m.fin = fin
                o = .medida(m)
            }
        }
    }

    // MARK: Imagen seleccionada (inspector)

    func fijarAnchoImagen(cm: Double) { modificarImagen { $0.fijarAncho(CGFloat(cm) * 10) } }
    func fijarAltoImagen(cm: Double) { modificarImagen { $0.fijarAlto(CGFloat(cm) * 10) } }

    func ajustarImagenALaHoja() {
        let hojas = proyecto.hojas
        modificarImagen { i in
            let hoja = hojas.hoja(en: i.marco.centro)
            i.marco = ObjetoImagen.encajar(proporcion: i.proporcion, en: hoja.insetBy(dx: 5, dy: 5))
        }
    }

    func centrarImagen() {
        let hojas = proyecto.hojas
        modificarImagen { i in
            let c = hojas.numeroDeHojas > 1 ? hojas.limites.centro : hojas.hoja(en: i.marco.centro).centro
            i.marco.origin = CGPoint(x: c.x - i.marco.width / 2, y: c.y - i.marco.height / 2)
        }
    }

    private func modificarImagen(_ cambio: @escaping (inout ObjetoImagen) -> Void) {
        guard let id = objetoSeleccionado?.imagen?.id else { return }
        editar("Cambiar imagen", agrupar: "imagen-\(id)") { p in
            p.modificar(id) { o in
                guard var i = o.imagen else { return }
                cambio(&i)
                o = .imagen(i)
            }
        }
    }

    // MARK: Texto seleccionado (inspector)

    func cambiarTexto(agrupar: String, _ cambio: @escaping (inout ObjetoTexto) -> Void) {
        guard let id = objetoSeleccionado?.texto?.id else { return }
        editar("Cambiar texto", agrupar: "\(agrupar)-\(id)") { p in
            p.modificar(id) { o in
                guard var t = o.texto else { return }
                cambio(&t)
                Self.ajustarAlto(&t)
                o = .texto(t)
            }
        }
        if let t = proyecto.objeto(id)?.texto { ajustes.ultimaFuente = (t.familia, t.fuente) }
    }

    /// La caja de texto crece hacia abajo si el texto ya no cabe (al agrandar la letra, por ejemplo).
    static func ajustarAlto(_ t: inout ObjetoTexto) {
        guard !t.texto.isEmpty else { return }
        let necesario = DibujoHojas.textoAtribuido(t).boundingRect(
            with: CGSize(width: Unidades.pt(t.marco.width), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading])
        let alto = Unidades.mm(ceil(necesario.height) + 4)
        if alto > t.marco.height { t.marco.size.height = alto }
    }

    // MARK: Hojas y guías

    func anadirHoja(_ lado: Lado) {
        editar("Añadir hoja") { p in
            let v = p.hojas.anadir(lado)
            p.desplazarTodo(v)
        }
    }

    func quitarHoja(_ lado: Lado) {
        editar("Quitar hoja") { p in
            let v = p.hojas.quitar(lado)
            p.desplazarTodo(v)
        }
    }

    func fijarOrientacion(_ o: Orientacion) {
        editar("Cambiar orientación") { $0.hojas.orientacion = o }
    }

    func anadirGuia(_ eje: Guia.Eje, en posicion: CGFloat) {
        editar("Añadir guía") { $0.guias.append(Guia(eje: eje, posicion: posicion)) }
    }

    func moverGuia(_ id: UUID, a posicion: CGFloat) {
        editar("Mover guía") { p in
            if let i = p.guias.firstIndex(where: { $0.id == id }) { p.guias[i].posicion = posicion }
        }
    }

    func borrarGuia(_ id: UUID) { editar("Borrar guía") { $0.guias.removeAll { $0.id == id } } }
    func borrarGuias() { editar("Borrar guías") { $0.guias.removeAll() } }

    // MARK: Versiones

    func recuperar(_ version: Versiones.Version) throws {
        let anterior = try paquete.versiones.cargar(version)
        try paquete.versiones.copiar(proyecto)   // lo de ahora también se guarda, por si acaso
        editar("Recuperar versión") { p in
            let vista = p.vista
            p = anterior
            p.vista = vista
        }
        seleccionar([])
        guardarAhora()
    }

    // MARK: Imágenes para dibujar

    /// Imagen en alta resolución para imprimir o exportar (máx. 4096 px de lado).
    func imagenParaImprimir(_ o: ObjetoImagen) -> CGImage? {
        guard let url = paquete.urlImagen(o.huella) else { return nil }
        let lado = CacheImagenes.escalon(para: 4096, original: o.pixeles)
        return cache.cargar(huella: o.huella, original: url, lado: lado, grupo: grupoCache, guardarEnMemoria: false)
    }

    func imagenPequena(_ o: ObjetoImagen) -> CGImage? {
        guard let url = paquete.urlImagen(o.huella) else { return nil }
        return cache.cargar(huella: o.huella, original: url, lado: CacheImagenes.escalon(para: 512, original: o.pixeles), grupo: grupoCache)
    }
}
