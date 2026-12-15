import AppKit
import GubiaCore
import PDFKit

/// Imprimir (a un PDF en vez de a la impresora) y exportar PDF.
extension EjecutorPruebas {
    func pruebasImpresion() async {
        grupo = "Imprimir y exportar"

        await prueba("Imprimir: una página por hoja, a tamaño real") {
            let doc = try documento()
            let pdf = carpeta.appendingPathComponent("impresion.pdf")
            let op = ServicioImpresion.operacion(doc, opciones: .init(copias: 2, blancoYNegro: false), pdf: pdf)
            try comprobar(op.run(), "La impresión falló")
            guard let leido = PDFDocument(url: pdf) else { throw Fallo("No se generó la impresión") }
            try comprobar(leido.pageCount == doc.proyecto.hojas.numeroDeHojas, "Páginas: \(leido.pageCount)")
            let caja = leido.page(at: 0)!.bounds(for: .mediaBox)
            try comprobar(abs(caja.width - 595.3) < 1 && abs(caja.height - 841.9) < 1, "La página no es A4: \(caja.size)")
            return "\(leido.pageCount) páginas A4"
        }

        await prueba("Blanco y negro quita todo el color") {
            let doc = try documento()
            let p = doc.proyecto
            let img = DibujoHojas.vistaPrevia(p, hoja: p.hojas.rectangulosHojas[0], anchoPx: 200,
                                              imagen: { doc.imagenPequena($0) }, opciones: .init(blancoYNegro: true))
            guard let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { throw Fallo("Sin vista previa") }
            let rep = NSBitmapImageRep(cgImage: cg)
            var maxDiferencia: CGFloat = 0
            for x in stride(from: 0, to: rep.pixelsWide, by: 7) {
                for y in stride(from: 0, to: rep.pixelsHigh, by: 7) {
                    guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    maxDiferencia = max(maxDiferencia, max(c.redComponent, c.greenComponent, c.blueComponent) - min(c.redComponent, c.greenComponent, c.blueComponent))
                }
            }
            try comprobar(maxDiferencia < 0.03, "Queda color (diferencia \(maxDiferencia))")
            return ""
        }

        await prueba("Exportar PDF") {
            let doc = try documento()
            let id = doc.anadirTexto(en: CGRect(x: 20, y: 20, width: 150, height: 30))
            doc.escribir("Dedicatoria", en: id)
            let url = carpeta.appendingPathComponent("exportado.pdf")
            try ServicioImpresion.exportarPDF(doc, a: url)
            guard let leido = PDFDocument(url: url) else { throw Fallo("No se generó el PDF") }
            try comprobar(leido.pageCount == doc.proyecto.hojas.numeroDeHojas, "Páginas: \(leido.pageCount)")
            try comprobar(leido.string?.contains("Dedicatoria") == true, "El texto no está en el PDF como texto")
            return ""
        }
    }
}
