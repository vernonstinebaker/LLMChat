# LLMChat — Implementation Plan

## Phase 1 — LLMChatKit Library

**Goal**: Standalone Swift package containing all chat logic. Zero UIKit/SwiftUI dependency.

### Deliverables
- `ChatMessage` — codable message model (role/content/reasoningContent/id)
- `ModelInfo` — codable model descriptor
- `ChatCompletionRequest` — request payload for the OpenAI `/chat/completions` API
- `TokenCount` — prompt/completion/total token counts
- `AssistantStreamState` — tracks live reasoning + content chunks during streaming
- `ThinkingContentExtractor` — extracts `<think>...</think>` from model output
- `ChatProvider` protocol — `func chatStream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error>`
- `OpenAICompatibleProvider` — HTTP SSE client implementing `ChatProvider`
- `ChatViewModel` — `@MainActor @Observable` ViewModel; takes `any ChatProvider` to send

### Test coverage (Phase 1)
- Unit: ThinkingContentExtractor, AssistantStreamState, ChatViewModel (with MockChatProvider)
- Unit: OpenAICompatibleProvider (MockURLProtocol)
- Integration: ChatStreamIntegrationTests (MockLLMServer / NWListener)

---

## Phase 2 — App Shell

**Goal**: Minimal but usable standalone iOS app.

### Deliverables
- `LLMChatApp` — `@main` entry point
- `AppState` — persists provider URL + auth token in UserDefaults; loads model list
- `ChatView` — full chat UI adapted from llmservercontrol's ChatPlaygroundView
- `SettingsView` — configure endpoint URL and auth token

### Test coverage (Phase 2)
- UI tests: send flow, new-conversation button, settings sheet

---

## Phase 3 — History Persistence (Planned)

- SwiftData-backed conversation history
- `ConversationStore` in LLMChatKit
- History list view in the app

---

## Phase 4 — Direct Cloud Providers (Planned)

- `AnthropicProvider` implementing `ChatProvider`
- `GeminiProvider` implementing `ChatProvider`
- KeychainStore for API keys

---

## Phase 5 — Client-side MCP (Planned)

- Only needed when direct cloud providers are used (no llmserverplus proxy)
- `MCPClientProvider` wrapper around `OpenAICompatibleProvider` with tool loop

---

## Quality Gates (all phases)

```
swiftlint --strict
swiftformat --lint LLMChatKit/Sources LLMChatApp
periphery scan
xcodebuild test -project LLMChat.xcodeproj -scheme LLMChat \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
```

All gates must be green before committing each phase.
