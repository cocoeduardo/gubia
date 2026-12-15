import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import GubiaCore

// MARK: - Utilidades de prueba

func carpetaTemporal() throws -> URL {
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("gubia-pruebas-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
}

/// PNG generado en memoria de ancho × alto píxeles.
func pngDePrueba(ancho: Int = 400, alto: Int = 300) -> Data {
    let ctx = CGContext(data: nil, width: ancho, height: alto, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 0.8, green: 0.4, blue: 0.1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: ancho, height: alto))
    let imagen = ctx.makeImage()!
    let datos = NSMutableData()
    let destino = CGImageDestinationCreateWithData(datos, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destino, imagen, nil)
    CGImageDestinationFinalize(destino)
    return datos as Data
}

// MARK: - Unidades y hojas

@Suite("Unidades y hojas")
struct PruebasHojas {
    @Test func conversionMilimetros() {
        #expect(abs(Unidades.pt(25.4) - 72) < 0.0001)
        #expect(abs(Unidades.mm(72) - 25.4) < 0.0001)
        #expect(Unidades.textoCM(132) == "13,2 cm")
        #expect(DisposicionHojas().textoTamanoTotal == "21 × 29,7 cm")
    }

    @Test func anadirHojasPorCadaLado() {
        var d = DisposicionHojas()
        #expect(d.anadir(.derecha) == .zero)
        #expect(d.textoTamanoTotal == "42 × 29,7 cm")
        #expect(d.anadir(.izquierda) == CGVector(dx: 210, dy: 0))
        #expect(d.anadir(.arriba) == CGVector(dx: 0, dy: 297))
        #expect(d.columnas == 3 && d.filas == 2 && d.numeroDeHojas == 6)
        #expect(d.quitar(.izquierda) == CGVector(dx: -210, dy: 0))
        #expect(d.rectangulosHojas.count == 4)
    }

    @Test func limiteDeHojas() {
        var d = DisposicionHojas()
        for _ in 0..<10 { d.anadir(.derecha) }
        #expect(d.columnas == DisposicionHojas.maximoPorLado)
        var una = DisposicionHojas()
        #expect(una.quitar(.abajo) == .zero)
        #expect(una.filas == 1)
    }

    @Test func horizontalCambiaElTamano() {
        let d = DisposicionHojas(orientacion: .horizontal)
        #expect(d.tamanoHoja == CGSize(width: 297, height: 210))
    }

    @Test func anadirPorArribaNoMueveElContenido() {
        var p = Proyecto()
        p.objetos = [.medida(ObjetoMedida(inicio: CGPoint(x: 10, y: 10), fin: CGPoint(x: 50, y: 10)))]
        p.guias = [Guia(eje: .horizontal, posicion: 100)]
        let v = p.hojas.anadir(.arriba)
        p.desplazarTodo(v)
        #expect(p.objetos[0].medida?.inicio == CGPoint(x: 10, y: 307))
        #expect(p.guias[0].posicion == 397)
    }
}

// MARK: - Objetos

@Suite("Objetos")
struct PruebasObjetos {
    @Test func laImagenNuncaSeDeforma() {
        var i = ObjetoImagen(huella: "x", pixeles: CGSize(width: 400, height: 300), marco: CGRect(x: 0, y: 0, width: 40, height: 30))
        i.fijarAncho(80)
        #expect(abs(i.marco.width / i.marco.height - 4.0 / 3.0) < 0.0001)
        i.fijarAlto(15)
        #expect(abs(i.marco.width - 20) < 0.0001)
    }

