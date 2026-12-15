import AppKit
import GubiaCore

/// Caja de texto en edición, colocada encima del objeto en el lienzo. Cada tecla actualiza el
/// modelo al momento (y se guarda solo), pero Deshacer agrupa todo lo escrito en un paso.
final class EditorTexto: NSTextView, NSTextViewDelegate {
    let id: UUID
    private weak var lienzo: VistaLienzo?

    /// El sistema de texto (hay que guardarlo: la vista no lo retiene).
    private let almacen = NSTextStorage()

    init(objeto: ObjetoTexto, lienzo: VistaLienzo) {
        id = objeto.id
        self.lienzo = lienzo
        let marco = lienzo.vista(objeto.marco)
        let maquetador = NSLayoutManager()
        almacen.addLayoutManager(maquetador)
        let contenedor = NSTextContainer(size: CGSize(width: marco.width, height: .greatestFiniteMagnitude))
        maquetador.addTextContainer(contenedor)
        super.init(frame: marco, textContainer: contenedor)
        isRichText = false
        usesRuler = false
        usesInspectorBar = false
        importsGraphics = false
        drawsBackground = false
        allowsUndo = false   // Deshacer lo lleva el documento (todo lo escrito = un paso)
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        textContainerInset = .zero
        textContainer?.lineFragmentPadding = 0
        textContainer?.widthTracksTextView = true
        isHorizontallyResizable = false
        isVerticallyResizable = false
        insertionPointColor = .controlAccentColor
        string = objeto.texto
        aplicar(objeto)
        delegate = self
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Tipografía, tamaño y alineación (cuando se cambian desde el inspector mientras se escribe).
    private var estilo: (String, CGFloat, AlineacionTexto)?

    func aplicar(_ objeto: ObjetoTexto) {
        if let lienzo { let f = lienzo.vista(objeto.marco); if frame != f { frame = f } }
        guard estilo == nil || estilo! != (objeto.fuente, objeto.tamano, objeto.alineacion) else { return }
        estilo = (objeto.fuente, objeto.tamano, objeto.alineacion)
        let atributos = DibujoHojas.atributos(objeto)
        typingAttributes = atributos
        textStorage?.setAttributes(atributos, range: NSRange(location: 0, length: (string as NSString).length))
    }

    func textDidChange(_ notification: Notification) {
        guard let lienzo, let doc = lienzo.documento, let lm = layoutManager, let tc = textContainer else { return }
        lm.ensureLayout(for: tc)
        let altoNecesario = Unidades.mm(lm.usedRect(for: tc).height + 4)
        doc.escribir(string, en: id, alto: altoNecesario)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { lienzo?.terminarEdicionTexto(); return }   // Esc termina
        super.keyDown(with: event)
    }
}
