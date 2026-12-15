import AppKit
import UniformTypeIdentifiers

/// Saca imágenes de lo que se arrastra o se pega: archivos del Finder, imágenes arrastradas desde
/// Safari/Chrome (datos, promesas de archivo o enlaces) y el portapapeles.
enum LectorImagenes {
    static let tiposArrastre: [NSPasteboard.PasteboardType] =
        [.fileURL, .URL, .png, .tiff, NSPasteboard.PasteboardType(UTType.jpeg.identifier)]
        + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

    private static let limiteDescarga = 60 * 1024 * 1024

    static func contieneImagen(_ pb: NSPasteboard) -> Bool {
        pb.canReadObject(forClasses: [NSURL.self, NSImage.self, NSFilePromiseReceiver.self], options: nil)
    }

    /// Devuelve los datos (bytes originales) de cada imagen encontrada.
    static func leer(_ pb: NSPasteboard) async -> [Data] {
        // 1. Archivos del Finder.
        let urls = (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        let imagenes = urls.filter { (UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image)) ?? false }
        if !imagenes.isEmpty { return imagenes.compactMap { try? Data(contentsOf: $0) } }

        // 2. Promesas de archivo (Chrome, Fotos…).
        if let promesas = pb.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil) as? [NSFilePromiseReceiver], !promesas.isEmpty {
            let datos = await recibir(promesas)
            if !datos.isEmpty { return datos }
        }

        // 3. Datos de imagen directos (Safari, capturas copiadas).
        for tipo in [NSPasteboard.PasteboardType.png, NSPasteboard.PasteboardType(UTType.jpeg.identifier), .tiff] {
            if let d = pb.data(forType: tipo) { return [d] }
        }

        // 4. Un enlace web a una imagen.
        if let web = (pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL])?.first(where: { $0.scheme?.hasPrefix("http") == true }),
           let (d, r) = try? await URLSession.shared.data(from: web),
           d.count < limiteDescarga, (r.mimeType ?? "").hasPrefix("image/") {
            return [d]
        }
        return []
    }

    private static func recibir(_ promesas: [NSFilePromiseReceiver]) async -> [Data] {
        let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("gubia-arrastre-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        var resultado: [Data] = []
        for promesa in promesas {
            let url: URL? = await withCheckedContinuation { c in
                var respondido = false   // una promesa puede traer varios archivos: nos quedamos con el primero
                promesa.receivePromisedFiles(atDestination: carpeta, options: [:], operationQueue: .main) { url, error in
                    guard !respondido else { return }
                    respondido = true
                    c.resume(returning: error == nil ? url : nil)
                }
            }
            if let url, let d = try? Data(contentsOf: url) { resultado.append(d) }
        }
        try? FileManager.default.removeItem(at: carpeta)
        return resultado
    }
}
