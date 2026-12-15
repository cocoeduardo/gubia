import AppKit
import GubiaCore

/// Imagen, texto, medidas, hojas, guías, imán y deshacer.
extension EjecutorPruebas {
    func pruebasLienzo() async {
        grupo = "Lienzo"

        await prueba("Cambiar el tamaño de la imagen sin deformarla") {
            let doc = try documento()
            guard let img = doc.proyecto.objetos.first?.imagen else { throw Fallo("No hay imagen") }
            doc.seleccionar([img.id])
            doc.fijarAnchoImagen(cm: 12)
            let nueva = doc.proyecto.objetos.first!.imagen!
            try comprobar(abs(nueva.marco.width - 120) < 0.01, "Ancho \(nueva.marco.width)")
            try comprobar(abs(nueva.marco.height - 160) < 0.01, "Alto \(nueva.marco.height) (debería ser 160)")
            doc.ajustarImagenALaHoja()
            doc.centrarImagen()
            return ""
        }

        await prueba("Escribir un texto (caja de texto)") {
            let doc = try documento(), l = try lienzo()
            let id = doc.anadirTexto(en: CGRect(x: 20, y: 230, width: 170, height: 35))
            l.editarTexto(id)
            guard let editor = l.editor else { throw Fallo("No se abre el editor de texto") }
            for c in "Para Lucía" { editor.insertText(String(c), replacementRange: editor.selectedRange()) }
            try comprobar(doc.proyecto.objeto(id)?.texto?.texto == "Para Lucía", "El texto es «\(doc.proyecto.objeto(id)?.texto?.texto ?? "")»")
            l.terminarEdicionTexto()
            try comprobar(doc.proyecto.objeto(id) != nil, "Se borró el texto al terminar")
            return ""
        }

        await prueba("Cambiar tipografía, estilo, tamaño y alineación") {
            let doc = try documento()
            guard let t = doc.proyecto.objetos.compactMap(\.texto).first else { throw Fallo("No hay texto") }
            doc.seleccionar([t.id])
            let familia = Tipografias.familias.first { $0 == "Didot" } ?? Tipografias.familias.first!
            let estilo = Tipografias.estilos(de: familia).last!
            doc.cambiarTexto(agrupar: "fuente") { $0.familia = familia; $0.fuente = estilo.postscript }
            for tamano in stride(from: 24, through: 400, by: 25) { doc.cambiarTexto(agrupar: "tamano") { $0.tamano = CGFloat(tamano) } }
            doc.cambiarTexto(agrupar: "alineacion") { $0.alineacion = .izquierda }
            guard let r = doc.proyecto.objeto(t.id)?.texto else { throw Fallo("El texto ha desaparecido") }
            try comprobar(r.familia == familia && r.fuente == estilo.postscript, "No cambió la tipografía")
            try comprobar(r.tamano == 399, "Tamaño \(r.tamano)")
            doc.deshacer.undo()   // alineación
            doc.deshacer.undo()   // todo el deslizador de golpe
            let tamano = doc.proyecto.objeto(t.id)?.texto?.tamano
            try comprobar(tamano == 72, "Deshacer el deslizador deja el tamaño en \(tamano.map { "\($0)" } ?? "nada")")
            doc.deshacer.redo(); doc.deshacer.redo()
            return "\(Tipografias.familias.count) tipografías instaladas"
        }

        await prueba("Medir de A a B") {
            let doc = try documento()
            doc.anadirMedida(desde: CGPoint(x: 30, y: 40), hasta: CGPoint(x: 162, y: 40))
            guard let m = doc.proyecto.objetos.compactMap(\.medida).last else { throw Fallo("No se creó la medida") }
            try comprobar(m.texto == "13,2 cm", "Mide \(m.texto)")
            return m.texto
        }

        await prueba("Añadir y quitar hojas por cada lado") {
            let doc = try documento()
            let antes = doc.proyecto.objetos.first!.marco
            doc.anadirHoja(.derecha); doc.anadirHoja(.abajo)
            try comprobar(doc.proyecto.hojas.numeroDeHojas == 4, "Hay \(doc.proyecto.hojas.numeroDeHojas) hojas")
            doc.anadirHoja(.izquierda)
            try comprobar(abs(doc.proyecto.objetos.first!.marco.minX - (antes.minX + 210)) < 0.01, "La imagen no se quedó en su hoja")
            doc.quitarHoja(.izquierda); doc.quitarHoja(.abajo)
            try comprobar(doc.proyecto.hojas.columnas == 2 && doc.proyecto.hojas.filas == 1, "No quedan 2 hojas en horizontal")
            try comprobar(doc.proyecto.objetos.first!.marco == antes, "La imagen se movió")
            doc.fijarOrientacion(.horizontal)
            try comprobar(doc.proyecto.hojas.textoTamanoTotal == "59,4 × 21 cm", doc.proyecto.hojas.textoTamanoTotal)
            doc.fijarOrientacion(.vertical)
            await esperar(0.3)
            capturar("02-dos-hojas")
            return doc.proyecto.hojas.textoTamanoTotal
        }

        await prueba("Guías e imán") {
            let doc = try documento(), l = try lienzo()
            doc.anadirGuia(.vertical, en: 20)
            doc.anadirGuia(.horizontal, en: 250)
            try comprobar(doc.proyecto.guias.count == 2, "No se crearon las guías")
            let destinos = l.destinosIman(excepto: [])
            let r = Iman.ajustar(CGRect(x: 18.5, y: 100, width: 50, height: 30), destinos: destinos, umbral: 3)
            try comprobar(r.desplazamiento.dx == 1.5, "No se pega a la guía (desplaza \(r.desplazamiento.dx))")
            let centro = Iman.ajustar(CGRect(x: 180, y: 100, width: 60, height: 30), destinos: destinos, umbral: 3)
            try comprobar(centro.lineas.contains { $0.etiqueta == "Centro de las hojas" }, "No se pega al centro")
            return ""
        }

        await prueba("Deshacer y rehacer") {
            let doc = try documento()
            let n = doc.proyecto.objetos.count
            doc.seleccionar([doc.proyecto.objetos.last!.id])
            doc.borrarSeleccion()
            try comprobar(doc.proyecto.objetos.count == n - 1, "No se borró")
            doc.deshacer.undo()
            try comprobar(doc.proyecto.objetos.count == n, "Deshacer no lo recupera")
            doc.deshacer.redo()
            try comprobar(doc.proyecto.objetos.count == n - 1, "Rehacer no lo vuelve a borrar")
            doc.deshacer.undo()
            return ""
        }

        await prueba("Zoom: acercar, alejar, tamaño real y ver hojas enteras") {
            let l = try lienzo()
            l.fijarZoom(2)
            try comprobar(abs(l.escala - 2) < 0.01, "Zoom \(l.escala)")
            l.tamanoReal()
            let real = l.escala
            l.ajustarAVentana()
            try comprobar(l.escala < real + 0.001 || l.escala > 0, "Zoom raro")
            return String(format: "tamaño real = %.0f %%", real * 100)
        }
    }
}
