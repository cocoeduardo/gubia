// swift-tools-version: 6.0
import PackageDescription

// Gubia se divide en dos partes:
//  - GubiaCore: lógica pura (modelo, guardado, cachés, actualizaciones). Sin interfaz. Tiene tests.
//  - Gubia: la aplicación (SwiftUI + AppKit). Usa GubiaCore.
let settings: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "Gubia",
    platforms: [.macOS("27.0")],
    products: [
        .executable(name: "Gubia", targets: ["Gubia"])
    ],
    targets: [
        .target(name: "GubiaCore", swiftSettings: settings),
        .executableTarget(name: "Gubia", dependencies: ["GubiaCore"], swiftSettings: settings),
        .testTarget(name: "GubiaCoreTests", dependencies: ["GubiaCore"], swiftSettings: settings)
    ]
)
