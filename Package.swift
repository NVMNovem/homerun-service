// swift-tools-version: 6.0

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
        // Pinned to the branches that add the runner endpoints and the homerunRunner preset until
        // they are released; switch to version requirements then.
        .package(url: "https://github.com/NVMNovem/github-access-vapor.git", branch: "claude/project-thread-02618k"),
        .package(url: "https://github.com/NVMNovem/github-access-api.git", branch: "claude/project-thread-02618k"),
    ],
    targets: [
        .target(
            name: "HomerunService",
            dependencies: [
                .product(name: "Vapor", package: "vapor"),
                .product(name: "GitHubAccessVapor", package: "github-access-vapor"),
                .product(name: "GitHubAccessModels", package: "github-access-api"),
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