    @Test func encajarEnLaHoja() {
        let r = ObjetoImagen.encajar(proporcion: 2, en: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(r == CGRect(x: 0, y: 25, width: 100, height: 50))
    }

    @Test func medida() {
        let m = ObjetoMedida(inicio: .zero, fin: CGPoint(x: 30, y: 40))
        #expect(m.longitud == 50)
        #expect(m.texto == "5,0 cm")
        #expect(m.distancia(a: CGPoint(x: 15, y: 20)) < 0.001)
        #expect(m.distancia(a: CGPoint(x: 0, y: 10)) > 5)
    }

    @Test func tamanoDeLetraLimitado() {
        let t = ObjetoTexto(marco: .zero, texto: "Hola", familia: "Helvetica", fuente: "Helvetica", tamano: 5)
        #expect(t.tamano == ObjetoTexto.tamanoMinimo)
    }
}

// MARK: - Imán

@Suite("Imán")
struct PruebasIman {
    @Test func sePegaAlCentroDeLaHoja() {
        let destinos = DestinosIman.para(disposicion: DisposicionHojas(), guias: [], otros: [])
        let r = Iman.ajustar(CGRect(x: 52, y: 200, width: 100, height: 20), destinos: destinos, umbral: 3)
        #expect(r.desplazamiento.dx == 3) // centro 102 → 105
        #expect(r.lineas.contains { $0.eje == .vertical && $0.posicion == 105 })
    }

    @Test func noSePegaSiEstaLejos() {
        let destinos = DestinosIman.para(disposicion: DisposicionHojas(), guias: [], otros: [])
        let r = Iman.ajustar(CGRect(x: 30, y: 60, width: 20, height: 20), destinos: destinos, umbral: 2)
        #expect(r.desplazamiento == .zero)
        #expect(r.lineas.isEmpty)
    }

    @Test func sePegaAGuiasYAOtrosObjetos() {
        let destinos = DestinosIman.para(disposicion: DisposicionHojas(), guias: [Guia(eje: .horizontal, posicion: 50)],
                                         otros: [CGRect(x: 70, y: 0, width: 10, height: 10)])
        let (p, lineas) = Iman.ajustar(CGPoint(x: 79, y: 51), destinos: destinos, umbral: 2)
        #expect(p == CGPoint(x: 80, y: 50))
        #expect(lineas.count == 2)
    }
}

// MARK: - Guardado

@Suite("Guardado de proyectos")
struct PruebasPaquete {
    @Test func guardarYVolverACargar() throws {
        let carpeta = try carpetaTemporal()
        let paquete = try PaqueteProyecto.crear(en: carpeta.appendingPathComponent("Mirlo.gubia"))
        let imagen = try paquete.importarImagen(pngDePrueba())
        #expect(imagen.pixeles == CGSize(width: 400, height: 300))
        #expect(paquete.urlImagen(imagen.huella) != nil)

        var p = Proyecto()
        p.objetos.append(.imagen(ObjetoImagen(huella: imagen.huella, pixeles: imagen.pixeles, marco: CGRect(x: 10, y: 10, width: 40, height: 30))))
        p.objetos.append(.texto(ObjetoTexto(marco: CGRect(x: 0, y: 0, width: 100, height: 30), texto: "Para Lucía", familia: "Georgia", fuente: "Georgia", tamano: 96)))
        p.hojas.anadir(.derecha)
        try paquete.guardar(p)
        #expect(try PaqueteProyecto(url: paquete.url).cargar() == p)
    }

    @Test func importarLaMismaImagenDosVecesNoDuplica() throws {
        let paquete = try PaqueteProyecto.crear(en: try carpetaTemporal().appendingPathComponent("A.gubia"))
        let datos = pngDePrueba()
        let a = try paquete.importarImagen(datos)
        let b = try paquete.importarImagen(datos)
        #expect(a.huella == b.huella)
        #expect(try FileManager.default.contentsOfDirectory(atPath: paquete.urlImagenes.path).count == 1)
    }

    @Test func archivoQueNoEsImagen() throws {
        let paquete = try PaqueteProyecto.crear(en: try carpetaTemporal().appendingPathComponent("B.gubia"))
        #expect(throws: PaqueteProyecto.Fallo.self) { try paquete.importarImagen(Data("hola".utf8)) }
    }

