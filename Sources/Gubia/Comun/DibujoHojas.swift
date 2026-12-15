import AppKit
import GubiaCore

/// Dibuja una hoja del proyecto en un contexto gráfico. Lo usan imprimir, exportar PDF y las
/// vistas previas (versiones, diálogo de imprimir). El lienzo NO lo usa: tiene sus propias capas
/// para poder mover cosas a 60 fps.
///
/// El contexto debe venir "volteado" (y hacia abajo), con 1 unidad = 1 punto y el origen en la
/// esquina superior izquierda de la hoja.
enum DibujoHojas {
    struct Opciones {
        var blancoYNegro = false
        var marcasUnion = false
        var medidas = true
    }

    static func dibujar(_ proyecto: Proyecto, hoja: CGRect, en ctx: CGContext,
                        imagen: (ObjetoImagen) -> CGImage?, opciones: Opciones = Opciones()) {
        let tamano = Unidades.pt(hoja).size
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: CGRect(origin: .zero, size: tamano))
        ctx.setFillColor(.white)
        ctx.fill(CGRect(origin: .zero, size: tamano))
        // Todo se dibuja en coordenadas del proyecto (pt) desplazadas al origen de la hoja.
        ctx.translateBy(x: -Unidades.pt(hoja.minX), y: -Unidades.pt(hoja.minY))

        let anterior = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        defer { NSGraphicsContext.current = anterior }

        for objeto in proyecto.objetos where objeto.marco.intersects(hoja) || objeto.medida != nil {
            switch objeto {
            case .imagen(let o):
                guard let cg = imagen(o) else { continue }
                let r = Unidades.pt(o.marco)
                ctx.saveGState()
                ctx.translateBy(x: r.minX, y: r.maxY)
                ctx.scaleBy(x: 1, y: -1)
                ctx.interpolationQuality = .high
                ctx.draw(cg, in: CGRect(origin: .zero, size: r.size))
                ctx.restoreGState()
            case .texto(let o):
                Self.textoAtribuido(o).draw(with: Unidades.pt(o.marco), options: [.usesLineFragmentOrigin, .usesFontLeading])
            case .medida(let o) where opciones.medidas:
                dibujarMedida(o, en: ctx)
            default:
                break
            }
        }

        if opciones.marcasUnion { dibujarMarcasUnion(proyecto.hojas, hoja: hoja, en: ctx) }

        if opciones.blancoYNegro {
            // Quita el color de todo lo dibujado (imágenes, texto y medidas).
            ctx.setBlendMode(.saturation)
            ctx.setFillColor(CGColor(gray: 0.5, alpha: 1))
            ctx.fill(Unidades.pt(hoja))
        }
    }

    /// Imagen pequeña de una hoja (vistas previas).
    static func vistaPrevia(_ proyecto: Proyecto, hoja: CGRect, anchoPx: CGFloat,
                            imagen: (ObjetoImagen) -> CGImage?, opciones: Opciones = Opciones()) -> NSImage {
        let tamano = Unidades.pt(hoja).size
        let escala = anchoPx / tamano.width
        let px = CGSize(width: anchoPx.rounded(), height: (tamano.height * escala).rounded())
        guard let ctx = CGContext(data: nil, width: Int(px.width), height: Int(px.height), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return NSImage() }
        ctx.translateBy(x: 0, y: px.height)
        ctx.scaleBy(x: escala, y: -escala)
        dibujar(proyecto, hoja: hoja, en: ctx, imagen: imagen, opciones: opciones)
        guard let cg = ctx.makeImage() else { return NSImage() }
        return NSImage(cgImage: cg, size: NSSize(width: px.width / 2, height: px.height / 2))
    }

    static func textoAtribuido(_ o: ObjetoTexto, color: NSColor = .black) -> NSAttributedString {
        NSAttributedString(string: o.texto, attributes: atributos(o, color: color))
    }

    static func atributos(_ o: ObjetoTexto, color: NSColor = .black) -> [NSAttributedString.Key: Any] {
        let parrafo = NSMutableParagraphStyle()
        parrafo.alignment = switch o.alineacion {
        case .izquierda: .left
        case .centro: .center
        case .derecha: .right
        }
        let fuente = NSFont(name: o.fuente, size: o.tamano) ?? NSFont(name: o.familia, size: o.tamano) ?? .systemFont(ofSize: o.tamano)
        return [.font: fuente, .paragraphStyle: parrafo, .foregroundColor: color]
    }

    static let colorMedida = NSColor(srgbRed: 0.76, green: 0.25, blue: 0.05, alpha: 1)

    private static func dibujarMedida(_ m: ObjetoMedida, en ctx: CGContext) {
        let a = Unidades.pt(m.inicio), b = Unidades.pt(m.fin)
        ctx.saveGState()
        ctx.setStrokeColor(colorMedida.cgColor)
        ctx.setLineWidth(1)
        ctx.setLineDash(phase: 0, lengths: [4, 3])
        ctx.strokeLineSegments(between: [a, b])
        ctx.setLineDash(phase: 0, lengths: [])
        ctx.setFillColor(colorMedida.cgColor)
        for p in [a, b] { ctx.fillEllipse(in: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)) }
        let texto = NSAttributedString(string: m.texto, attributes: [
            .font: NSFont.systemFont(ofSize: 9, weight: .bold), .foregroundColor: NSColor.white
        ])
        let t = texto.size()
        let medio = Unidades.pt(m.puntoMedio)
        let caja = CGRect(x: medio.x - t.width / 2 - 5, y: medio.y - t.height / 2 - 2, width: t.width + 10, height: t.height + 4)
        ctx.addPath(CGPath(roundedRect: caja, cornerWidth: caja.height / 2, cornerHeight: caja.height / 2, transform: nil))
        ctx.fillPath()
        texto.draw(at: CGPoint(x: caja.minX + 5, y: caja.minY + 2))
        ctx.restoreGState()
    }

    /// Pequeñas marcas en los bordes que se tocan con otra hoja, para pegarlas con celo.
    private static func dibujarMarcasUnion(_ d: DisposicionHojas, hoja: CGRect, en ctx: CGContext) {
        guard d.numeroDeHojas > 1 else { return }
        let r = Unidades.pt(hoja), largo = Unidades.pt(8), total = d.limites
        ctx.saveGState()
        ctx.setStrokeColor(NSColor.gray.cgColor)
        ctx.setLineWidth(0.6)
        var lineas: [CGPoint] = []
        if hoja.minX > total.minX { lineas += [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.minX + largo, y: r.minY),
                                               CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX + largo, y: r.maxY)] }
        if hoja.maxX < total.maxX { lineas += [CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX - largo, y: r.minY),
                                               CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.maxX - largo, y: r.maxY)] }
        if hoja.minY > total.minY { lineas += [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.minX, y: r.minY + largo),
                                               CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.minY + largo)] }
        if hoja.maxY < total.maxY { lineas += [CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY - largo),
                                               CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY - largo)] }
        ctx.strokeLineSegments(between: lineas)
        ctx.restoreGState()
    }
}
