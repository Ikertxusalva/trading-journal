// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Ritmo",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        // An xtool project should contain exactly one library product,
        // representing the main app.
        .library(
            name: "Ritmo",
            targets: ["Ritmo"]
        ),
    ],
    targets: [
        .target(
            name: "Ritmo",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Capturas de pantalla para revisar el diseño (no forman parte de la app).
        .testTarget(
            name: "RitmoTests",
            dependencies: ["Ritmo"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
