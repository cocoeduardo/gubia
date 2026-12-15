import AppKit
import GubiaCore
import QuartzCore

/// Fluidez (fotogramas por segundo) y memoria.
extension EjecutorPruebas {
    func pruebasRendimiento() async {
        grupo = "Fluidez y memoria"
        let medidor = MedidorFotogramas()

        await prueba("Mover una imagen por el lienzo va fluido") {
            let doc = try documento(), l = try lienzo()
            l.ajustarAVentana()
            guard let img = doc.proyecto.objetos.first(where: { $0.imagen != nil }) else { throw Fallo("No hay imagen") }
            let r = await medidor.medir(en: l, fotogramas: 120) { i in
                var copia = img
                copia.desplazar(CGVector(dx: sin(Double(i) / 10) * 40, dy: cos(Double(i) / 10) * 30))
                l.vistasObjetos[img.id]?.mostrarProvisional(copia, lienzo: l)
                l.superposicion.mostrarIman([LineaIman(eje: .vertical, posicion: copia.marco.midX, etiqueta: "Centro de la hoja")], lienzo: l)
            }
            l.superposicion.limpiarProvisional()
            l.sincronizar()
            try comprobar(r.fps >= 55 && r.porcentajeLentos < 5, r.texto)
            return r.texto
        }

        await prueba("El zoom deslizante va fluido") {
            let l = try lienzo()
            guard let clip = l.enclosingScrollView?.contentView else { throw Fallo("Sin vista") }
            let ancla = CGPoint(x: clip.bounds.midX, y: clip.bounds.midY)
            let enPantalla = CGPoint(x: clip.frame.width / 2, y: clip.frame.height / 2)
            let base = l.escala
            let r = await medidor.medir(en: l, fotogramas: 120) { i in
                l.zoom(a: base * exp(sin(Double(i) / 15) * 1.2), ancla: ancla, enPantalla: enPantalla)
            }
            l.zoomCambiado()
            try comprobar(r.fps >= 55 && r.porcentajeLentos < 5, r.texto)
            return r.texto
        }

        await prueba("Escribir no se retrasa") {
            let doc = try documento(), l = try lienzo()
            let id = doc.anadirTexto(en: CGRect(x: 30, y: 30, width: 150, height: 40))
            l.editarTexto(id)
            guard let editor = l.editor else { throw Fallo("Sin editor") }
            var peor = 0.0, total = 0.0
            for c in "Con cariño para Lucía y Pablo en su boda" {
                let t0 = CACurrentMediaTime()
                editor.insertText(String(c), replacementRange: editor.selectedRange())
                l.displayIfNeeded()
                let t = (CACurrentMediaTime() - t0) * 1000
                peor = max(peor, t); total += t
            }
            l.terminarEdicionTexto()
            let media = total / 40
            try comprobar(peor < 16, String(format: "Una tecla tardó %.1f ms (más de un fotograma)", peor))
            return String(format: "%.1f ms por tecla de media, peor %.1f ms", media, peor)
        }

        await prueba("Cambiar de tipografía es instantáneo") {
            let doc = try documento(), l = try lienzo()
            guard let t = doc.proyecto.objetos.compactMap(\.texto).first else { throw Fallo("No hay texto") }
            doc.seleccionar([t.id])
            var peor = 0.0
            for familia in Tipografias.familias.prefix(40) {
                let estilo = Tipografias.estiloNormal(de: familia)?.postscript ?? familia
                let t0 = CACurrentMediaTime()
                doc.cambiarTexto(agrupar: "fuente") { $0.familia = familia; $0.fuente = estilo }
                l.displayIfNeeded()
                peor = max(peor, (CACurrentMediaTime() - t0) * 1000)
            }
            try comprobar(peor < 33, String(format: "Un cambio tardó %.1f ms", peor))
            return String(format: "peor cambio %.1f ms", peor)
        }

        await prueba("La memoria se libera al cambiar de proyecto") {
            guard let b = app.biblioteca else { throw Fallo("Sin biblioteca") }
            let carpetaMemoria = try b.crearCarpeta("Memoria")
            var urls: [URL] = []
            for i in 0..<6 {
                let url = try b.crearProyecto("Grande \(i)", en: carpetaMemoria)
                urls.append(url)
                app.abrir(url)
                for j in 0..<2 {
                    await app.importar([Self.imagenDePrueba(ancho: 4000, alto: 3000, tono: CGFloat(i * 2 + j) / 12)])
                }
            }
            app.recargar()
            app.cerrarDocumento()
            await esperar(1)
            let inicial = Self.memoriaMB()
            // Abrir cada proyecto, esperar a que se pinten sus imágenes y medir.
            var medidas: [Double] = []
            for url in urls {
                app.abrir(url)
                _ = await esperarHasta(3) { app.documento?.lienzo != nil }
                await esperar(0.6)
                medidas.append(Self.memoriaMB())
            }
            let primera = medidas.first ?? 0, ultima = medidas.last ?? 0
            app.cerrarDocumento()
            await esperar(1)
            let cerrado = Self.memoriaMB()
            let crecimiento = ultima - primera
            let texto = String(format: "antes %.0f MB · con el 1º %.0f MB · con el 6º %.0f MB · al cerrar %.0f MB", inicial, primera, ultima, cerrado)
            try comprobar(cerrado - inicial < 60, "No se libera la memoria al cerrar: \(texto)")
            try comprobar(crecimiento < 100, "La memoria crece al cambiar de proyecto (+\(Int(crecimiento)) MB): \(texto)")
            app.abrir(urls[0])
            return texto
        }

        await prueba("La caché de disco respeta el límite") {
            app.cambiarLimiteCache(gb: 0.5)
            await esperar(0.5)
            let usado = app.cacheDisco.tamanoActual()
            try comprobar(usado <= app.ajustes.limiteCacheBytes, "La caché ocupa \(usado) bytes")
            return ByteCountFormatter.string(fromByteCount: usado, countStyle: .file) + " de 512 MB"
        }
    }
}
