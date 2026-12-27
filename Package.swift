// swift-tools-version: 6.4

import PackageDescription

let settings: [SwiftSetting] = [
  .treatAllWarnings(as: .error),
  .strictMemorySafety(),
  .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("ImmutableWeakCaptures"),
  .enableUpcomingFeature("InferIsolatedConformances"),
  .enableUpcomingFeature("InternalImportsByDefault"),
  .enableUpcomingFeature("MemberImportVisibility"),
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
]

let package = Package(
  name: "glowknob",
  platforms: [.macOS(.v15)],
  products: [
    .library(
      name: "Glowknob",
      targets: ["Glowknob"]
    ),
    .executable(
      name: "glowknob",
      targets: ["GlowknobCLI"]
    ),
  ],
  dependencies: [
    .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.2"),
    .package(url: "https://github.com/apple/swift-system", from: "1.9.1"),
  ],
  targets: [
    .target(
      name: "Glowknob",
      swiftSettings: settings
    ),
    .executableTarget(
      name: "GlowknobCLI",
      dependencies: [
        "Glowknob",
        .product(name: "ArgumentParser", package: "swift-argument-parser"),
        .product(name: "SystemPackage", package: "swift-system"),
      ],
      swiftSettings: settings
    ),
    .testTarget(
      name: "GlowknobTests",
      dependencies: ["Glowknob"],
      swiftSettings: settings
    ),
    .testTarget(
      name: "GlowknobCLITests",
      dependencies: ["GlowknobCLI"],
      swiftSettings: settings
    ),
  ],
  swiftLanguageModes: [.v6]
)