    @Test func guardadoAtomicoNoDejaTemporales() throws {
        let paquete = try PaqueteProyecto.crear(en: try carpetaTemporal().appendingPathComponent("C.gubia"))
        for i in 0..<20 {
            var p = Proyecto(); p.guias = [Guia(eje: .vertical, posicion: CGFloat(i))]
            try paquete.guardar(p)
        }
        let contenido = try FileManager.default.contentsOfDirectory(atPath: paquete.url.path).sorted()
        #expect(contenido == ["imagenes", "proyecto.json"])
    }

    @Test func limpiarImagenesQueYaNoSeUsan() throws {
        let paquete = try PaqueteProyecto.crear(en: try carpetaTemporal().appendingPathComponent("D.gubia"))
        let usada = try paquete.importarImagen(pngDePrueba(ancho: 10, alto: 10))
        _ = try paquete.importarImagen(pngDePrueba(ancho: 20, alto: 10))
        paquete.limpiarImagenes(enUso: [usada.huella])
        #expect(try FileManager.default.contentsOfDirectory(atPath: paquete.urlImagenes.path).count == 1)
    }

    @Test func formatoMasNuevoAvisa() throws {
        let paquete = try PaqueteProyecto.crear(en: try carpetaTemporal().appendingPathComponent("E.gubia"))
        var p = Proyecto(); p.formato = 99
        try paquete.guardar(p)
        #expect(throws: PaqueteProyecto.Fallo.self) { try paquete.cargar() }
    }
}

// MARK: - Versiones

@Suite("Versiones anteriores")
struct PruebasVersiones {
    @Test func copiaCadaDiezMinutosYSoloSiCambia() throws {
        let v = Versiones(carpeta: try carpetaTemporal())
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        var p = Proyecto()
        #expect(try v.copiarSiToca(p, ahora: t0))
        p.guias = [Guia(eje: .vertical, posicion: 10)]
        #expect(try !v.copiarSiToca(p, ahora: t0.addingTimeInterval(60)))       // muy pronto
        #expect(try v.copiarSiToca(p, ahora: t0.addingTimeInterval(601)))       // ya toca
        #expect(try !v.copiarSiToca(p, ahora: t0.addingTimeInterval(1300)))     // no ha cambiado
        #expect(v.lista().count == 2)
        #expect(try v.cargar(v.lista()[0]) == p)
    }

    @Test func soloGuardaLasVeinteUltimas() throws {
        let v = Versiones(carpeta: try carpetaTemporal())
        for i in 0..<25 {
            var p = Proyecto(); p.guias = [Guia(eje: .vertical, posicion: CGFloat(i))]
            try v.copiar(p, ahora: Date(timeIntervalSince1970: Double(i) * 1000))
        }
        #expect(v.lista().count == Versiones.maximo)
        #expect(try v.cargar(v.lista()[0]).guias[0].posicion == 24)
    }
}

// MARK: - Biblioteca

@Suite("Biblioteca (carpetas del Finder)")
struct PruebasBiblioteca {
    @Test func crearMoverRenombrarYBorrar() throws {
        let b = Biblioteca(raiz: try carpetaTemporal())
        let pajaros = try b.crearCarpeta("Pájaros")
        let encargos = try b.crearCarpeta("Encargos")
        let anio = try b.crearCarpeta("2026", en: encargos)
        let mirlo = try b.crearProyecto("Mirlo", en: pajaros)
        let otro = try b.crearProyecto("Mirlo", en: pajaros)
        #expect(otro.lastPathComponent == "Mirlo 2.gubia")

        let movido = try b.mover(mirlo, a: anio)
        #expect(movido.path.hasSuffix("Encargos/2026/Mirlo.gubia"))
        #expect(try PaqueteProyecto(url: movido).cargar() == Proyecto())

        let renombrado = try b.renombrar(movido, a: "Mirlo común")
        #expect(renombrado.lastPathComponent == "Mirlo común.gubia")
        #expect(throws: Biblioteca.Fallo.self) { try b.renombrar(renombrado, a: "   ") }

        // Subir y bajar carpetas
        let carpetaMovida = try b.mover(encargos, a: pajaros)
        #expect(carpetaMovida.path.hasSuffix("Pájaros/Encargos"))
        #expect(throws: Biblioteca.Fallo.self) { try b.mover(pajaros, a: carpetaMovida) }
        let subida = try b.mover(carpetaMovida, a: b.raiz)
        #expect(subida.lastPathComponent == "Encargos")

        let arbol = b.arbol()
        #expect(arbol.map(\.nombre) == ["Encargos", "Pájaros"])
        #expect(arbol[1].hijos?.map(\.nombre) == ["Mirlo 2"])

        let copia = try b.duplicar(otro)
        #expect(copia.lastPathComponent == "Mirlo 2 copia.gubia")
        try b.aLaPapelera(copia)
        #expect(!FileManager.default.fileExists(atPath: copia.path))
    }

