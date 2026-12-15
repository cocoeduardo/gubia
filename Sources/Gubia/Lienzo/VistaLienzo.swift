import AppKit
import GubiaCore

/// El lienzo: hojas, objetos y guías.
///
/// Para que todo vaya a 60 fps:
///  - Cada objeto es una vista con su propia capa (Core Animation). Al arrastrar solo se cambia su
///    posición; no se redibuja nada.
///  - El zoom lo hace NSScrollView (magnificación por GPU).
///  - El modelo solo se modifica al soltar el ratón (un único paso de Deshacer y un único guardado).
///
/// Partes de esta clase en otros archivos:
///   VistaLienzo+Raton.swift     herramientas (seleccionar, texto, medir, zoom, mano)
///   VistaLienzo+Teclado.swift   teclas, pegar y zoom por menú
///   VistaLienzo+Arrastre.swift  soltar imágenes y sacar guías de las reglas
@MainActor
final class VistaLienzo: NSView {
    /// Espacio alrededor de las hojas (mm), para poder dejar cosas fuera y que el zoom respire.
    static let margenMesa: CGFloat = 80

    weak var documento: ControladorDocumento?
    weak var app: ModeloApp?

    let vistaHojas = VistaHojas()
    let contenedor = ContenedorObjetos()
    let superposicion = Superposicion()
    var vistasObjetos: [UUID: VistaObjeto] = [:]
    var editor: EditorTexto?
    var arrastre: Arrastre = .ninguno
    var espacioPulsado = false
    var zoomInicialAplicado = false

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var undoManager: UndoManager? { documento?.deshacer }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        for v in [vistaHojas, contenedor, superposicion] as [NSView] { addSubview(v) }
        registerForDraggedTypes(LectorImagenes.tiposArrastre)
    }

    required init?(coder: NSCoder) { fatalError() }

    var escala: CGFloat { enclosingScrollView?.magnification ?? 1 }

    // MARK: Conversión de coordenadas (modelo en mm ↔ vista en puntos)

    func vista(_ p: CGPoint) -> CGPoint { Unidades.pt(CGPoint(x: p.x + Self.margenMesa, y: p.y + Self.margenMesa)) }
    func vista(_ r: CGRect) -> CGRect { Unidades.pt(r.offsetBy(dx: Self.margenMesa, dy: Self.margenMesa)) }
    func modelo(_ p: CGPoint) -> CGPoint { let m = Unidades.mm(p); return CGPoint(x: m.x - Self.margenMesa, y: m.y - Self.margenMesa) }
    func modelo(evento: NSEvent) -> CGPoint { modelo(convert(evento.locationInWindow, from: nil)) }

    /// Cuántos mm son `pixeles` de pantalla con el zoom actual (para tolerancias de clic e imán).
    func mm(pixeles: CGFloat) -> CGFloat { Unidades.mm(pixeles / escala) }

    // MARK: Sincronizar con el modelo

    /// Pone las vistas de acuerdo con el proyecto. Solo toca lo que ha cambiado.
    func sincronizar() {
        guard let doc = documento, let app else { return }
        let p = doc.proyecto
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let total = Unidades.pt(CGSize(width: p.hojas.tamanoTotal.width + 2 * Self.margenMesa,
                                       height: p.hojas.tamanoTotal.height + 2 * Self.margenMesa))
        if frame.size != total { setFrameSize(total) }
        for v in [vistaHojas, contenedor, superposicion] as [NSView] where v.frame != bounds { v.frame = bounds }

        vistaHojas.actualizar(hojas: p.hojas.rectangulosHojas.map(vista), margen: Unidades.pt(ServicioImpresion.margenImpresora),
                              mostrarZona: app.mostrarZonaSinImprimir, numerar: p.hojas.numeroDeHojas > 1)

        // Objetos: quitar los que ya no están, crear los nuevos y actualizar todos (en orden).
        let ids = Set(p.objetos.map(\.id))
        for (id, v) in vistasObjetos where !ids.contains(id) { v.removeFromSuperview(); vistasObjetos[id] = nil }
        var orden: [NSView] = []
        for objeto in p.objetos {
            let v = vistasObjetos[objeto.id] ?? crearVista(para: objeto)
            vistasObjetos[objeto.id] = v
            v.actualizar(objeto, lienzo: self)
            orden.append(v)
        }
        if let editor {
            if let t = p.objeto(editor.id)?.texto { editor.aplicar(t) }
            orden.append(editor)
        }
        if contenedor.subviews != orden { contenedor.subviews = orden }

        actualizarSuperposicion()
    }

    private func crearVista(para objeto: Objeto) -> VistaObjeto {
        switch objeto {
        case .imagen: VistaImagen()
        case .texto: VistaTexto()
        case .medida: VistaMedida()
        }
    }

    func actualizarSuperposicion() {
        guard let doc = documento, let app else { return }
        let marcos = doc.seleccion.compactMap { id -> (Objeto, CGRect)? in
            guard let o = doc.proyecto.objeto(id), let v = vistasObjetos[id] else { return nil }
            return (o, v.marcoModelo(lienzo: self) ?? o.marco)
        }
        superposicion.actualizar(lienzo: self, guias: app.mostrarGuias ? doc.proyecto.guias : [],
                                 seleccion: marcos, editando: editor != nil)
    }

    // MARK: Zoom

    /// Se llama cuando cambia el zoom: grosores de línea, tiradores y resolución de imágenes.
    func zoomCambiado() {
        documento?.guardarVista(zoom: escala)
        for v in vistasObjetos.values { v.zoomCambiado(lienzo: self) }
        actualizarSuperposicion()
    }

    func fijarZoom(_ z: CGFloat, centro: CGPoint? = nil) {
        guard let sv = enclosingScrollView else { return }
        let limitado = min(max(z, sv.minMagnification), sv.maxMagnification)
        let c = centro ?? CGPoint(x: sv.documentVisibleRect.midX, y: sv.documentVisibleRect.midY)
        sv.setMagnification(limitado, centeredAt: c)
        zoomCambiado()
    }

    /// Que se vean todas las hojas enteras.
    func ajustarAVentana() {
        guard let sv = enclosingScrollView, let doc = documento else { return }
        layoutSubtreeIfNeeded()
        let hojas = vista(doc.proyecto.hojas.limites).insetBy(dx: -Unidades.pt(12), dy: -Unidades.pt(12))
        let visible = sv.contentView.frame.size
        guard visible.width > 10, visible.height > 10 else { return }
        let z = min(visible.width / hojas.width, visible.height / hojas.height)
        fijarZoom(z, centro: CGPoint(x: hojas.midX, y: hojas.midY))
    }

    /// 1 cm en pantalla = 1 cm de verdad (según el tamaño físico de la pantalla).
    func tamanoReal() {
        guard let pantalla = window?.screen ?? NSScreen.main,
              let id = pantalla.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return }
        let mmPantalla = CGDisplayScreenSize(id).width
        guard mmPantalla > 0 else { fijarZoom(1); return }
        let puntosPorMMPantalla = pantalla.frame.width / mmPantalla
        fijarZoom(puntosPorMMPantalla / Unidades.puntosPorMM)
    }

    /// Al abrir un proyecto: el zoom que tenía, o ajustar a la ventana.
    func aplicarZoomInicial() {
        guard !zoomInicialAplicado, let doc = documento, let sv = enclosingScrollView, sv.contentView.frame.width > 10 else { return }
        zoomInicialAplicado = true
        if doc.proyecto.vista.zoom > 0 {
            fijarZoom(doc.proyecto.vista.zoom, centro: vista(doc.proyecto.hojas.limites.centro))
        } else {
            ajustarAVentana()
        }
    }

    func herramientaCambiada() {
        terminarEdicionTexto()
        window?.invalidateCursorRects(for: self)
        actualizarSuperposicion()
    }

    override func resetCursorRects() {
        let cursor: NSCursor = switch documento?.herramienta ?? .seleccionar {
        case .seleccionar: .arrow
        case .texto: .iBeam
        case .medir: .crosshair
        case .zoom: Self.cursorZoom
        }
        addCursorRect(visibleRect, cursor: espacioPulsado ? .openHand : cursor)
    }

    static let cursorZoom: NSCursor = {
        let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        let img = NSImage(systemSymbolName: "plus.magnifyingglass", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) ?? NSImage()
        return NSCursor(image: img, hotSpot: NSPoint(x: 7, y: 7))
    }()
}

/// Vista que deja pasar los clics al lienzo.
class VistaSinClics: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
