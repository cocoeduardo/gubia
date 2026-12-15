import AppKit
import GubiaCore

/// Lo que se está haciendo con el ratón pulsado.
enum Arrastre {
    case ninguno
    case mover(ids: Set<UUID>, inicio: CGPoint, originales: [UUID: Objeto], desplazamiento: CGVector)
    case redimensionar(original: Objeto, fija: CGPoint, actual: CGRect)
    case extremo(original: ObjetoMedida, esFin: Bool, actual: ObjetoMedida)
    case crearTexto(inicio: CGPoint, actual: CGPoint)
    case medir(inicio: CGPoint, provisional: VistaMedida)
    case guia(id: UUID, eje: Guia.Eje, posicion: CGFloat, fuera: Bool)
    case zoom(ancla: CGPoint, enPantalla: CGPoint, zoomInicial: CGFloat, xInicial: CGFloat, haArrastrado: Bool)
    case mano(inicio: CGPoint, origen: CGPoint)
}

extension VistaLienzo {
    // MARK: Pulsar

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self)
        guard let doc = documento else { return }
        terminarEdicionTexto()
        let p = modelo(evento: e)

        if espacioPulsado {
            arrastre = .mano(inicio: e.locationInWindow, origen: enclosingScrollView?.contentView.bounds.origin ?? .zero)
            NSCursor.closedHand.set()
            return
        }

        switch doc.herramienta {
        case .seleccionar:
            empezarSeleccion(en: p, evento: e)
        case .texto:
            if let id = objeto(en: p), doc.proyecto.objeto(id)?.texto != nil {
                doc.seleccionar([id])
                editarTexto(id)
            } else {
                arrastre = .crearTexto(inicio: p, actual: p)
            }
        case .medir:
            let inicio = ajustar(p, evento: e).0
            let vistaProvisional = VistaMedida()
            contenedor.addSubview(vistaProvisional)
            vistaProvisional.actualizar(.medida(ObjetoMedida(inicio: inicio, fin: inicio)), lienzo: self)
            arrastre = .medir(inicio: inicio, provisional: vistaProvisional)
        case .zoom:
            guard let clip = enclosingScrollView?.contentView else { return }
            let ancla = convert(e.locationInWindow, from: nil)
            let enPantalla = CGPoint(x: (ancla.x - clip.bounds.minX) * escala, y: (ancla.y - clip.bounds.minY) * escala)
            arrastre = .zoom(ancla: ancla, enPantalla: enPantalla, zoomInicial: escala, xInicial: e.locationInWindow.x, haArrastrado: false)
        }
    }

    private func empezarSeleccion(en p: CGPoint, evento e: NSEvent) {
        guard let doc = documento else { return }
        if let (objeto, indice) = tirador(en: p) {
            switch objeto {
            case .medida(let m):
                arrastre = .extremo(original: m, esFin: indice == 1, actual: m)
            default:
                let esquinas = Superposicion.esquinas(objeto.marco)
                arrastre = .redimensionar(original: objeto, fija: esquinas[3 - indice], actual: objeto.marco)
            }
            return
        }
        if let id = objeto(en: p) {
            if e.clickCount == 2, doc.proyecto.objeto(id)?.texto != nil {
                doc.seleccionar([id])
                editarTexto(id)
                return
            }
            var seleccion = doc.seleccion
            if e.modifierFlags.contains(.shift) {
                if seleccion.contains(id) { seleccion.remove(id) } else { seleccion.insert(id) }
            } else if !seleccion.contains(id) {
                seleccion = [id]
            }
            doc.seleccionar(seleccion)
            let originales = Dictionary(uniqueKeysWithValues: seleccion.compactMap { i in doc.proyecto.objeto(i).map { (i, $0) } })
            arrastre = .mover(ids: seleccion, inicio: p, originales: originales, desplazamiento: .zero)
            return
        }
        if let g = guia(en: p) {
            arrastre = .guia(id: g.id, eje: g.eje, posicion: g.posicion, fuera: false)
            return
        }
        doc.seleccionar([])
    }

    // MARK: Arrastrar

    override func mouseDragged(with e: NSEvent) {
        guard let doc = documento else { return }
        let p = modelo(evento: e)

        switch arrastre {
        case .ninguno:
            break

        case let .mover(ids, inicio, originales, _):
            var v = CGVector(dx: p.x - inicio.x, dy: p.y - inicio.y)
            if e.modifierFlags.contains(.shift) { if abs(v.dx) > abs(v.dy) { v.dy = 0 } else { v.dx = 0 } }
            var lineas: [LineaIman] = []
            if imanActivo(e), let union = originales.values.map(\.marco).reduce(nil, { r, m in r?.union(m) ?? m }) {
                let r = Iman.ajustar(union.offsetBy(dx: v.dx, dy: v.dy), destinos: destinosIman(excepto: ids), umbral: mm(pixeles: 6))
                v.dx += r.desplazamiento.dx; v.dy += r.desplazamiento.dy
                lineas = r.lineas
            }
            for (id, o) in originales {
                var copia = o
                copia.desplazar(v)
                vistasObjetos[id]?.mostrarProvisional(copia, lienzo: self)
            }
            superposicion.mostrarIman(lineas, lienzo: self)
            arrastre = .mover(ids: ids, inicio: inicio, originales: originales, desplazamiento: v)
            actualizarSuperposicion()

        case let .redimensionar(original, fija, _):
            let (q, lineas) = ajustar(p, evento: e, excepto: [original.id])
            var r = CGRect(x: min(fija.x, q.x), y: min(fija.y, q.y), width: abs(q.x - fija.x), height: abs(q.y - fija.y))
            var copia = original
            switch original {
            case .imagen(var i):
                // Siempre con la proporción de la imagen.
                var w = max(r.width, 5), h = max(r.height, 5)
                if w / h > i.proporcion { h = w / i.proporcion } else { w = h * i.proporcion }
                r = CGRect(x: q.x < fija.x ? fija.x - w : fija.x, y: q.y < fija.y ? fija.y - h : fija.y, width: w, height: h)
                i.marco = r; copia = .imagen(i)
            case .texto(var t):
                r.size = CGSize(width: max(r.width, 10), height: max(r.height, 8))
                t.marco = r; copia = .texto(t)
            case .medida:
                break
            }
            vistasObjetos[original.id]?.mostrarProvisional(copia, lienzo: self)
            superposicion.mostrarIman(lineas, lienzo: self)
            arrastre = .redimensionar(original: original, fija: fija, actual: r)
            actualizarSuperposicion()

        case let .extremo(original, esFin, _):
            let (q, lineas) = ajustar(p, evento: e, excepto: [original.id])
            var m = original
            if esFin { m.fin = q } else { m.inicio = q }
            vistasObjetos[m.id]?.mostrarProvisional(.medida(m), lienzo: self)
            superposicion.mostrarIman(lineas, lienzo: self)
            arrastre = .extremo(original: original, esFin: esFin, actual: m)

        case let .crearTexto(inicio, _):
            superposicion.mostrarRectangulo(vista(rect(inicio, p)), lienzo: self)
            arrastre = .crearTexto(inicio: inicio, actual: p)

        case let .medir(inicio, provisional):
            var (q, lineas) = ajustar(p, evento: e)
            if e.modifierFlags.contains(.shift) { q = restringir(q, desde: inicio); lineas = [] }
            provisional.actualizar(.medida(ObjetoMedida(inicio: inicio, fin: q)), lienzo: self)
            superposicion.mostrarIman(lineas, lienzo: self)

        case let .guia(id, eje, _, _):
            let pv = convert(e.locationInWindow, from: nil)
            let fuera = !visibleRect.contains(pv)
            let posicion = eje == .vertical ? p.x : p.y
            superposicion.mostrarGuiaProvisional(eje == .vertical ? .vertical : .horizontal, fuera ? nil : posicion, lienzo: self)
            arrastre = .guia(id: id, eje: eje, posicion: posicion, fuera: fuera)

        case let .zoom(ancla, enPantalla, zoomInicial, xInicial, haArrastrado):
            let dx = e.locationInWindow.x - xInicial
            guard haArrastrado || abs(dx) > 3 else { return }
            // Zoom "deslizante" como en Illustrator: a la derecha acerca, a la izquierda aleja.
            zoom(a: zoomInicial * exp(dx / 140), ancla: ancla, enPantalla: enPantalla)
            arrastre = .zoom(ancla: ancla, enPantalla: enPantalla, zoomInicial: zoomInicial, xInicial: xInicial, haArrastrado: true)

        case let .mano(inicio, origen):
            guard let sv = enclosingScrollView else { return }
            let dx = (e.locationInWindow.x - inicio.x) / escala, dy = (e.locationInWindow.y - inicio.y) / escala
            sv.contentView.scroll(to: CGPoint(x: origen.x - dx, y: origen.y + dy))
            sv.reflectScrolledClipView(sv.contentView)
        }
        _ = doc
    }

    // MARK: Soltar

    override func mouseUp(with e: NSEvent) {
        guard let doc = documento else { return }
        let estado = arrastre
        arrastre = .ninguno
        superposicion.limpiarProvisional()

        switch estado {
        case .ninguno:
            break
        case let .mover(ids, _, _, v):
            if v != .zero { doc.desplazar(ids, v) } else { sincronizar() }
        case let .redimensionar(original, _, actual):
            doc.fijarMarco(original.id, actual)
        case let .extremo(original, _, actual):
            if actual.longitud > 1 { doc.fijarExtremos(original.id, inicio: actual.inicio, fin: actual.fin) } else { sincronizar() }
        case let .crearTexto(inicio, actual):
            var r = rect(inicio, actual)
            if r.width < 15 || r.height < 10 { r = CGRect(x: inicio.x, y: inicio.y, width: 140, height: 35) }
            editarTexto(doc.anadirTexto(en: r))
        case let .medir(inicio, provisional):
            provisional.removeFromSuperview()
            let fin = restringirSiHaceFalta(modelo(evento: e), desde: inicio, evento: e)
            if hypot(fin.x - inicio.x, fin.y - inicio.y) > 2 { doc.anadirMedida(desde: inicio, hasta: fin) }
        case let .guia(id, _, posicion, fuera):
            if fuera { doc.borrarGuia(id) } else { doc.moverGuia(id, a: (posicion * 10).rounded() / 10) }
        case let .zoom(ancla, enPantalla, _, _, haArrastrado):
            if !haArrastrado {
                let factor: CGFloat = e.modifierFlags.contains(.option) ? 1 / 1.5 : 1.5
                zoom(a: escala * factor, ancla: ancla, enPantalla: enPantalla)
            }
            zoomCambiado()
        case .mano:
            NSCursor.openHand.set()
        }
        actualizarSuperposicion()
    }

    override func scrollWheel(with e: NSEvent) {
        // ⌥ + rueda = zoom sobre el cursor (como en Illustrator).
        guard e.modifierFlags.contains(.option), let clip = enclosingScrollView?.contentView else { return super.scrollWheel(with: e) }
        let ancla = convert(e.locationInWindow, from: nil)
        let enPantalla = CGPoint(x: (ancla.x - clip.bounds.minX) * escala, y: (ancla.y - clip.bounds.minY) * escala)
        zoom(a: escala * exp(e.scrollingDeltaY / 100), ancla: ancla, enPantalla: enPantalla)
        zoomCambiado()
    }

    /// Cambia el zoom dejando el punto `ancla` (coordenadas del lienzo) bajo el cursor.
    func zoom(a z: CGFloat, ancla: CGPoint, enPantalla: CGPoint) {
        guard let sv = enclosingScrollView else { return }
        let limitado = min(max(z, sv.minMagnification), sv.maxMagnification)
        sv.magnification = limitado
        sv.contentView.scroll(to: CGPoint(x: ancla.x - enPantalla.x / limitado, y: ancla.y - enPantalla.y / limitado))
        sv.reflectScrolledClipView(sv.contentView)
    }

    // MARK: Buscar cosas bajo el ratón

    func objeto(en p: CGPoint) -> UUID? {
        guard let doc = documento else { return nil }
        let tolerancia = mm(pixeles: 6)
        for o in doc.proyecto.objetos.reversed() {
            if let m = o.medida {
                if m.distancia(a: p) <= tolerancia { return o.id }
            } else if o.marco.insetBy(dx: -mm(pixeles: 2), dy: -mm(pixeles: 2)).contains(p) {
                return o.id
            }
        }
        return nil
    }

    /// Tirador bajo el ratón: (objeto, índice de esquina 0…3, o 0/1 para los extremos de una medida).
    func tirador(en p: CGPoint) -> (Objeto, Int)? {
        guard let doc = documento, let o = doc.objetoSeleccionado else { return nil }
        let puntos = o.medida.map { [$0.inicio, $0.fin] } ?? Superposicion.esquinas(o.marco)
        let tolerancia = mm(pixeles: 8)
        guard let i = puntos.firstIndex(where: { hypot($0.x - p.x, $0.y - p.y) <= tolerancia }) else { return nil }
        return (o, i)
    }

    func guia(en p: CGPoint) -> Guia? {
        guard let doc = documento, app?.mostrarGuias == true else { return nil }
        let tolerancia = mm(pixeles: 4)
        return doc.proyecto.guias.last { g in abs((g.eje == .vertical ? p.x : p.y) - g.posicion) <= tolerancia }
    }

    // MARK: Imán y utilidades

    func imanActivo(_ e: NSEvent) -> Bool { (app?.iman ?? true) && !e.modifierFlags.contains(.command) }

    func destinosIman(excepto ids: Set<UUID>) -> DestinosIman {
        guard let doc = documento else { return DestinosIman() }
        let otros = doc.proyecto.objetos.filter { !ids.contains($0.id) && $0.medida == nil }.map(\.marco)
        return DestinosIman.para(disposicion: doc.proyecto.hojas, guias: app?.mostrarGuias == false ? [] : doc.proyecto.guias, otros: otros)
    }

    /// Ajusta un punto con el imán (salvo que se pulse ⌘).
    func ajustar(_ p: CGPoint, evento e: NSEvent, excepto ids: Set<UUID> = []) -> (CGPoint, [LineaIman]) {
        guard imanActivo(e) else { return (p, []) }
        return Iman.ajustar(p, destinos: destinosIman(excepto: ids), umbral: mm(pixeles: 6))
    }

    /// Con ⇧, la línea va en horizontal, vertical o a 45°.
    func restringir(_ p: CGPoint, desde a: CGPoint) -> CGPoint {
        let dx = p.x - a.x, dy = p.y - a.y
        let angulo = (atan2(dy, dx) / (.pi / 4)).rounded() * (.pi / 4)
        let largo = hypot(dx, dy)
        return CGPoint(x: a.x + cos(angulo) * largo, y: a.y + sin(angulo) * largo)
    }

    private func restringirSiHaceFalta(_ p: CGPoint, desde a: CGPoint, evento e: NSEvent) -> CGPoint {
        e.modifierFlags.contains(.shift) ? restringir(p, desde: a) : ajustar(p, evento: e).0
    }

    func rect(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }
}