    @Test func losProyectosNoSeAbrenComoCarpetas() throws {
        let b = Biblioteca(raiz: try carpetaTemporal())
        try b.crearProyecto("Búho")
        let arbol = b.arbol()
        #expect(arbol.count == 1)
        #expect(arbol[0].tipo == .proyecto && arbol[0].hijos == nil)
    }
}

// MARK: - Cachés

@Suite("Cachés con límite")
struct PruebasCache {
    @Test func laCacheDeDiscoNoPasaDelLimite() throws {
        let c = CacheDisco(carpeta: try carpetaTemporal(), limiteBytes: 10_000)
        for i in 0..<30 { c.guardar(Data(repeating: UInt8(i), count: 1_000), clave: "k\(i)") }
        #expect(c.tamanoActual() <= 10_000)
        #expect(c.datos("k29") != nil)        // lo más reciente se queda
        #expect(c.datos("k0") == nil)         // lo más antiguo se va
        c.limiteBytes = 2_000
        #expect(c.tamanoActual() <= 2_000)
        c.vaciar()
        #expect(c.tamanoActual() == 0)
    }

    @Test func imagenesReducidasYLiberadas() throws {
        let carpeta = try carpetaTemporal()
        let paquete = try PaqueteProyecto.crear(en: carpeta.appendingPathComponent("F.gubia"))
        let img = try paquete.importarImagen(pngDePrueba(ancho: 3000, alto: 2000))
        let cache = CacheImagenes(disco: CacheDisco(carpeta: carpeta.appendingPathComponent("cache"), limiteBytes: 50_000_000))
        let lado = CacheImagenes.escalon(para: 700, original: img.pixeles)
        #expect(lado == 1024)
        let reducida = cache.cargar(huella: img.huella, original: paquete.urlImagen(img.huella)!, lado: lado, grupo: "F")
        #expect(reducida?.width == 1024)
        #expect(cache.enMemoria(huella: img.huella, lado: lado) != nil)
        cache.liberar(grupo: "F")
        #expect(cache.enMemoria(huella: img.huella, lado: lado) == nil)
        #expect(CacheImagenes.escalon(para: 5000, original: CGSize(width: 800, height: 600)) == 800)
    }
}

// MARK: - Actualizaciones

@Suite("Actualizaciones")
struct PruebasActualizaciones {
    @Test func compararVersiones() {
        #expect(NumeroVersion("v2")! > NumeroVersion("1")!)
        #expect(NumeroVersion("1.10")! > NumeroVersion("1.9")!)
        #expect(NumeroVersion("2.0")! == NumeroVersion("2")!)
        #expect(NumeroVersion("hola") == nil)
    }

