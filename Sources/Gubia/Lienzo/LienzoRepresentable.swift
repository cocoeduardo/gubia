import AppKit
import GubiaCore
import SwiftUI

/// Mete el lienzo (AppKit) en la interfaz SwiftUI, con reglas en centímetros y zoom.
/// Se crea uno nuevo por proyecto (`.id(url)`), así al cambiar de proyecto el anterior se libera entero.
struct LienzoRepresentable: NSViewRepresentable {
    let documento: ControladorDocumento
    let app: ModeloApp

    func makeNSView(context: Context) -> NSScrollView {
        let sv = NSScrollView()
        sv.contentView = ClipCentrado()
        sv.hasHorizontalScroller = true
        sv.hasVerticalScroller = true
        sv.autohidesScrollers = true
        sv.allowsMagnification = true
        sv.minMagnification = 0.1
        sv.maxMagnification = 16
        sv.drawsBackground = true
        sv.backgroundColor = NSColor(name: nil) { a in
            a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.08, alpha: 1) : NSColor(srgbRed: 0.90, green: 0.90, blue: 0.92, alpha: 1)
        }

        let lienzo = VistaLienzo()
        lienzo.documento = documento
        lienzo.app = app
        documento.lienzo = lienzo
        sv.documentView = lienzo

        sv.hasHorizontalRuler = true
        sv.hasVerticalRuler = true
        sv.rulersVisible = true
        for regla in [sv.horizontalRulerView, sv.verticalRulerView].compactMap({ $0 }) {
            regla.measurementUnits = NSRulerView.UnitName("Centimeters")
            regla.originOffset = Unidades.pt(VistaLienzo.margenMesa)
            regla.clientView = lienzo
            regla.reservedThicknessForMarkers = 0
            regla.reservedThicknessForAccessoryView = 0
        }

        lienzo.sincronizar()
        context.coordinator.observador = NotificationCenter.default.addObserver(
            forName: NSScrollView.didEndLiveMagnifyNotification, object: sv, queue: .main
        ) { [weak lienzo] _ in MainActor.assumeIsolated { lienzo?.zoomCambiado() } }
        return sv
    }

    func updateNSView(_ sv: NSScrollView, context: Context) {
        guard let lienzo = sv.documentView as? VistaLienzo else { return }
        if !lienzo.zoomInicialAplicado {
            DispatchQueue.main.async { lienzo.aplicarZoomInicial() }
        }
    }

    static func dismantleNSView(_ sv: NSScrollView, coordinator: Coordinador) {
        if let o = coordinator.observador { NotificationCenter.default.removeObserver(o) }
        (sv.documentView as? VistaLienzo)?.terminarEdicionTexto()
    }

    func makeCoordinator() -> Coordinador { Coordinador() }

    final class Coordinador {
        var observador: NSObjectProtocol?
    }
}

/// Centra las hojas cuando caben enteras en la ventana.
final class ClipCentrado: NSClipView {
    override func constrainBoundsRect(_ propuesto: NSRect) -> NSRect {
        var r = super.constrainBoundsRect(propuesto)
        guard let doc = documentView else { return r }
        if r.width > doc.frame.width { r.origin.x = (doc.frame.width - r.width) / 2 }
        if r.height > doc.frame.height { r.origin.y = (doc.frame.height - r.height) / 2 }
        return r
    }
}
