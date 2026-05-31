// swift-tools-version: 6.0

import PackageDescription

let package = Package(
  name: "Teleport",
  platforms: [.iOS(.v17)],
  products: [
    .library(name: "Teleport", targets: ["Teleport"]),
  ],
  targets: [
    .target(name: "Teleport"),
    .testTarget(name: "TeleportTests", dependencies: ["Teleport"]),
  ]
)
