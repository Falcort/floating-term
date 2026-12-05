// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "GlassTerm",
  platforms: [.macOS(.v26)],
  dependencies: [
    .package(url: "https://github.com/migueldeicaza/SwiftTerm", exact: "1.99.5")
  ],
  targets: [
    .executableTarget(
      name: "GlassTerm",
      dependencies: [.product(name: "SwiftTerm", package: "SwiftTerm")]
    ),
    .testTarget(name: "GlassTermTests", dependencies: ["GlassTerm"]),
  ]
)
