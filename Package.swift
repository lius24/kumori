// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Kumori",
  platforms: [.macOS("26.0")],
  products: [.library(name: "KumoriCore", targets: ["KumoriCore"])],
  targets: [
    .target(name: "KumoriCore"),
    .executableTarget(name: "Kumori", dependencies: ["KumoriCore"]),
    .testTarget(name: "KumoriCoreTests", dependencies: ["KumoriCore"]),
  ]
)
