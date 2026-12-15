import AppKit
import GubiaCore

extension VistaLienzo {
    override func keyDown(with e: NSEvent) {
        guard let doc = documento else { return super.keyDown(with: e) }

        // Barra espaciadora: mano para desplazar (mientras esté pulsada).
        if e.keyCode == 49 {
            if !espacioPulsado { espacioPulsado = true; window?.invalidateCursorRects(for: self); NSCursor.openHand.set() }
            return
        }
        if e.keyCode == 53 { doc.seleccionar([]); return }   // Esc

        let paso: CGFloat = e.modifierFlags.contains(.shift) ? 10 : 1
        switch e.specialKey {
        case .delete?, .deleteForward?, .backspace?:
            doc.borrarSeleccion(); return
        case .leftArrow?: doc.desplazar(doc.seleccion, CGVector(dx: -paso, dy: 0), nombre: "Mover con flechas"); return
        case .rightArrow?: doc.desplazar(doc.seleccion, CGVector(dx: paso, dy: 0), nombre: "Mover con flechas"); return
        case .upArrow?: doc.desplazar(doc.seleccion, CGVector(dx: 0, dy: -paso), nombre: "Mover con flechas"); return
        case .downArrow?: doc.desplazar(doc.seleccion, CGVector(dx: 0, dy: paso), nombre: "Mover con flechas"); return
        default: break
        }

        // V, T, M, Z: herramientas (como en Illustrator).
        if e.modifierFlags.intersection([.command, .control, .option]).isEmpty,
           let c = e.charactersIgnoringModifiers?.lowercased().first,
           let h = Herramienta.allCases.first(where: { $0.tecla == c }) {
            doc.herramienta = h
            return
        }
        super.keyDown(with: e)
    }

    override func keyUp(with e: NSEvent) {
        if e.keyCode == 49 {
            espacioPulsado = false
            window?.invalidateCursorRects(for: self)
            return
        }
        super.keyUp(with: e)
    }

    // MARK: Menú Edición

    @objc func paste(_ sender: Any?) {
        let centro = modelo(CGPoint(x: visibleRect.midX, y: visibleRect.midY))
        Task { [weak self] in
            let datos = await LectorImagenes.leer(.general)
            await self?.app?.importar(datos, centro: centro)
        }
    }

    @objc func delete(_ sender: Any?) { documento?.borrarSeleccion() }

    override func selectAll(_ sender: Any?) {
        guard let doc = documento else { return }
        doc.seleccionar(Set(doc.proyecto.objetos.map(\.id)))
    }

    // MARK: Texto

    func editarTexto(_ id: UUID) {
        guard let t = documento?.proyecto.objeto(id)?.texto else { return }
        terminarEdicionTexto()
        let e = EditorTexto(objeto: t, lienzo: self)
        editor = e
        (vistasObjetos[id] as? VistaTexto)?.oculto = true
        sincronizar()
        window?.makeFirstResponder(e)
        e.selectAll(nil)
    }

    func terminarEdicionTexto() {
        guard let e = editor else { return }
        editor = nil
        e.removeFromSuperview()
        (vistasObjetos[e.id] as? VistaTexto)?.oculto = false
        if let doc = documento, let t = doc.proyecto.objeto(e.id)?.texto,
           t.texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            doc.seleccionar([e.id])
            doc.borrarSeleccion()
        }
        if window?.firstResponder == nil || window?.firstResponder === e { window?.makeFirstResponder(self) }
        sincronizar()
    }
}
