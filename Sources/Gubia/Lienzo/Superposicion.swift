import AppKit
import GubiaCore

/// Capa de encima de todo: guías (azul), líneas del imán (rosa), selección con tiradores y
/// formas provisionales (caja de texto que se está dibujando, medida en curso, zoom).
/// Grosores y tamaños se dividen por el zoom para verse siempre igual en pantalla.
final class Superposicion: VistaSinClics {
    static let colorGuia = NSColor(srgbRed: 0, green: 0.59, blue: 0.71, alpha: 1)
    static let colorIman = NSColor(srgbRed: 0.88, green: 0.13, blue: 0.54, alpha: 1)
    static let tamanoTirador: CGFloat = 9

    private let guias = CAShapeLayer()
    private let iman = CAShapeLayer()
    private let etiquetasIman = CALayer()
    private let contornos = CAShapeLayer()
    private let tiradores = CAShapeLayer()
    private let chip = CATextLayer()
    private let fondoChip = CALayer()
    private let provisional = CAShapeLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        guias.strokeColor = Self.colorGuia.cgColor
        iman.strokeColor = Self.colorIman.cgColor
        contornos.strokeColor = NSColor.controlAccentColor.cgColor
        tiradores.strokeColor = NSColor.controlAccentColor.cgColor
        tiradores.fillColor = .white
        provisional.strokeColor = NSColor.controlAccentColor.cgColor
        provisional.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.06).cgColor
        for c in [guias, iman, contornos, provisional] { c.fillColor = c === provisional ? c.fillColor : nil }
        fondoChip.backgroundColor = NSColor.controlAccentColor.cgColor
        chip.foregroundColor = .white
        chip.alignmentMode = .center
        chip.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        for c in [guias, iman, etiquetasIman, contornos, tiradores, fondoChip, chip, provisional] { layer?.addSublayer(c) }
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Guías y selección

    func actualizar(lienzo: VistaLienzo, guias lista: [Guia], seleccion: [(Objeto, CGRect)], editando: Bool) {
        let s = 1 / lienzo.escala
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let caminoGuias = CGMutablePath()
        for g in lista { añadirLinea(caminoGuias, eje: g.eje == .vertical ? .vertical : .horizontal, posicion: g.posicion, lienzo: lienzo) }
        guias.path = caminoGuias
        guias.lineWidth = s

        let caminoContornos = CGMutablePath(), caminoTiradores = CGMutablePath()
        let t = Self.tamanoTirador * s
        for (objeto, marco) in seleccion {
            if case .medida(let m) = objeto {
                for p in [m.inicio, m.fin].map(lienzo.vista) { caminoTiradores.addRect(CGRect(x: p.x - t / 2, y: p.y - t / 2, width: t, height: t)) }
                continue
            }
            let r = lienzo.vista(marco)
            caminoContornos.addRect(r)
            if seleccion.count == 1 && !editando {
                for p in Self.esquinas(r) { caminoTiradores.addRect(CGRect(x: p.x - t / 2, y: p.y - t / 2, width: t, height: t)) }
            }
        }
        contornos.path = caminoContornos
        contornos.lineWidth = 1.5 * s
        tiradores.path = caminoTiradores
        tiradores.lineWidth = 1.5 * s

        // Chip con el tamaño debajo de la selección.
        if seleccion.count == 1, let (objeto, marco) = seleccion.first, objeto.medida == nil, !editando {
            let texto = "\(Unidades.numeroCM(marco.width)) × \(Unidades.textoCM(marco.height))"
            mostrarChip(texto, bajo: lienzo.vista(marco), escala: s, lienzo: lienzo)
        } else {
            fondoChip.isHidden = true
            chip.isHidden = true
        }
    }

    private func mostrarChip(_ texto: String, bajo r: CGRect, escala s: CGFloat, lienzo: VistaLienzo) {
        fondoChip.isHidden = false
        chip.isHidden = false
        chip.string = texto
        chip.fontSize = 11 * s
        chip.contentsScale = (window?.backingScaleFactor ?? 2) * lienzo.escala
        let ancho = (CGFloat(texto.count) * 6.6 + 16) * s, alto = 20 * s
        fondoChip.frame = CGRect(x: r.midX - ancho / 2, y: r.maxY + 8 * s, width: ancho, height: alto)
        fondoChip.cornerRadius = 6 * s
        chip.frame = fondoChip.frame.insetBy(dx: 0, dy: 3 * s)
    }

    static func esquinas(_ r: CGRect) -> [CGPoint] {
        [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY)]
    }

    // MARK: Imán

    func mostrarIman(_ lineas: [LineaIman], lienzo: VistaLienzo) {
        let s = 1 / lienzo.escala
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let camino = CGMutablePath()
        etiquetasIman.sublayers?.forEach { $0.removeFromSuperlayer() }
        for l in lineas {
            añadirLinea(camino, eje: l.eje, posicion: l.posicion, lienzo: lienzo)
            guard let texto = l.etiqueta else { continue }
            let p = lienzo.vista(l.eje == .vertical ? CGPoint(x: l.posicion, y: 0) : CGPoint(x: 0, y: l.posicion))
            let etiqueta = CATextLayer()
            etiqueta.string = texto
            etiqueta.fontSize = 10 * s
            etiqueta.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
            etiqueta.foregroundColor = .white
            etiqueta.backgroundColor = Self.colorIman.cgColor
            etiqueta.cornerRadius = 4 * s
            etiqueta.alignmentMode = .center
            etiqueta.contentsScale = (window?.backingScaleFactor ?? 2) * lienzo.escala
            let ancho = (CGFloat(texto.count) * 6 + 14) * s
            etiqueta.frame = l.eje == .vertical
                ? CGRect(x: p.x + 4 * s, y: p.y + 6 * s, width: ancho, height: 16 * s)
                : CGRect(x: p.x + 6 * s, y: p.y - 20 * s, width: ancho, height: 16 * s)
            etiquetasIman.addSublayer(etiqueta)
        }
        iman.path = camino
        iman.lineWidth = s
    }

    // MARK: Formas provisionales

    func mostrarRectangulo(_ r: CGRect?, lienzo: VistaLienzo) {
        sinAnimacion {
            provisional.path = r.map { CGPath(rect: $0, transform: nil) }
            provisional.lineWidth = 1 / lienzo.escala
            provisional.lineDashPattern = [4, 3].map { NSNumber(value: Double($0 / lienzo.escala)) }
        }
    }

    func mostrarLinea(_ a: CGPoint, _ b: CGPoint, lienzo: VistaLienzo) {
        sinAnimacion {
            let c = CGMutablePath(); c.move(to: a); c.addLine(to: b)
            provisional.path = c
            provisional.lineWidth = 2 / lienzo.escala
            provisional.lineDashPattern = [6, 4].map { NSNumber(value: Double($0 / lienzo.escala)) }
        }
    }

    func mostrarGuiaProvisional(_ eje: LineaIman.Eje, _ posicion: CGFloat?, lienzo: VistaLienzo) {
        sinAnimacion {
            guard let posicion else { provisional.path = nil; return }
            let c = CGMutablePath()
            añadirLinea(c, eje: eje, posicion: posicion, lienzo: lienzo)
            provisional.path = c
            provisional.lineWidth = 1 / lienzo.escala
            provisional.lineDashPattern = nil
        }
    }

    func limpiarProvisional() {
        sinAnimacion {
            provisional.path = nil
            iman.path = nil
            etiquetasIman.sublayers?.forEach { $0.removeFromSuperlayer() }
        }
    }

    // MARK: Utilidades

    private func añadirLinea(_ camino: CGMutablePath, eje: LineaIman.Eje, posicion: CGFloat, lienzo: VistaLienzo) {
        let b = bounds
        switch eje {
        case .vertical:
            let x = lienzo.vista(CGPoint(x: posicion, y: 0)).x
            camino.move(to: CGPoint(x: x, y: b.minY)); camino.addLine(to: CGPoint(x: x, y: b.maxY))
        case .horizontal:
            let y = lienzo.vista(CGPoint(x: 0, y: posicion)).y
            camino.move(to: CGPoint(x: b.minX, y: y)); camino.addLine(to: CGPoint(x: b.maxX, y: y))
        }
    }

    private func sinAnimacion(_ cambio: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cambio()
        CATransaction.commit()
    }
}
