// swift-tools-version: 6.0
import PackageDescription
let package = Package(
  name: "DragSpike",
  platforms: [.macOS("26.0")],
  targets: [.executableTarget(name: "DragSpike")],
  swiftLanguageModes: [.v5]
)
