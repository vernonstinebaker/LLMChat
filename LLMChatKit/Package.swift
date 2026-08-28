// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LLMChatKit",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "LLMChatKit", targets: ["LLMChatKit"]),
    ],
    targets: [
        .target(
            name: "LLMChatKit",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
