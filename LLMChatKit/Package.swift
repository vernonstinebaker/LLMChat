// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LLMChatKit",
    platforms: [.iOS(.v18), .macOS("26.0")],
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
