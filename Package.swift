// swift-tools-version:5.10
import PackageDescription

let targets: [Target] = [
    .target(name: "CCabure", publicHeadersPath: "include"),
    .target(name: "CabureCore", dependencies: ["CCabure"]),
    .target(name: "CabureUI", dependencies: ["CabureCore"], resources: [.copy("Resources")]),
    .target(name: "CaburePro", dependencies: ["CabureUI", "CabureCore"], path: "Pro/Sources/CaburePro",
            resources: [.copy("Resources")]),
    .executableTarget(name: "CabureApp", dependencies: ["CabureUI", "CaburePro"]),
    .executableTarget(name: "cabure", dependencies: ["CabureCore"]),
    .testTarget(name: "CabureCoreTests", dependencies: ["CabureCore", "CCabure"]),
    .testTarget(name: "CabureUITests", dependencies: ["CabureUI", "CabureCore"]),
    .testTarget(name: "CabureProTests", dependencies: ["CaburePro", "CabureUI", "CabureCore"], path: "Pro/Tests/CabureProTests")
]

let package = Package(
    name: "Cabure",
    platforms: [.macOS(.v14)],
    products: [.library(name: "CabureCore", targets: ["CabureCore"]), .library(name: "CabureUI", targets: ["CabureUI"]), .executable(name: "cabure", targets: ["cabure"])],
    targets: targets,
    swiftLanguageVersions: [.v5]
)
