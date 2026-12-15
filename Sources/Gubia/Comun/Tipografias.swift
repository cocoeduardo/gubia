import AppKit

/// Tipografías instaladas en el Mac (incluidas las de Google Fonts que estén instaladas).
/// La lista se calcula una sola vez y se guarda.
@MainActor
enum Tipografias {
    struct Estilo: Hashable, Identifiable {
        var id: String { postscript }
        var nombre: String       // "Bold Italic"
        var postscript: String   // "Georgia-BoldItalic"
    }

    static let porDefecto = (familia: "Georgia", fuente: "Georgia")

    static let familias: [String] = NSFontManager.shared.availableFontFamilies
        .filter { !$0.hasPrefix(".") }
        .sorted { $0.localizedStandardCompare($1) == .orderedAscending }

    private static var cacheEstilos: [String: [Estilo]] = [:]

    static func estilos(de familia: String) -> [Estilo] {
        if let e = cacheEstilos[familia] { return e }
        let miembros = NSFontManager.shared.availableMembers(ofFontFamily: familia) ?? []
        let estilos = miembros.compactMap { m -> Estilo? in
            guard m.count >= 2, let ps = m[0] as? String, let nombre = m[1] as? String else { return nil }
            return Estilo(nombre: traducir(nombre), postscript: ps)
        }
        cacheEstilos[familia] = estilos
        return estilos
    }

    /// Estilo "normal" de una familia (Regular, o el primero que haya).
    static func estiloNormal(de familia: String) -> Estilo? {
        let e = estilos(de: familia)
        return e.first { ["Normal", "Regular", "Book", "Roman"].contains($0.nombre) } ?? e.first
    }

    /// Nombres de estilos en español para los más habituales.
    static func traducir(_ nombre: String) -> String {
        let tabla: [String: String] = [
            "Regular": "Normal", "Italic": "Itálica", "Bold": "Negrita", "Bold Italic": "Negrita itálica",
            "Light": "Fina", "Light Italic": "Fina itálica", "Thin": "Muy fina", "ExtraLight": "Extra fina",
            "Medium": "Media", "SemiBold": "Seminegrita", "Semibold": "Seminegrita", "ExtraBold": "Extra negrita",
            "Black": "Gruesa", "Heavy": "Gruesa", "Oblique": "Oblicua"
        ]
        return tabla[nombre] ?? nombre
    }
}
