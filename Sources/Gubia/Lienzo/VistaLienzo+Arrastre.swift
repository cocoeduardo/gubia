import AppKit
import GubiaCore

extension VistaLienzo {
    // MARK: Soltar imágenes (desde el Finder, Safari, Chrome…)

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        LectorImagenes.contieneImagen(sender.draggingPasteboard) ? .copy : []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        LectorImagenes.contieneImagen(sender.draggingPasteboard) ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let punto = modelo(convert(sender.draggingLocation, from: nil))
        let pb = sender.draggingPasteboard
        Task { [weak self] in
            let datos = await LectorImagenes.leer(pb)
            await self?.app?.importar(datos, centro: punto)
        }
        return true
    }

    // MARK: Sacar guías de las reglas

    /// Pinchar en una regla y arrastrar hacia el lienzo crea una guía (regla de arriba → horizontal).
    override func rulerView(_ ruler: NSRulerView, handleMouseDownWith event: NSEvent) {
        guard let doc = documento, let window else { return }
        let eje: Guia.Eje = ruler.orientation == .horizontalRuler ? .horizontal : .vertical
        var posicion: CGFloat?
        window.trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: NSEvent.foreverDuration, mode: .eventTracking) { ev, parar in
            guard let ev else { parar.pointee = true; return }
            let pv = self.convert(ev.locationInWindow, from: nil)
            let p = self.modelo(pv)
            posicion = self.visibleRect.contains(pv) ? (eje == .horizontal ? p.y : p.x) : nil
            self.superposicion.mostrarGuiaProvisional(eje == .horizontal ? .horizontal : .vertical, posicion, lienzo: self)
            if ev.type == .leftMouseUp { parar.pointee = true }
        }
        superposicion.limpiarProvisional()
        if let posicion {
            if app?.mostrarGuias == false { app?.mostrarGuias = true }
            doc.anadirGuia(eje, en: (posicion * 10).rounded() / 10)
        }
    }
}
