import CoreGraphics
import Foundation

/// Conversión entre milímetros (unidad del modelo) y puntos tipográficos (unidad de dibujo e impresión).
/// 1 pt = 1/72 de pulgada. El modelo guarda siempre milímetros; la pantalla y la impresora trabajan en puntos.
public enum Unidades {
    public static let puntosPorMM: CGFloat = 72.0 / 25.4

    public static func pt(_ mm: CGFloat) -> CGFloat { mm * puntosPorMM }
    public static func mm(_ pt: CGFloat) -> CGFloat { pt / puntosPorMM }

    public static func pt(_ p: CGPoint) -> CGPoint { CGPoint(x: pt(p.x), y: pt(p.y)) }
    public static func mm(_ p: CGPoint) -> CGPoint { CGPoint(x: mm(p.x), y: mm(p.y)) }
    public static func pt(_ s: CGSize) -> CGSize { CGSize(width: pt(s.width), height: pt(s.height)) }
    public static func pt(_ r: CGRect) -> CGRect { CGRect(x: pt(r.minX), y: pt(r.minY), width: pt(r.width), height: pt(r.height)) }
    public static func mm(_ r: CGRect) -> CGRect { CGRect(x: mm(r.minX), y: mm(r.minY), width: mm(r.width), height: mm(r.height)) }

    /// "13,2 cm" — una cifra decimal, coma española.
    public static func textoCM(_ mm: CGFloat) -> String {
        formatoCM.string(from: NSNumber(value: Double(mm) / 10)).map { "\($0) cm" } ?? ""
    }

    /// "21" o "29,7": sin el ",0" final y sin unidad.
    public static func numeroCM(_ mm: CGFloat) -> String {
        let texto = formatoCM.string(from: NSNumber(value: Double(mm) / 10)) ?? ""
        return texto.hasSuffix(",0") ? String(texto.dropLast(2)) : texto
    }

    /// Altura aproximada de las mayúsculas en cm para un tamaño de letra en puntos (≈ 0,7 del cuerpo).
    public static func alturaMayusculasCM(puntos: CGFloat) -> String {
        textoCM(mm(puntos) * 0.7)
    }

    private static let formatoCM: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.minimumFractionDigits = 1
        f.maximumFractionDigits = 1
        return f
    }()
}

extension CGRect {
    public var centro: CGPoint { CGPoint(x: midX, y: midY) }
}
