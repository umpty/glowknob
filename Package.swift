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
    .executable(
      name: "glowknob",
      targets: ["GlowknobApp"]
    )
  ],
  targets: [
    .target(
      name: "GlowknobCore",
      swiftSettings: settings
    ),
    .target(
      name: "GlowknobInterface",
      dependencies: ["GlowknobCore"],
      swiftSettings: settings
    ),
    .target(
      name: "GlowknobSystem",
      dependencies: ["GlowknobCore", "GlowknobInterface"],
      swiftSettings: settings
    ),
    .executableTarget(
      name: "GlowknobApp",
      dependencies: ["GlowknobCore", "GlowknobInterface", "GlowknobSystem"],
      swiftSettings: settings
    ),
    .testTarget(
      name: "GlowknobTests",
      dependencies: ["GlowknobCore", "GlowknobInterface"],
      swiftSettings: settings
    ),
    .testTarget(
      name: "GlowknobSystemTests",
      dependencies: ["GlowknobCore", "GlowknobInterface", "GlowknobSystem", "GlowknobApp"],
      swiftSettings: settings
    ),
  ],
  swiftLanguageModes: [.v6]
)
