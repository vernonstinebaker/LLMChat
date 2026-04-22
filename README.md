# LLMChat

A standalone iOS chat application backed by LLMChatKit — a reusable Swift library for streaming
conversations with any OpenAI-compatible LLM endpoint.

## Architecture

```
LLMChat/
├── LLMChatKit/          Swift Package — pure library, no UIKit/SwiftUI dependency
│   └── Sources/LLMChatKit/
│       ├── Models/      ChatMessage, ModelInfo, ChatCompletionRequest, TokenCount
│       ├── Providers/   ChatProvider protocol + OpenAICompatibleProvider
│       └── ViewModels/  ChatViewModel, AssistantStreamState
├── LLMChatApp/          iOS app target (SwiftUI)
└── LLMChatTests/        Unit / Integration / UI test suites
```

## Phases

| Phase | Scope | Status |
|-------|-------|--------|
| 1 | LLMChatKit library — models, ChatProvider, OpenAICompatibleProvider, ChatViewModel | ✅ |
| 2 | LLMChatApp shell — AppState, ChatView, SettingsView | ✅ |
| 3 | Chat history persistence (Core Data / SwiftData) | Planned |
| 4 | Direct cloud provider connections (OpenAI, Anthropic, Gemini) | Planned |
| 5 | Client-side MCP tool execution | Planned |

## Development

```bash
# Generate Xcode project
xcodegen generate

# Lint
swiftlint --strict

# Format check
swiftformat --lint LLMChatKit/Sources LLMChatApp

# Build + test
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
```

## Requirements

- Xcode 26+
- iOS 26 simulator
- An llmserverplus instance (or any OpenAI-compatible endpoint)