    static func json(tag: String, adjuntos: Bool = true) -> Data {
        let assets = adjuntos ? """
        [{"name":"Gubia.zip","browser_download_url":"https://example.com/Gubia.zip"},
         {"name":"Gubia.zip.sha256","browser_download_url":"https://example.com/Gubia.zip.sha256"}]
        """ : "[]"
        return Data("""
        {"tag_name":"\(tag)","name":"Versión \(tag)","body":"- Arreglado el zoom","draft":false,"prerelease":false,"assets":\(assets)}
        """.utf8)
    }

    @Test func detectaVersionNueva() throws {
        let a = try ComprobadorActualizaciones.interpretar(Self.json(tag: "v2"), versionActual: "1")
        #expect(a?.version == "2")
        #expect(a?.novedades == "- Arreglado el zoom")
        #expect(try ComprobadorActualizaciones.interpretar(Self.json(tag: "v1"), versionActual: "1") == nil)
        #expect(try ComprobadorActualizaciones.interpretar(Self.json(tag: "v3", adjuntos: false), versionActual: "1") == nil)
    }

    @Test func unaVezAlDia() {
        let ahora = Date()
        #expect(ComprobadorActualizaciones.tocaComprobar(ultima: nil, ahora: ahora))
        #expect(!ComprobadorActualizaciones.tocaComprobar(ultima: ahora.addingTimeInterval(-3600), ahora: ahora))
        #expect(ComprobadorActualizaciones.tocaComprobar(ultima: ahora.addingTimeInterval(-25 * 3600), ahora: ahora))
    }

    @Test func comprobadorConRedSimulada() async throws {
        var c = ComprobadorActualizaciones(repositorio: "usuario/gubia", versionActual: "1")
        c.descargar = { peticion in
            #expect(peticion.url?.absoluteString == "https://api.github.com/repos/usuario/gubia/releases/latest")
            return (Self.json(tag: "v5"), HTTPURLResponse(url: peticion.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        #expect(try await c.comprobar()?.version == "5")
    }

    @Test func sumaDeControl() {
        let datos = Data("gubia".utf8)
        #expect(!InstaladorActualizaciones.sumaCorrecta(datos, texto: "d6b2a8f6d2b6e8d0"))
        let real = InstaladorActualizacionesPruebas.sha(datos)
        #expect(InstaladorActualizaciones.sumaCorrecta(datos, texto: "\(real)  Gubia.zip\n"))
    }

    @Test func scriptDeSustitucion() {
        let s = InstaladorActualizaciones.scriptSustitucion(nueva: URL(fileURLWithPath: "/tmp/n/Gubia.app"),
                                                           instalada: URL(fileURLWithPath: "/Applications/Gubia.app"), pid: 42)
        #expect(s.contains("kill -0 42"))
        #expect(s.contains("open '/Applications/Gubia.app'"))
    }
}

import CryptoKit
enum InstaladorActualizacionesPruebas {
    static func sha(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }
}

// MARK: - Actualizaciones contra GitHub de verdad (solo con GUBIA_RED=1)

@Suite("Actualizaciones en GitHub (red)", .enabled(if: ProcessInfo.processInfo.environment["GUBIA_RED"] != nil))
struct PruebasActualizacionesRed {
    /// Simula una Gubia "versión 0": debe encontrar la última publicada, descargarla y validarla.
    @Test func descargaYValidaLaUltimaVersion() async throws {
        let raiz = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let repo = try String(contentsOf: raiz.appendingPathComponent("REPOSITORIO"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let a = try #require(try await ComprobadorActualizaciones(repositorio: repo, versionActual: "0").comprobar())
        let app = try await InstaladorActualizaciones().preparar(a, versionActual: "0")
        #expect(FileManager.default.fileExists(atPath: app.appendingPathComponent("Contents/MacOS/Gubia").path))
        print("Versión publicada: \(a.version)\nNovedades:\n\(a.novedades)")
    }
}
