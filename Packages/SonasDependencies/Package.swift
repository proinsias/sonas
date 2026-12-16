// swift-tools-version: 5.10
import PackageDescription

/// Single source of truth for third-party dependencies. project.yml links this local package,
/// and Dependabot reads this manifest (it cannot parse XcodeGen specs).
let package = Package(
    name: "SonasDependencies",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SonasDependencies", targets: ["SonasDependencies"])
    ],
    dependencies: [
        .package(url: "https://github.com/google/GoogleSignIn-iOS", exact: "10.1.0")
    ],
    targets: [
        .target(
            name: "SonasDependencies",
            dependencies: [
                .product(name: "GoogleSignIn", package: "GoogleSignIn-iOS")
            ]
        )
    ]
)
