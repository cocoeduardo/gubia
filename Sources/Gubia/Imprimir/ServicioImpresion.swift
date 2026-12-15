import AppKit
import GubiaCore

/// Imprimir y exportar a PDF. Siempre a tamaño real (100 %): lo que mide en pantalla mide en papel.
@MainActor
enum ServicioImpresion {
    struct Opciones: Equatable {
        var impresora: String?
        var copias = 1
        var blancoYNegro = false
        var marcasUnion = true
    }

    /// Zona que no imprime una impresora doméstica (mm por lado). 3 mm es lo de la Epson ET-2550
    /// según sus especificaciones; si el driver de la impresora dice otra cosa, se usa la del driver.
    static var margenImpresora: CGFloat = {
        let info = NSPrintInfo.shared
        let papel = info.paperSize, util = info.imageablePageBounds
        guard papel.width > 0, util.width > 0, util.width < papel.width else { return 3 }
        let margenes = [util.minX, util.minY, papel.width - util.maxX, papel.height - util.maxY].map { Unidades.mm($0) }
        let mayor = margenes.max() ?? 3
        return (1...10).contains(mayor) ? mayor : 3
    }()

    static var impresoras: [String] { NSPrinter.printerNames }
    static var impresoraPorDefecto: String? { NSPrintInfo.defaultPrinter?.name ?? impresoras.first }

    /// Prepara la impresión. Con `pdf` se guarda en un archivo en vez de mandarla a la impresora (pruebas).
    static func operacion(_ doc: ControladorDocumento, opciones: Opciones, pdf: URL? = nil) -> NSPrintOperation {
        let p = doc.proyecto
        let info = NSPrintInfo()
        let hoja = Unidades.pt(p.hojas.tamanoHoja)
        info.paperSize = hoja
        info.orientation = p.hojas.orientacion == .vertical ? .portrait : .landscape
        info.paperSize = hoja   // tras cambiar la orientación
        info.topMargin = 0; info.bottomMargin = 0; info.leftMargin = 0; info.rightMargin = 0
        info.horizontalPagination = .clip
        info.verticalPagination = .clip
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.scalingFactor = 1
        info.dictionary()[NSPrintInfo.AttributeKey.copies] = opciones.copias
        if let nombre = opciones.impresora, let impresora = NSPrinter(name: nombre) { info.printer = impresora }
        if opciones.blancoYNegro {
            info.printSettings["ColorModel"] = "Gray"
            info.printSettings["com_apple_print_PrintSettings_PMColorMode"] = 2
        }
        if let pdf {
            info.jobDisposition = .save
            info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = pdf
        }

        let vista = VistaImpresion(proyecto: p, opciones: opciones, imagen: { doc.imagenParaImprimir($0) })
        let op = NSPrintOperation(view: vista, printInfo: info)
        op.showsPrintPanel = false
        op.showsProgressPanel = pdf == nil
        op.jobTitle = doc.nombre
        return op
    }

    static func imprimir(_ doc: ControladorDocumento, opciones: Opciones) {
        _ = operacion(doc, opciones: opciones).run()
    }

    /// Exportar un PDF con todas las hojas (vectorial: el texto se mantiene nítido).
    static func exportarPDF(_ doc: ControladorDocumento, a url: URL, opciones: Opciones = Opciones()) throws {
        let p = doc.proyecto
        var caja = CGRect(origin: .zero, size: Unidades.pt(p.hojas.tamanoHoja))
        guard let ctx = CGContext(url as CFURL, mediaBox: &caja, [kCGPDFContextTitle: doc.nombre] as CFDictionary) else {
            throw CocoaError(.fileWriteUnknown)
        }
        for hoja in p.hojas.rectangulosHojas {
            ctx.beginPDFPage(nil)
            ctx.translateBy(x: 0, y: caja.height)
            ctx.scaleBy(x: 1, y: -1)
            DibujoHojas.dibujar(p, hoja: hoja, en: ctx, imagen: { doc.imagenParaImprimir($0) },
                                opciones: .init(blancoYNegro: opciones.blancoYNegro, marcasUnion: opciones.marcasUnion))
            ctx.endPDFPage()
        }
        ctx.closePDF()
    }

    static func pedirYExportarPDF(_ doc: ControladorDocumento) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = doc.nombre + ".pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try exportarPDF(doc, a: url) } catch { NSAlert(error: error).runModal() }
    }
}

/// Vista que el sistema de impresión pagina: una página por hoja A4.
private final class VistaImpresion: NSView {
    let proyecto: Proyecto
    let opciones: ServicioImpresion.Opciones
    let imagen: (ObjetoImagen) -> CGImage?
    let tamanoPagina: CGSize

    init(proyecto: Proyecto, opciones: ServicioImpresion.Opciones, imagen: @escaping (ObjetoImagen) -> CGImage?) {
        self.proyecto = proyecto
        self.opciones = opciones
        self.imagen = imagen
        tamanoPagina = Unidades.pt(proyecto.hojas.tamanoHoja)
        super.init(frame: CGRect(x: 0, y: 0, width: tamanoPagina.width, height: tamanoPagina.height * CGFloat(proyecto.hojas.numeroDeHojas)))
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        range.pointee = NSRange(location: 1, length: proyecto.hojas.numeroDeHojas)
        return true
    }
    override func rectForPage(_ page: Int) -> NSRect {
        CGRect(x: 0, y: tamanoPagina.height * CGFloat(page - 1), width: tamanoPagina.width, height: tamanoPagina.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        for (i, hoja) in proyecto.hojas.rectangulosHojas.enumerated() {
            let pagina = rectForPage(i + 1)
            guard pagina.intersects(dirtyRect) else { continue }
            ctx.saveGState()
            ctx.translateBy(x: 0, y: pagina.minY)
            DibujoHojas.dibujar(proyecto, hoja: hoja, en: ctx, imagen: imagen,
                                opciones: .init(blancoYNegro: opciones.blancoYNegro, marcasUnion: opciones.marcasUnion))
            ctx.restoreGState()
        }
    }
}
