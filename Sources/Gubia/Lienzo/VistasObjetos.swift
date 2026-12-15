import AppKit
import GubiaCore

/// Base de las vistas de objetos (imagen, texto, medida). No reciben clics: los gestiona el lienzo.
class VistaObjeto: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func actualizar(_ objeto: Objeto, lienzo: VistaLienzo) {}
    func zoomCambiado(lienzo: VistaLienzo) {}
    /// Marco actual en mm (puede diferir del modelo mientras se arrastra).
    func marcoModelo(lienzo: VistaLienzo) -> CGRect? { nil }
    /// Mientras se arrastra: mover/redimensionar sin tocar el modelo.
    func mostrarProvisional(_ objeto: Objeto, lienzo: VistaLienzo) { actualizar(objeto, lienzo: lienzo) }
}

/// Contenedor de los objetos: solo deja pasar clics al editor de texto.
final class ContenedorObjetos: VistaSinClics {
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let editor = subviews.last as? EditorTexto else { return nil }
        let p = convert(point, from: superview)
        return editor.frame.contains(p) ? editor : nil
    }
}

// MARK: - Imagen

/// Imagen pintada en una capa. Carga en segundo plano una copia del tamaño justo para el zoom.
final class VistaImagen: VistaObjeto {
    private var imagen: ObjetoImagen?
    private var ladoCargado = 0
    private var ladoPedido = 0

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        layer?.contentsGravity = .resize
        layer?.magnificationFilter = .linear
        layer?.minificationFilter = .trilinear
        layer?.backgroundColor = NSColor(white: 0.93, alpha: 1).cgColor
    }

    required init?(coder: NSCoder) { fatalError() }

    override func actualizar(_ objeto: Objeto, lienzo: VistaLienzo) {
        guard let o = objeto.imagen else { return }
        let cambioImagen = imagen?.huella != o.huella
        imagen = o
        frame = lienzo.vista(o.marco)
        if cambioImagen { ladoCargado = 0; ladoPedido = 0; layer?.contents = nil }
        pedirResolucion(lienzo: lienzo)
    }

    override func zoomCambiado(lienzo: VistaLienzo) { pedirResolucion(lienzo: lienzo) }

    override func marcoModelo(lienzo: VistaLienzo) -> CGRect? { imagen.map { _ in Unidades.mm(frame.offsetBy(dx: -Unidades.pt(VistaLienzo.margenMesa), dy: -Unidades.pt(VistaLienzo.margenMesa))) } }

    /// Pide la copia reducida adecuada (nunca la foto entera) en segundo plano.
    private func pedirResolucion(lienzo: VistaLienzo) {
        guard let o = imagen, let doc = lienzo.documento, let url = doc.paquete.urlImagen(o.huella) else { return }
        let factor = (window?.backingScaleFactor ?? 2) * lienzo.escala
        let lado = CacheImagenes.escalon(para: max(frame.width, frame.height) * factor, original: o.pixeles)
        guard lado > ladoCargado, lado != ladoPedido else { return }
        if let enMemoria = doc.cache.enMemoria(huella: o.huella, lado: lado) {
            poner(enMemoria, lado: lado)
            return
        }
        ladoPedido = lado
        let cache = doc.cache, grupo = doc.grupoCache, huella = o.huella
        Task { [weak self] in
            // Decodificar fuera del hilo principal; ponerla en pantalla en el principal.
            let cg = await Task.detached(priority: .userInitiated) {
                cache.cargar(huella: huella, original: url, lado: lado, grupo: grupo)
            }.value
            guard let self, let cg, self.imagen?.huella == huella else { return }
            self.poner(cg, lado: lado)
        }
    }

    private func poner(_ cg: CGImage, lado: Int) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = cg
        layer?.backgroundColor = nil
        CATransaction.commit()
        ladoCargado = lado
    }
}

// MARK: - Texto

/// Texto dibujado con AppKit (se ve nítido a cualquier zoom).
final class VistaTexto: VistaObjeto {
    private var texto: ObjetoTexto?
    var oculto = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) { fatalError() }

    override func actualizar(_ objeto: Objeto, lienzo: VistaLienzo) {
        guard let o = objeto.texto else { return }
        let nuevoMarco = lienzo.vista(o.marco)
        if frame != nuevoMarco { frame = nuevoMarco }
        if texto != o { texto = o; needsDisplay = true }
    }

    override func marcoModelo(lienzo: VistaLienzo) -> CGRect? {
        Unidades.mm(frame.offsetBy(dx: -Unidades.pt(VistaLienzo.margenMesa), dy: -Unidades.pt(VistaLienzo.margenMesa)))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let texto, !oculto else { return }
        if texto.texto.isEmpty {
            NSColor.tertiaryLabelColor.setStroke()
            let borde = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1))
            borde.setLineDash([4, 4], count: 2, phase: 0)
            borde.stroke()
            return
        }
        DibujoHojas.textoAtribuido(texto).draw(with: bounds, options: [.usesLineFragmentOrigin, .usesFontLeading])
    }
}

// MARK: - Medida

