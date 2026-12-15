import AppKit
import GubiaCore
import Observation

/// Busca actualizaciones en GitHub una vez al día y, si hay, muestra el aviso con las novedades.
/// El repositorio se configura en Info.plist (clave GubiaRepositorio = "usuario/repositorio").
@MainActor @Observable
final class ControladorActualizaciones {
    enum Estado: Equatable { case inactivo, buscando, descargando, error(String), alDia }

    var disponible: ActualizacionDisponible?
    var estado: Estado = .inactivo

    @ObservationIgnored private let ajustes: Ajustes
    @ObservationIgnored private var temporizador: Timer?

    init(ajustes: Ajustes) { self.ajustes = ajustes }

    static var versionActual: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static var repositorio: String? {
        (Bundle.main.object(forInfoDictionaryKey: "GubiaRepositorio") as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Solo se puede actualizar si la app está instalada como .app (no al ejecutarla desde Xcode o swift run).
    static var puedeActualizar: Bool { repositorio != nil && Bundle.main.bundleURL.pathExtension == "app" }

    func empezar() {
        comprobarSiToca()
        temporizador = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.comprobarSiToca() }
        }
    }

    func comprobarSiToca() {
        guard ajustes.buscarActualizaciones,
              ComprobadorActualizaciones.tocaComprobar(ultima: ajustes.ultimaComprobacion) else { return }
        Task { await comprobar(manual: false) }
    }

    func comprobar(manual: Bool) async {
        guard Self.puedeActualizar, let repo = Self.repositorio else {
            if manual { estado = .error("Las actualizaciones solo funcionan con la app instalada.") }
            return
        }
        estado = .buscando
        do {
            let encontrada = try await ComprobadorActualizaciones(repositorio: repo, versionActual: Self.versionActual).comprobar()
            ajustes.ultimaComprobacion = Date()
            if let encontrada, manual || ajustes.versionOmitida != encontrada.version {
                disponible = encontrada
            }
            estado = encontrada == nil ? .alDia : .inactivo
        } catch {
            estado = manual ? .error("No se pudo comprobar: \(error.localizedDescription)") : .inactivo
        }
    }

    func omitir() {
        ajustes.versionOmitida = disponible?.version
        disponible = nil
    }

    /// Descarga, comprueba y cambia la app. Antes de cerrar se guarda el proyecto abierto.
    func instalar(antesDeCerrar: @escaping () -> Void) async {
        guard let a = disponible else { return }
        estado = .descargando
        do {
            let nueva = try await InstaladorActualizaciones().preparar(a, versionActual: Self.versionActual)
            antesDeCerrar()
            try InstaladorActualizaciones.lanzarSustitucion(nueva: nueva, instalada: Bundle.main.bundleURL)
            NSApp.terminate(nil)
        } catch {
            estado = .error(error.localizedDescription)
        }
    }
}
