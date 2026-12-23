// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AlbumsCore",
    platforms: [.macOS(.v14), .watchOS(.v10)],
    products: [.library(name: "AlbumsCore", targets: ["AlbumsCore"])],
    targets: [
        .target(name: "AlbumsCore"),
        .testTarget(name: "AlbumsCoreTests", dependencies: ["AlbumsCore"], resources: [.copy("Fixtures")])
    ]
)
