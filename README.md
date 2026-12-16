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
│       ├── Providers/     ChatProvider seam, shared ProviderHTTP transport, typed per-provider SSE parsing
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
└── LLMChat.xcodeproj      JSON project.xcproj (source of truth)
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
# Quality gates (see AGENTS.md for the full list)
make lint        # swiftlint --strict + swiftformat --lint
make check       # build macOS + iOS Simulator
make test        # macOS + iOS unit/integration tests
make test-ui     # iOS UI tests
make dead-code   # Periphery over iOS + macOS index stores (Scripts/periphery-isolated.sh)

# iOS tests (unit + integration + UI)
xcodebuild test -project LLMChat.xcodeproj -scheme LLMChat \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'

# macOS tests (unit + integration + UI)
xcodebuild test -project LLMChat.xcodeproj -scheme LLMChat-Mac \
  -destination 'platform=macOS'
```

## Releasing

`Scripts/release.sh mac` Developer ID signs, notarizes, and staples the macOS app;
`Scripts/release.sh ios <udid>` builds and installs on a paired device. Signing values
(team, identity, notary profile) are read from `~/Config/Local.xcconfig`, never committed.
The manual steps below are the underlying commands.

### 1. Bump the version

The version lives in **`LLMChatApp/Resources/Info.plist`** — `CFBundleShortVersionString`
(marketing) and `CFBundleVersion` (build). The target sets `GENERATE_INFOPLIST_FILE: NO` with a
static `Info.plist`, so editing only `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` ships the old
number. Update the plist itself when releasing.

The build number must increase for a device install to replace the previous build
(0.1.0/1 → 0.1.1/2).

### 2. macOS

The project builds unsigned by default (`CODE_SIGNING_ALLOWED[sdk=macosx*]: NO`); releases
override that with the Developer ID identity, hardened runtime, and
`CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO` (otherwise notarization rejects `get-task-allow`).
Do not ad-hoc re-sign released copies.

```bash
xcodebuild -project LLMChat.xcodeproj -scheme LLMChat-Mac -configuration Release \
  -derivedDataPath /tmp/rel-mac build

rsync -a --delete /tmp/rel-mac/Build/Products/Release/LLMChat.app/ /Applications/LLMChat.app/
codesign --force --deep -s - /Applications/LLMChat.app && codesign -v /Applications/LLMChat.app
```

### 3. iOS device

Build against a paired physical device (not `generic/platform=iOS`). Leave signing automatic with your development team set in the project. If the device is new to the profile, add `-allowProvisioningUpdates -allowProvisioningDeviceRegistration`.

```bash
xcrun devicectl list devices

xcodebuild -project LLMChat.xcodeproj -scheme LLMChat -configuration Release \
  -destination "platform=iOS,id=<DEVICE_UDID>" \
  -derivedDataPath /tmp/rel-ios \
  CODE_SIGN_STYLE=Automatic build

xcrun devicectl device install app --device <DEVICE_UDID> \
  /tmp/rel-ios/Build/Products/Release-iphoneos/LLMChat.app
```

## Roadmap

`PLAN.md` is the authoritative, phase-by-phase execution checklist (with a progress ledger so
any session can resume). Completed phases: LLMChatKit + providers, SwiftData history, cloud
providers, MCP tool calling, macOS redesign, agent runtime, the PiChat borrow set (code-aware
rendering, tool UX, trace view, project context, workspace tools), macOS test gates, and the
iOS 27 SDK adoption.

## Requirements

- Xcode 27 / SDK 27 (iOS 27 + macOS 27 deployment targets)
- A local OpenAI-compatible endpoint (for example a locally served MLX model) for OpenAI-compatible chats;
  Anthropic / Gemini API keys for direct cloud providers

## License and support

This project is licensed under the MIT License (see LICENSE). The software is provided "as is", without warranty of any kind, including merchantability or fitness for a particular purpose. There is no guarantee of ongoing development, maintenance, or support.
