// Genera Recursos/AppIcon.icns: un tronco de madera al estilo de los iconos de Notion
// (cuadrado blanco, trazo negro grueso). Uso: swift scripts/generar_icono.swift Recursos
import AppKit

let salida = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Recursos")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

/// Dibuja el icono en un lienzo de `lado` píxeles. El dibujo usa una cuadrícula de 100×100.
func dibujar(lado: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: lado, pixelsHigh: lado, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let s = CGFloat(lado) / 1024
    // Cuadrícula de icono de macOS: 824×824 centrado, con sombra.
    let caja = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let forma = CGPath(roundedRect: caja, cornerWidth: 185 * s, cornerHeight: 185 * s, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 28 * s, color: NSColor.black.withAlphaComponent(0.28).cgColor)
    ctx.addPath(forma); ctx.setFillColor(.white); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(forma); ctx.clip()
    let degradado = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [CGColor(gray: 1, alpha: 1), CGColor(gray: 0.925, alpha: 1)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(degradado, start: CGPoint(x: 0, y: caja.maxY), end: CGPoint(x: 0, y: caja.minY), options: [])
    ctx.restoreGState()

    // De la cuadrícula 100×100 (y hacia abajo) a píxeles.
    ctx.translateBy(x: caja.minX, y: caja.maxY)
    ctx.scaleBy(x: caja.width / 100, y: -caja.height / 100)
    let negro = CGColor(gray: 0.11, alpha: 1)
    ctx.setLineCap(.round); ctx.setLineJoin(.round)

    // Cuerpo del tronco (negro), visto de lado.
    let cuerpo = CGMutablePath()
    cuerpo.move(to: CGPoint(x: 36, y: 30)); cuerpo.addLine(to: CGPoint(x: 66, y: 30))
    cuerpo.addArc(center: CGPoint(x: 66, y: 52), radius: 22, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false,
                  transform: CGAffineTransform(translationX: 66, y: 52).scaledBy(x: 16.0 / 22.0, y: 1).translatedBy(x: -66, y: -52))
    cuerpo.addLine(to: CGPoint(x: 36, y: 74)); cuerpo.closeSubpath()
    ctx.addPath(cuerpo); ctx.setFillColor(negro); ctx.fillPath()
    // Vetas blancas de la corteza.
    ctx.setStrokeColor(.white); ctx.setLineWidth(3)
    for (a, b) in [((48.0, 41.0), (66.0, 41.0)), ((55.0, 52.0), (74.0, 52.0)), ((47.0, 63.0), (64.0, 63.0))] {
        ctx.move(to: CGPoint(x: a.0, y: a.1)); ctx.addLine(to: CGPoint(x: b.0, y: b.1))
    }
    ctx.strokePath()
    // Ramita con hoja.
    ctx.setStrokeColor(negro); ctx.setLineWidth(4.5)
    ctx.move(to: CGPoint(x: 58, y: 30)); ctx.addCurve(to: CGPoint(x: 70, y: 17), control1: CGPoint(x: 58, y: 22), control2: CGPoint(x: 63, y: 18))
    ctx.strokePath()
    let hoja = CGMutablePath()
    hoja.move(to: CGPoint(x: 70, y: 17))
    hoja.addCurve(to: CGPoint(x: 85, y: 17), control1: CGPoint(x: 75, y: 11), control2: CGPoint(x: 83, y: 12))
    hoja.addCurve(to: CGPoint(x: 70, y: 17), control1: CGPoint(x: 80, y: 22), control2: CGPoint(x: 73, y: 22))
    ctx.addPath(hoja); ctx.setFillColor(negro); ctx.fillPath()
    // Cara cortada con los anillos.
    let cara = CGRect(x: 19, y: 30, width: 34, height: 44)
    ctx.addEllipse(in: cara); ctx.setFillColor(.white); ctx.fillPath()
    ctx.setStrokeColor(negro)
    ctx.setLineWidth(4.5); ctx.addEllipse(in: cara); ctx.strokePath()
    ctx.setLineWidth(3)
    ctx.addEllipse(in: CGRect(x: 25, y: 37.5, width: 22, height: 29)); ctx.strokePath()
    ctx.addEllipse(in: CGRect(x: 31, y: 45, width: 11, height: 15)); ctx.strokePath()
    ctx.addEllipse(in: CGRect(x: 35.2, y: 51.2, width: 3.6, height: 3.6)); ctx.setFillColor(negro); ctx.fillPath()
    ctx.setLineWidth(2.5); ctx.move(to: CGPoint(x: 27, y: 38)); ctx.addLine(to: CGPoint(x: 31, y: 44)); ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try dibujar(lado: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try dibujar(lado: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try FileManager.default.createDirectory(at: salida, withIntermediateDirectories: true)
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", salida.appendingPathComponent("AppIcon.icns").path]
try p.run(); p.waitUntilExit()
try dibujar(lado: 1024).write(to: salida.appendingPathComponent("AppIcon-1024.png"))
print(p.terminationStatus == 0 ? "Icono generado en \(salida.path)/AppIcon.icns" : "Error al generar el icono")
