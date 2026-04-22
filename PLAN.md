# LLMChat — Implementation Plan

## Phase 1 — LLMChatKit Library ✅ (commit dad1022)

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

### Test coverage
- Unit: ThinkingContentExtractor, AssistantStreamState, ChatViewModel (with MockChatProvider)
- Unit: OpenAICompatibleProvider (MockURLProtocol)
- Integration: ChatStreamIntegrationTests (MockLLMServer / NWListener)

---

## Phase 2 — App Shell ✅ (commit 43675e1)

**Goal**: Minimal but usable standalone iOS app.

### Deliverables
- `LLMChatApp` — `@main` entry point
- `AppState` — persists provider URL + auth token in UserDefaults; loads model list
- `ChatView` — full chat UI adapted from llmservercontrol's ChatPlaygroundView
- `SettingsView` — configure endpoint URL and auth token

### Test coverage
- UI tests: send flow, new-conversation button, settings sheet

---

## Phase 3 — Native macOS Support ✅ (commit a0b19c6)

**Goal**: Run as a native macOS app (not Mac Catalyst) alongside iOS/iPadOS.

### Deliverables
- XcodeGen `project.yml` updated with macOS destination and platform conditionals
- `#if os(iOS)` guards for iOS-only APIs throughout views
- `NSPasteboard` support alongside `UIPasteboard`

---

## Phase 4 — History Persistence ✅ (commit 38b17b9)

**Goal**: SwiftData-backed conversation history.

### Deliverables
- `ConversationRecord` + `MessageRecord` SwiftData models
- `ConversationStore` — CRUD operations on conversations
- `ConversationHistoryView` — browse, load, and delete past conversations
- `AppState` integration — auto-save on stream end, auto-title from first message

---

## Phase 5 — Direct Cloud Providers 🔄 (in progress)

**Goal**: Chat directly with Anthropic and Google Gemini without a proxy server.

### Deliverables
- `AnthropicProvider` — SSE streaming against `api.anthropic.com`
- `GeminiProvider` — SSE streaming against `generativelanguage.googleapis.com`
- `KeychainStore` — secure API key storage
- `ProviderType` enum in `AppState` with backward-compatible `ServerConnectionConfig` decoding
- `SettingsView` — provider picker, conditional API key fields

---

## Phase 6 — Client-side MCP (Planned)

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
