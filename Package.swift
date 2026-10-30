// swift-tools-version: 5.9

// Finanzmappe – native macOS-App für die persönliche Finanzplanung.
// Gebaut wird automatisch auf GitHub (siehe .github/workflows/build.yml).
// Lokal: `sh scripts/build-app.sh` oder Package.swift in Xcode öffnen.

import PackageDescription

let package = Package(
    name: "Finanzmappe",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "Finanzmappe",
            path: "Sources/Finanzmappe"
        ),
        .testTarget(
            name: "FinanzmappeTests",
            dependencies: ["Finanzmappe"],
            path: "Tests/FinanzmappeTests"
        )
    ]
)
