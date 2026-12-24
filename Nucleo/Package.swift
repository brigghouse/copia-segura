// swift-tools-version: 5.9
import PackageDescription

// Lógica de Trasluz, sin interfaz. Sin dependencias de terceros y sin red.
let package = Package(
    name: "Nucleo",
    defaultLocalization: "es",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "Nucleo", targets: ["Nucleo"])
    ],
    targets: [
        .target(
            name: "Nucleo",
            swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
        ),
        .testTarget(
            name: "NucleoTests",
            dependencies: ["Nucleo"],
            swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
        )
    ]
)
