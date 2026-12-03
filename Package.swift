// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Orbit",
  platforms: [.macOS("26.0")],
  products: [.library(name: "OrbitCore", targets: ["OrbitCore"])],
  targets: [
    .target(name: "OrbitCore"),
    .executableTarget(name: "Orbit", dependencies: ["OrbitCore"]),
    .testTarget(name: "OrbitCoreTests", dependencies: ["OrbitCore"]),
  ]
)
