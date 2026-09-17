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

### 1. Bump the version

The version lives in **`LLMChatApp/Resources/Info.plist`** — `CFBundleShortVersionString`
(marketing) and `CFBundleVersion` (build). It is *not* derived from `project.yml`: the target
sets `GENERATE_INFOPLIST_FILE: NO` with a static `Info.plist`, so editing only
`MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` in `project.yml` ships the old number. Update both
files, keep them in sync, then regenerate:

```bash
xcodegen generate
```

The build number must increase for a device install to replace the previous build
(0.1.0/1 → 0.1.1/2).

### 2. macOS

Released unsigned by design (`CODE_SIGNING_ALLOWED[sdk=macosx*]: NO`), so each installed copy is
ad-hoc re-signed — without it `codesign -v` fails with "code has no resources but signature
indicates they must be present".

```bash
xcodebuild -project LLMChat.xcodeproj -scheme LLMChat-Mac -configuration Release \
  -derivedDataPath /tmp/rel-mac build

# install on each Mac (this machine, then a MacBook Air)
rsync -a --delete /tmp/rel-mac/Build/Products/Release/LLMChat.app/ /Applications/LLMChat.app/
rsync -a --delete /tmp/rel-mac/Build/Products/Release/LLMChat.app/ \
  a MacBook Air.example.com:/Applications/LLMChat.app/

# on each Mac: seal and verify
codesign --force --deep -s - /Applications/LLMChat.app && codesign -v /Applications/LLMChat.app
```

### 3. iOS device

The device is **`an iPhone`** (iPhone 17 Pro Max, UDID `00008150-00047C620A00401C`), paired to
this Mac. Confirm it before building:

```bash
xcrun devicectl list devices        # must show the device as "available (paired)"
```

Signing traps, in the order you will hit them:

- **Do not use `-destination 'generic/platform=iOS'`.** With no Apple Account signed into Xcode
  it fails with `No profiles for 'plus.agility.llmchat' were found`. Always build against the
  specific paired device.
- **`-allowProvisioningUpdates` cannot help** — it fails with `No Account for Team "5UA94R9MZH"`
  because this machine has no Xcode account (nothing under a `Xcode-Token` keychain entry).
- **What works is the personal-team wildcard profile**: team `KM3W5N4WXF`, `XC Wildcard`,
  UUID `eefe37f3-128c-4e90-85b4-b269d03d9a2e` (expires 2027-08-11, includes this iPhone).
  Pass the team override on the command line and leave signing *automatic* — the profile is
  Xcode managed, so `CODE_SIGN_STYLE=Manual` fails with "is Xcode managed, but signing settings
  require a manually managed profile".

```bash
# make sure the wildcard profile is in the standard location
cp ~/Library/Developer/Xcode/UserData/Provisioning\ Profiles/eefe37f3-128c-4e90-85b4-b269d03d9a2e.mobileprovision \
   ~/Library/MobileDevice/Provisioning\ Profiles/

xcodebuild -project LLMChat.xcodeproj -scheme LLMChat -configuration Release \
  -destination "platform=iOS,id=00008150-00047C620A00401C" \
  -derivedDataPath /tmp/rel-ios \
  CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM="" build

xcrun devicectl device install app --device 00008150-00047C620A00401C \
  /tmp/rel-ios/Build/Products/Release-iphoneos/LLMChat.app

xcrun devicectl device info apps --device 00008150-00047C620A00401C | grep -i llmchat
# → LLMChat  plus.agility.llmchat  <version>  <build>
```

If the wildcard profile is ever missing or expired, the recovery is to sign in to
Xcode → Settings → Accounts on this machine and let Xcode recreate it.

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
