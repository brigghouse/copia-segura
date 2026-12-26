// swift-tools-version: 5.9
import PackageDescription

// Lógica de Trasluz, sin interfaz. Sin dependencias de terceros y sin red.
// Compila también en Linux (`swift test`): lo que necesita Core Graphics, ImageIO o Vision
// va entre `#if canImport(...)`.
let package = Package(
    name: "Nucleo",
    defaultLocalization: "es",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "Nucleo", targets: ["Nucleo"])
    ],
    targets: [
        .target(
            name: "Nucleo",
            resources: [
                .process("Recursos/Datos"),
                .process("Recursos/Muestras")
            ],
            swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
        ),
        .testTarget(
            name: "NucleoTests",
            dependencies: ["Nucleo"],
            swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
        )
    ]
)
