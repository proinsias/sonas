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
    // The apps resolve packages from the generated Xcode workspace, which is not committed, so this
    // package's Package.resolved does not lock what they build with. GoogleSignIn's own dependencies are
    // therefore pinned here too, at the versions Package.resolved lists; Dependabot bumps each one. SwiftPM
    // may warn that the extra pins are not used by any target: they only fix versions.
    dependencies: [
        .package(url: "https://github.com/google/GoogleSignIn-iOS", exact: "10.1.0"),
        .package(url: "https://github.com/openid/AppAuth-iOS.git", exact: "3.1.0"),
        .package(url: "https://github.com/google/GTMAppAuth.git", exact: "6.1.0"),
        .package(url: "https://github.com/google/gtm-session-fetcher.git", exact: "5.3.1"),
        .package(url: "https://github.com/google/GoogleUtilities.git", exact: "8.1.6"),
        .package(url: "https://github.com/google/app-check.git", exact: "12.1.0"),
        .package(url: "https://github.com/google/interop-ios-for-google-sdks.git", exact: "101.0.0")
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
