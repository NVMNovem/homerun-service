// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "homerun-service",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "homerun-service", targets: ["homerun-service"]),
        .library(name: "HomerunService", targets: ["HomerunService"]),
    ],
    dependencies: [
        .package(url: "https://github.com/vapor/vapor.git", from: "4.115.0"),
        // 1.5.0 adds the runner endpoints and workflow_job; 1.1.0 adds the homerunRunner preset.
        // 1.7.0 adds cancelling and re-running workflow runs (the watchdog's reroute).
        .package(url: "https://github.com/NVMNovem/github-access-vapor.git", from: "1.7.0"),
        .package(url: "https://github.com/NVMNovem/github-access-api.git", from: "1.1.0"),
        // The setup and privacy pages, rendered on the server.
        .package(url: "https://github.com/NVMNovem/swift-web-ui.git", from: "1.4.4"),
    ],
    targets: [
        .target(
            name: "HomerunService",
            dependencies: [
                .product(name: "Vapor", package: "vapor"),
                .product(name: "GitHubAccessVapor", package: "github-access-vapor"),
                .product(name: "GitHubAccessModels", package: "github-access-api"),
                .product(name: "SwiftWebUIStatic", package: "swift-web-ui"),
            ]
        ),
        .executableTarget(
            name: "homerun-service",
            dependencies: ["HomerunService", .product(name: "Vapor", package: "vapor")]
        ),
        .testTarget(
            name: "HomerunServiceTests",
            dependencies: [
                "HomerunService",
                .product(name: "VaporTesting", package: "vapor"),
                .product(name: "GitHubAccessVaporTesting", package: "github-access-vapor"),
            ]
        ),
    ]
)