/// Cota de la herramienta Medir: línea discontinua, dos puntos y la medida en el centro.
/// Los grosores y la etiqueta mantienen su tamaño en pantalla con cualquier zoom.
final class VistaMedida: VistaObjeto {
    private let linea = CAShapeLayer()
    private let puntos = CAShapeLayer()
    private let etiqueta = CATextLayer()
    private let fondoEtiqueta = CALayer()
    private var medida: ObjetoMedida?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        let color = DibujoHojas.colorMedida.cgColor
        linea.strokeColor = color
        linea.fillColor = nil
        puntos.fillColor = color
        fondoEtiqueta.backgroundColor = color
        etiqueta.foregroundColor = .white
        etiqueta.alignmentMode = .center
        etiqueta.font = NSFont.systemFont(ofSize: 12, weight: .bold)
        for c in [linea, puntos, fondoEtiqueta, etiqueta] { layer?.addSublayer(c) }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func actualizar(_ objeto: Objeto, lienzo: VistaLienzo) {
        guard let m = objeto.medida else { return }
        medida = m
        dibujar(lienzo: lienzo)
    }

    override func zoomCambiado(lienzo: VistaLienzo) { dibujar(lienzo: lienzo) }

    private func dibujar(lienzo: VistaLienzo) {
        guard let m = medida else { return }
        let s = 1 / lienzo.escala
        let a = lienzo.vista(m.inicio), b = lienzo.vista(m.fin)
        let margen = 60 * s
        frame = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y)).insetBy(dx: -margen, dy: -margen)
        let la = convert(a, from: superview), lb = convert(b, from: superview)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let camino = CGMutablePath(); camino.move(to: la); camino.addLine(to: lb)
        linea.path = camino
        linea.lineWidth = 2 * s
        linea.lineDashPattern = [NSNumber(value: Double(6 * s)), NSNumber(value: Double(4 * s))]
        let r = 5 * s
        let circulos = CGMutablePath()
        for p in [la, lb] { circulos.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }
        puntos.path = circulos

        etiqueta.string = m.texto
        etiqueta.fontSize = 12 * s
        etiqueta.contentsScale = (window?.backingScaleFactor ?? 2) * lienzo.escala
        let ancho = (CGFloat(m.texto.count) * 7.6 + 18) * s, alto = 22 * s
        let medio = CGPoint(x: (la.x + lb.x) / 2, y: (la.y + lb.y) / 2)
        fondoEtiqueta.frame = CGRect(x: medio.x - ancho / 2, y: medio.y - alto / 2, width: ancho, height: alto)
        fondoEtiqueta.cornerRadius = alto / 2
        etiqueta.frame = fondoEtiqueta.frame.insetBy(dx: 0, dy: 4 * s)
        CATransaction.commit()
    }
}

// MARK: - Hojas

/// Las hojas A4 con su sombra y la zona que la impresora no imprime (rayada en rojo).
final class VistaHojas: VistaSinClics {
    private var capas: [CALayer] = []
    private var estado: [CGRect] = []
    private var estadoMargen: CGFloat = -1
    private var estadoZona = true

    private static let rayado: CGColor = {
        let img = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { r in
            NSColor.white.setFill(); r.fill()
            NSColor(srgbRed: 0.92, green: 0.72, blue: 0.72, alpha: 1).setStroke()
            let p = NSBezierPath(); p.lineWidth = 1.2
            p.move(to: NSPoint(x: 0, y: 0)); p.line(to: NSPoint(x: 8, y: 8)); p.stroke()
            return true
        }
        return NSColor(patternImage: img).cgColor
    }()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }

    required init?(coder: NSCoder) { fatalError() }

    func actualizar(hojas: [CGRect], margen: CGFloat, mostrarZona: Bool, numerar: Bool) {
        guard hojas != estado || margen != estadoMargen || mostrarZona != estadoZona else { return }
        estado = hojas; estadoMargen = margen; estadoZona = mostrarZona
        capas.forEach { $0.removeFromSuperlayer() }
        capas = hojas.enumerated().map { i, r in
            let hoja = CALayer()
            hoja.frame = r
            hoja.backgroundColor = mostrarZona ? Self.rayado : .white
            hoja.shadowOpacity = 0.18
            hoja.shadowRadius = 8
            hoja.shadowOffset = CGSize(width: 0, height: -2)
            hoja.shadowPath = CGPath(rect: CGRect(origin: .zero, size: r.size), transform: nil)
            if mostrarZona {
                let util = CALayer()
                util.frame = CGRect(origin: .zero, size: r.size).insetBy(dx: margen, dy: margen)
                util.backgroundColor = .white
                hoja.addSublayer(util)
            }
            if numerar {
                let t = CATextLayer()
                t.string = "Hoja \(i + 1)"
                t.fontSize = 10
                t.foregroundColor = NSColor(white: 0.42, alpha: 1).cgColor
                t.contentsScale = 4
                t.frame = CGRect(x: 0, y: -16, width: 80, height: 14)
                hoja.addSublayer(t)
            }
            layer?.addSublayer(hoja)
            return hoja
        }
    }
}
