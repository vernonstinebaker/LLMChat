# AGENTS.md — Guidance for AI Coding Agents

## Project identity
- Repo: `vds/LLMChat` on `orangepi:3000`
- Bundle ID prefix: `plus.agility`
- Swift 6, iOS 26 deployment target
- DEVELOPMENT_TEAM: `5UA94R9MZH`

## Code style
- Identical settings to `llmservercontrol`: `.swiftlint.yml` + `.swiftformat`
- MVVM with `@Observable` (not ObservableObject)
- All `@Observable` ViewModels are `@MainActor`
- `public` on all LLMChatKit types (it is a library)
- No force-unwraps (`!`) except in test fixtures (`try!`/`!` on static test data)

## Architecture rules
1. **LLMChatKit has zero SwiftUI/UIKit imports** — pure Foundation + Swift Concurrency
2. **ChatProvider protocol is the central seam** — never pass `OpenAICompatibleProvider` directly into views
3. **AppState lives in LLMChatApp, not LLMChatKit** — only the app knows about persisted config
4. **ChatViewModel.send(provider:)** — takes `any ChatProvider`, not a concrete type
5. **Test targets include LLMChatApp sources** (minus `@main`) so `@testable import LLMChat` works

## TDD workflow
1. Write failing test (red) — compile must fail or assertion must fail
2. Write minimal implementation (green)
3. Refactor — run quality gates

## Quality gates (run before every commit)
```bash
swiftlint --strict
swiftformat --lint LLMChatKit/Sources LLMChatApp
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
```

## Commit conventions
- One commit per phase after all gates pass
- Format: `phase N: <summary>`
- Push to `orangepi:3000` with `git push origin main`

## Test server safety
The `MockLLMServer` (NWListener-based) **must never** bind to port 5801 (production).
Default test port is random (pass `onPort: 0`). Never hard-code a port in tests.

## Key reference files
- `llmservercontrol/project.yml` — XcodeGen pattern to mirror
- `llmservercontrol/LLMServerControl/Services/APIClient.swift` — SSE streaming pattern
- `llmservercontrol/LLMServerControlTests/Helpers/MockServer.swift` — NWListener mock pattern
- `llmservercontrol/LLMServerControl/ViewModels/ChatViewModel.swift` — ViewModel logic to adapt
