import AppKit
import GubiaCore

/// Menús, diálogos, tamaños de ventana y modo oscuro (con capturas para revisarlas).
extension EjecutorPruebas {
    func pruebasInterfaz() async {
        grupo = "Interfaz"

        await prueba("Menús con todas las opciones") {
            let titulos = Self.titulos(NSApp.mainMenu)
            let necesarios = ["Nuevo proyecto", "Nueva carpeta", "Añadir imagen…", "Imprimir…", "Exportar PDF…",
                              "Deshacer", "Rehacer", "Volver a una versión anterior…", "Tamaño real", "Ver las hojas enteras", "Herramientas"]
            let faltan = necesarios.filter { !titulos.contains($0) }
            try comprobar(faltan.isEmpty, "Faltan en los menús: \(faltan)")
            return "\(titulos.count) opciones de menú"
        }

        await prueba("La barra lateral muestra carpetas y proyectos") {
            guard let lista = ventana?.contentView.flatMap({ Self.buscar(NSOutlineView.self, en: $0) }) else {
                throw Fallo("No se encuentra la lista de la barra lateral")
            }
            try comprobar(lista.numberOfRows >= app.arbol.count && lista.numberOfRows > 0,
                          "La lista tiene \(lista.numberOfRows) filas y debería tener al menos \(app.arbol.count)")
            return "\(lista.numberOfRows) filas visibles"
        }

        await prueba("Pantalla de imprimir") {
            app.mostrarImprimir = true
            let abierta = await esperarHasta(3) { ventana?.attachedSheet != nil }
            try comprobar(abierta, "No se abre el diálogo de imprimir")
            await esperar(0.6)
            if let hoja = ventana?.attachedSheet { capturarHoja(hoja, "03-imprimir") }
            app.mostrarImprimir = false
            _ = await esperarHasta(3) { ventana?.attachedSheet == nil }
            return ""
        }

        await prueba("Pantalla de versiones anteriores") {
            app.mostrarVersiones = true
            let abierta = await esperarHasta(3) { ventana?.attachedSheet != nil }
            try comprobar(abierta, "No se abre el diálogo de versiones")
            await esperar(0.6)
            if let hoja = ventana?.attachedSheet { capturarHoja(hoja, "04-versiones") }
            app.mostrarVersiones = false
            _ = await esperarHasta(3) { ventana?.attachedSheet == nil }
            return ""
        }

        await prueba("La ventana se adapta a todos los tamaños") {
            guard let v = ventana else { throw Fallo("Sin ventana") }
            v.setFrame(NSRect(x: 60, y: 60, width: 500, height: 400), display: true)
            await esperar(0.4)
            try comprobar(v.frame.width >= Medidas.anchoMinimo - 1 && v.frame.height >= Medidas.altoMinimo - 1,
                          "Se puede hacer más pequeña que el mínimo: \(v.frame.size)")
            var informe: [String] = []
            for (w, h) in [(Medidas.anchoMinimo, Medidas.altoMinimo), (1100, 720), (1440, 900), (1920, 1160)] {
                v.setFrame(NSRect(x: 40, y: 40, width: w, height: h), display: true)
                await esperar(0.5)
                let l = try lienzo()
                let visible = l.enclosingScrollView?.contentView.frame.size ?? .zero
                try comprobar(visible.width >= 300 && visible.height >= 300, "Lienzo demasiado pequeño a \(Int(w))×\(Int(h)): \(visible)")
                if let barra = v.toolbar {
                    let escondidos = barra.items.filter { item in
                        !(barra.visibleItems ?? []).contains(item) && ![.space, .flexibleSpace].contains(item.itemIdentifier)
                            && !item.itemIdentifier.rawValue.contains("Separator")
                    }
                    try comprobar(escondidos.isEmpty, "A \(Int(w))×\(Int(h)) se esconden botones: \(escondidos.map { $0.label.isEmpty ? $0.itemIdentifier.rawValue : $0.label })")
                }
                capturar("05-ventana-\(Int(w))x\(Int(h))")
                informe.append("\(Int(w))×\(Int(h)) → lienzo \(Int(visible.width))×\(Int(visible.height))")
            }
            v.setFrame(NSRect(x: 60, y: 60, width: 1440, height: 900), display: true)
            return informe.joined(separator: ", ")
        }

        await prueba("Modo oscuro") {
            NSApp.appearance = NSAppearance(named: .darkAqua)
            await esperar(0.6)
            capturar("06-modo-oscuro")
            NSApp.appearance = NSAppearance(named: .aqua)
            await esperar(0.3)
            capturar("07-modo-claro")
            return ""
        }
    }

    static func buscar<T: NSView>(_ tipo: T.Type, en vista: NSView) -> T? {
        if let v = vista as? T { return v }
        for sub in vista.subviews { if let v = buscar(tipo, en: sub) { return v } }
        return nil
    }

    private static func titulos(_ menu: NSMenu?) -> Set<String> {
        guard let menu else { return [] }
        return menu.items.reduce(into: Set<String>()) { r, item in
            r.insert(item.title)
            r.formUnion(titulos(item.submenu))
        }
    }

    private func capturarHoja(_ hoja: NSWindow, _ nombre: String) {
        guard let marco = hoja.contentView?.superview, let rep = marco.bitmapImageRepForCachingDisplay(in: marco.bounds) else { return }
        marco.cacheDisplay(in: marco.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: capturas.appendingPathComponent("\(nombre).png"))
    }
}
