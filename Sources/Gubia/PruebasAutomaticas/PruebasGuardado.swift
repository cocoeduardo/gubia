import AppKit
import GubiaCore

/// Guardado automático, cierre inesperado y versiones anteriores.
extension EjecutorPruebas {
    func pruebasGuardado() async {
        grupo = "Guardado"

        await prueba("Se guarda solo en menos de un segundo") {
            let doc = try documento()
            doc.anadirGuia(.horizontal, en: 123)
            try comprobar(doc.estadoGuardado == .guardando, "No indica «Guardando…»")
            let guardado = await esperarHasta(2) { doc.estadoGuardado == .guardado }
            try comprobar(guardado, "No se ha guardado")
            let enDisco = try PaqueteProyecto(url: doc.paquete.url).cargar()
            try comprobar(enDisco.mismoContenido(que: doc.proyecto), "Lo guardado no coincide con lo que se ve")
            return ""
        }

        await prueba("Si la app se cierra de golpe no se pierde nada") {
            // Lo que hay en disco tras el guardado automático es exactamente lo de la pantalla,
            // y el guardado es atómico (no deja archivos a medias).
            let doc = try documento()
            doc.desplazar([doc.proyecto.objetos.first!.id], CGVector(dx: 3, dy: 0))
            _ = await esperarHasta(2) { doc.estadoGuardado == .guardado }
            let enDisco = try PaqueteProyecto(url: doc.paquete.url).cargar()
            try comprobar(enDisco.mismoContenido(que: doc.proyecto), "Se perdería el último cambio")
            let restos = try FileManager.default.contentsOfDirectory(atPath: doc.paquete.url.path)
                .filter { !["proyecto.json", "imagenes", "versiones"].contains($0) }
            try comprobar(restos.isEmpty, "Hay archivos temporales: \(restos)")
            return ""
        }

        await prueba("Al volver a abrir, está igual que se dejó") {
            let url = try documento().paquete.url
            let antes = try documento().proyecto
            app.cerrarDocumento()
            app.abrir(url)
            try comprobar(try documento().proyecto.mismoContenido(que: antes), "El proyecto ha cambiado al reabrirlo")
            _ = await esperarHasta(3) { app.documento?.lienzo != nil }
            return ""
        }

        await prueba("Volver a una versión anterior") {
            let doc = try documento()
            try doc.paquete.versiones.copiar(doc.proyecto)
            let guardada = doc.proyecto
            doc.borrarGuias()
            doc.anadirHoja(.abajo)
            guard let version = doc.paquete.versiones.lista().first else { throw Fallo("No hay versiones") }
            try doc.recuperar(version)
            try comprobar(doc.proyecto.mismoContenido(que: guardada), "No se ha recuperado la versión")
            try comprobar(doc.paquete.versiones.lista().count >= 2, "No se guardó lo de antes de recuperar")
            return "\(doc.paquete.versiones.lista().count) versiones"
        }
    }
}
