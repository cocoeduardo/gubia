import AppKit
import GubiaCore

/// Primer arranque, carpetas, proyectos, arrastrar imágenes y reorganizar la barra lateral.
extension EjecutorPruebas {
    var raiz: URL { carpeta.appendingPathComponent("Mis tallas", isDirectory: true) }

    func pruebasBibliotecaYArchivos() async {
        grupo = "Biblioteca y archivos"

        await prueba("Primer arranque pide la carpeta") {
            try comprobar(app.necesitaBienvenida, "No aparece la pantalla de bienvenida")
            await esperar(0.4)
            capturar("01-bienvenida")
            return ""
        }

        await prueba("Elegir la carpeta de las tallas") {
            app.elegirBiblioteca(raiz)
            try comprobar(!app.necesitaBienvenida, "Sigue pidiendo carpeta")
            try comprobar(FileManager.default.fileExists(atPath: raiz.path), "No se ha creado la carpeta")
            return ""
        }

        await prueba("Crear carpeta y renombrarla") {
            app.nuevaCarpeta()
            guard let nueva = app.renombrando else { throw Fallo("No se pone a renombrar") }
            app.renombrar(nueva, a: "Pájaros")
            try comprobar(FileManager.default.fileExists(atPath: raiz.appendingPathComponent("Pájaros").path), "No existe la carpeta Pájaros")
            try comprobar(app.arbol.map(\.nombre) == ["Pájaros"], "La barra lateral muestra \(app.arbol.map(\.nombre))")
            return ""
        }

        await prueba("Crear proyecto dentro de la carpeta seleccionada") {
            app.seleccionLateral = raiz.appendingPathComponent("Pájaros")
            app.nuevoProyecto()
            let doc = try documento()
            try comprobar(doc.paquete.url.deletingLastPathComponent().lastPathComponent == "Pájaros", "Se creó en \(doc.paquete.url.path)")
            guard let url = app.renombrando else { throw Fallo("No se pone a escribir el nombre") }
            app.renombrar(url, a: "Mirlo")
            let nombre = try documento().nombre
            try comprobar(nombre == "Mirlo", "El proyecto abierto se llama \(nombre)")
            _ = await esperarHasta(3) { app.documento?.lienzo != nil }
            try comprobar(app.documento?.lienzo != nil, "El lienzo no aparece")
            return ""
        }

        await prueba("Arrastrar una imagen (archivo del Finder)") {
            let png = carpeta.appendingPathComponent("foto.png")
            try Self.imagenDePrueba(ancho: 3000, alto: 4000).write(to: png)
            let pb = NSPasteboard(name: NSPasteboard.Name("gubia-pruebas-\(UUID().uuidString)"))
            pb.clearContents()
            pb.writeObjects([png as NSURL])
            let datos = await LectorImagenes.leer(pb)
            try comprobar(datos.count == 1, "Se leyeron \(datos.count) imágenes")
            let doc = try documento()
            await app.importar(datos, centro: CGPoint(x: 105, y: 148))
            guard let img = doc.proyecto.objetos.first?.imagen else { throw Fallo("No se ha añadido la imagen") }
            try comprobar(abs(img.marco.width / img.marco.height - 0.75) < 0.001, "La imagen se ha deformado")
            try comprobar(doc.paquete.urlImagen(img.huella) != nil, "La imagen no se ha copiado dentro del proyecto")
            return "\(Unidades.textoCM(img.marco.width)) × \(Unidades.textoCM(img.marco.height))"
        }

        await prueba("Arrastrar una imagen desde el navegador (datos de imagen)") {
            let pb = NSPasteboard(name: NSPasteboard.Name("gubia-pruebas-\(UUID().uuidString)"))
            pb.clearContents()
            let tiff = NSImage(data: Self.imagenDePrueba(ancho: 200, alto: 100))!.tiffRepresentation!
            pb.setData(tiff, forType: .tiff)
            let datos = await LectorImagenes.leer(pb)
            try comprobar(datos.count == 1, "No se leyó la imagen del navegador")
            return ""
        }

        await prueba("Subir y bajar carpetas en la barra lateral") {
            app.seleccionLateral = nil
            app.nuevaCarpeta(); app.renombrar(app.renombrando!, a: "Encargos")
            app.seleccionLateral = raiz.appendingPathComponent("Encargos")
            app.nuevaCarpeta(); app.renombrar(app.renombrando!, a: "2026")
            let anio = raiz.appendingPathComponent("Encargos/2026")
            try comprobar(FileManager.default.fileExists(atPath: anio.path), "No se creó Encargos/2026")
            app.mover([anio], a: raiz)                                  // subir
            try comprobar(FileManager.default.fileExists(atPath: raiz.appendingPathComponent("2026").path), "No se subió")
            app.mover([raiz.appendingPathComponent("2026")], a: raiz.appendingPathComponent("Encargos"))   // bajar
            try comprobar(FileManager.default.fileExists(atPath: anio.path), "No se bajó")
            app.mover([raiz.appendingPathComponent("Encargos")], a: anio)   // dentro de sí misma: debe negarse
            try comprobar(app.mensajeError != nil, "Dejó meter una carpeta dentro de sí misma")
            app.mensajeError = nil
            return ""
        }

        await prueba("Arrastrar un proyecto abierto a otra carpeta") {
            app.seleccionLateral = nil
            app.nuevaCarpeta(); app.renombrar(app.renombrando!, a: "Dedicatorias")
            let mirlo = try documento().paquete.url
            let objetos = try documento().proyecto.objetos.count
            app.mover([mirlo], a: raiz.appendingPathComponent("Dedicatorias"))
            let doc = try documento()
            try comprobar(doc.paquete.url.path.hasSuffix("Dedicatorias/Mirlo.gubia"), "Está en \(doc.paquete.url.path)")
            try comprobar(doc.proyecto.objetos.count == objetos, "Se ha perdido contenido al mover")
            app.mover([doc.paquete.url], a: raiz.appendingPathComponent("Pájaros"))
            try comprobar(try documento().paquete.url.path.hasSuffix("Pájaros/Mirlo.gubia"), "No volvió a Pájaros")
            _ = await esperarHasta(3) { app.documento?.lienzo != nil }
            return ""
        }

        await prueba("Duplicar y mandar a la Papelera") {
            let mirlo = try documento().paquete.url
            app.duplicar(mirlo)
            let copia = mirlo.deletingLastPathComponent().appendingPathComponent("Mirlo copia.gubia")
            try comprobar(FileManager.default.fileExists(atPath: copia.path), "No se duplicó")
            app.aLaPapelera(copia)
            try comprobar(!FileManager.default.fileExists(atPath: copia.path), "No se borró")
            try comprobar(app.documento?.nombre == "Mirlo", "Se cerró el proyecto que no tocaba")
            return ""
        }
    }
}
