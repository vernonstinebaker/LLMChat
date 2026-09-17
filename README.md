# LLMChat

A multi-platform (iOS + Mac) SwiftUI chat client backed by `LLMChatKit` — a reusable,
UI-free Swift library for streaming conversations with OpenAI-compatible endpoints,
Anthropic, and Gemini, including agent-style tool calling over MCP and local workspace
tools.

## Architecture

```
LLMChat/
├── LLMChatKit/            Swift Package — pure Foundation + Swift Concurrency (no SwiftUI/UIKit)
│   └── Sources/LLMChatKit/
│       ├── Models/        ChatMessage, ChatCompletionRequest, Tool, JSONValue
│       ├── Providers/     ChatProvider seam + OpenAI-compatible / Anthropic / Gemini SSE providers
│       ├── Runtime/       ChatRuntime, AgentRuntime tool loop, ToolCatalog / ToolExecutor seams
│       ├── MCP/           MCP client (HTTP + macOS stdio transports), tool catalog/executor bridges
│       └── ViewModels/    ChatViewModel, AssistantStreamState (streaming + reasoning handling)
├── LLMChatApp/            App target (SwiftUI, MVVM with @Observable)
│   ├── AppState.swift     Config, providers, runtime composition, conversation lifecycle
│   ├── Models/            SwiftData records, credential vault, workspace tools, project context
│   ├── Services/          ConversationStore (SwiftData), KeychainStore (single-item vault)
│   └── Views/             Chat, history/sidebar, model picker, settings, MCP management,
│                          macOS inspector panes (Integrations / Parameters / Trace)
├── LLMChatTests/          Unit / Integration / UI suites (iOS) + macOS unit/integration scheme
└── project.yml            XcodeGen spec — the .xcodeproj is generated, never edited
```

Key seams: `ChatProvider` (never pass concrete providers into views), `ChatRuntime` /
`AgentRuntime` (orchestration), `ToolCatalog` / `ToolExecutor` (MCP + local workspace tools
compose through these). See `AGENTS.md` for the full architecture rules.

## Features

- Three providers with SSE streaming, reasoning/thinking content, and structured tool calling
- Agent loop (`AgentRuntime`) with external MCP tools (HTTP + stdio) and sandboxed local
  workspace tools (`read_file`, `list_files`, `search_files`, `write_file`, `edit_file`)
- SwiftData conversation history with per-conversation model, MCP activation, project context,
  and tool toggles; API keys in a single keychain vault item (one unlock per launch)
- Live, per-provider model catalogs: the picker refreshes before selection, hides stale favorites,
  and repairs an unavailable conversation model within that conversation's provider profile
- Provider settings expose add, edit, and delete controls on both iOS and macOS, while preserving
  a valid active provider when one is removed
- MCP settings discover tools by server, group proxied tool names by prefix, use a consistent
  server/tree hierarchy with tool counts and management actions, keep expanded definitions in a
  bounded scrollable region, expand or collapse every server and group at once, and search tool
  names and descriptions across groups
- macOS NavigationSplitView shell with inspector panes (Integrations / Parameters / Agent Trace),
  code-aware rendering, collapsible thinking bubbles, live tool activity UI

## Development

```bash
xcodegen generate          # after changing project.yml

# Quality gates (see AGENTS.md for the full list)
swiftlint --strict
swiftformat --lint LLMChatKit/Sources LLMChatApp

# iOS tests (unit + integration + UI)
xcodebuild test -project LLMChat.xcodeproj -scheme LLMChat \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'

# macOS tests (unit + integration + UI)
xcodebuild test -project LLMChat.xcodeproj -scheme LLMChat-Mac \
  -destination 'platform=macOS'
```

## Releasing

Version and build number live in `project.yml` (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`);
regenerate the project after changing them. macOS ships unsigned by design
(`CODE_SIGNING_ALLOWED[sdk=macosx*]: NO`), so each installed copy is ad-hoc re-signed.

```bash
# 1. Bump MARKETING_VERSION / CURRENT_PROJECT_VERSION in project.yml, then:
xcodegen generate

# 2. macOS release build
xcodebuild -project LLMChat.xcodeproj -scheme LLMChat-Mac -configuration Release \
  -derivedDataPath /tmp/rel-mac build

# 3. Install on each Mac (examples: this machine, then a MacBook Air)
rsync -a --delete /tmp/rel-mac/Build/Products/Release/LLMChat.app/ /Applications/LLMChat.app/
rsync -a --delete /tmp/rel-mac/Build/Products/Release/LLMChat.app/ \
  a MacBook Air.example.com:/Applications/LLMChat.app/

# 4. Ad-hoc re-sign and verify on each machine (the build ships without a bundle seal)
codesign --force --deep -s - /Applications/LLMChat.app && codesign -v /Applications/LLMChat.app
```

iOS has no distribution pipeline yet: a device build needs a provisioning profile for
`plus.agility.llmchat` (see PLAN.md), so verify the iOS Release configuration with
`-destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'` until one exists.

## Roadmap

`PLAN.md` is the authoritative, phase-by-phase execution checklist (with a progress ledger so
any session can resume). Completed phases: LLMChatKit + providers, SwiftData history, cloud
providers, MCP tool calling, macOS redesign, agent runtime, the PiChat borrow set (code-aware
rendering, tool UX, trace view, project context, workspace tools), macOS test gates, and the
iOS 27 SDK adoption.

## Requirements

- Xcode 27 / SDK 27 (iOS 27 + macOS 27 deployment targets)
- XcodeGen (`xcodegen generate` builds the .xcodeproj from `project.yml`)
- An llmserverplus instance (or any OpenAI-compatible endpoint) for OpenAI-compatible chats;
  Anthropic / Gemini API keys for direct cloud providers
