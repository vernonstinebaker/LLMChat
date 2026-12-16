# AGENTS.md — Guidance for AI Coding Agents

## Project identity
- Repo: `vds/LLMChat` (self-hosted remote)
- Bundle ID prefix: `plus.agility`
- Swift 6 language mode, strict concurrency
- Built with Xcode 27 / SDK 27; **iOS 27 and macOS 27 deployment targets**
- The app target also builds on macOS (`SUPPORTED_PLATFORMS` includes `macosx` — an iPad-style Mac build with `#if os(macOS)` enhancements)
- DEVELOPMENT_TEAM: `TEAMID`
- `.xcodeproj` uses the Xcode 27.2 JSON format (`project.xcproj`) — **edit it directly**, then run `xcprojformatter --update LLMChat.xcodeproj` (see "Xcode project file" below)

## Skills

Apple-published agent skills are installed in `~/.agents/skills/` (exported from Xcode 27 with `xcrun agent skills export`) and are auto-discovered by OpenCode. Load the relevant skill before working in its area — do not rely on training memory for these topics.

- **`swiftui-whats-new-27`** — SDK 27 SwiftUI changes. **Read before fixing any SwiftUI compile error after an SDK bump** — `@State` became a macro and the obvious fix is wrong (`references/state-macro.md`). Also `reorderable()` drag-to-reorder, `swipeActions()` outside `List`, toolbar overflow/visibility, `sheet(item:)` dialogs, `AsyncImage` caching.
- **`swiftui-specialist`** — Idiomatic SwiftUI — dataflow, `@Observable` invalidation, Environment/`@Entry`, animation, `ForEach`/`List` row identity, localization, soft-deprecated APIs.
- **`building-document-based-swiftui-applications`** — Document-based SwiftUI apps — `Document` protocol, `DocumentGroup`, `DocumentReader`/`DocumentWriter`, `FileWrapper`, package documents, undo registration (autosave does not work without it), migration off `FileDocument`/`ReferenceFileDocument`.
- **`uikit-app-modernization`** — UIKit multi-window modernization — `UIScreen.main`, `interfaceOrientation`, app/scene lifecycle, safe-area inset updates.
- **`device-interaction`** — Verify UI on device or simulator — screenshots, UI hierarchy, touch interactions. Use when asked to confirm a UI change actually works.
- **`modernize-tests`** — Modernize tests — migrate XCTest to Swift Testing and adopt current patterns (`@Suite`, `@Test`, `#expect`).
- **`audit-xcode-security-settings`** — Audit and enable Xcode security build settings — compiler warnings, static analyzer checkers, Enhanced Security (pointer authentication, memory tagging, typed allocators, checked pointer arithmetic).
- **`llmchat-mac-settings-ui`** — macOS settings-window and detail-screen design system — sidebar, glass surfaces, uppercase section labels, stat cards, swipe-edit rows.

Prefer SDK 27 APIs over back-compat patterns — the deployment target no longer requires fallbacks. Liquid Glass design references: `~/Desktop/Adopting Liquid Glass.pdf` and `~/Desktop/Landmarks: Building an app with Liquid Glass.pdf` (Apple Developer documentation).

## Before you plan
**Audit the codebase first.** Before writing any implementation plan or phase, search the
codebase for every feature you intend to add. Verify whether it already exists, has existing
tests, or is already wired end-to-end. Only plan work for features that are actually absent.
If a feature exists, note it as "already implemented" and move on.

**`PLAN.md` is the authoritative execution checklist.** Read it before doing any work; it is
written so any agent can resume after a lost session (see Session recovery below).

## Architecture rules
1. **LLMChatKit has zero SwiftUI/UIKit imports** — pure Foundation + Swift Concurrency. UI-free
   reusable logic (parsers, estimators, planners, DTOs) belongs in LLMChatKit.
2. **`ChatProvider` protocol is the central seam** — never pass `OpenAICompatibleProvider`
   (or any concrete provider) into views.
3. **AppState lives in LLMChatApp, not LLMChatKit** — only the app knows about persisted config.
4. **`ChatViewModel.send(provider:)`** takes `any ChatProvider`; `send(runtime:)` is the app/runtime
   execution path. Both must keep working.
5. **Test targets include LLMChatApp sources** (minus `@main`) so `@testable import LLMChat` works.
6. **Runtime orchestration stays behind `ChatRuntime` / `AgentRuntime`**; selection happens in
   `AppState.makeChatRuntime()`. Runtime decorators (project context, future compaction) wrap
   `ChatRuntime` — never fork the orchestration stack.
7. **Tools plug into the `ToolCatalog` / `ToolExecutor` seams** — local workspace tools compose
   with external MCP tools via the composite types; no parallel tool paths.
8. **UI-only improvements stay in LLMChatApp.** Promote to LLMChatKit only when genuinely
   reusable and UI-free.

## Code style
- `.swiftlint.yml` + `.swiftformat` at repo root (identical settings to the other sibling Swift apps, e.g. `llmservercontrol`, `PiChat`)
- MVVM with `@Observable` (never `ObservableObject`, no Combine); all `@Observable` ViewModels are `@MainActor final class`
- `public` on all LLMChatKit types (it is a library)
- Prefer protocols and dependency injection over singletons; `actor` for shared mutable state off the MainActor
- All DTOs `Codable`; decode provider output with optional-tolerant keys (providers omit/null fields freely)
- No force-unwraps (`!`) except in test fixtures (`try!`/`!` on static test data)
- No comments unless the code cannot express a non-obvious constraint
- One primary type per file; file name matches the type name
- Tests mirror source structure: `LLMChatKit/Sources/LLMChatKit/Runtime/AgentRuntime.swift` → agent-runtime tests in the matching test folder

## TDD workflow (non-negotiable)
1. Write failing test (red) — compile failure or assertion failure counts
2. Write minimal implementation (green)
3. Refactor — run quality gates

## Test coverage requirements
Every change includes tests appropriate to its tier:

- **Unit tests** (all non-trivial code): pure functions happy-path + edge cases; Codable
  round-trips; parsers/formatters with valid, malformed, and empty input; config persistence.
- **Integration tests** (multi-component features): provider request/response cycles via
  `MockLLMServer` or `MockURLProtocol`; agent-loop runs; persistence round-trips through
  `ConversationStore`.
- **UI tests** (user-facing view changes): launch + primary flows through `ChatViewUITests`
  harness (launch args/env overrides); prefer view-level behavioral tests when full UI
  automation is awkward, but say so in the phase notes.

## Strict typing & lint bar
- Root `.swiftlint.yml` is the strict bar: complexity 10/15, file 350/500, type body 200/300,
  function body 60/100, params 5/6, nesting 2/3, `force_*` and IUO errors, and every
  `swiftlint:disable` needs a `// reason:` comment.
- Only `LLMChatApp/Views/.swiftlint.yml` and `LLMChatApp/Models/.swiftlint.yml` hold residual
  length-only ratchets; lower them when those files are split. Do not add new ones.
- Model state as `enum`s with associated values and exhaustive `switch` (no catch-all `default:`).
- Gates as make targets: `make lint check test test-ui dead-code`.

## Quality gates (all must pass before every commit)
```bash
swiftlint --strict
swiftformat --lint LLMChatKit/Sources LLMChatApp
# iOS tests (unit + integration + UI)
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
# macOS tests (unit + integration). The scheme also contains
# LLMChatMacUITests — those take over the host's UI session, so on
# **the headless build host** (shares the machine with services and other agents)
# they MUST be skipped here and run on **a desktop Mac** instead:
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat-Mac \
  -destination 'platform=macOS' \
  -skip-testing:LLMChatMacUITests
# macOS UI tests — run on a desktop Mac only (SSH is key-enabled):
#   rsync -a --delete ./ desktop-mac:~/Programming/Swift/LLMChat/ \
#     --exclude .git --exclude '.build' --exclude DerivedData
#   ssh desktop-mac \
#     'cd ~/Programming/Swift/LLMChat && xcodebuild test \
#      -project LLMChat.xcodeproj -scheme LLMChat-Mac \
#      -destination "platform=macOS" -only-testing:LLMChatMacUITests'
# periphery: periphery's own build-for-testing breaks under Xcode 27's module
# scanner — build both platform indexes ourselves, then scan their union.
# A single-platform index flags the other platform's #if-gated code as unused.
xcodebuild build-for-testing \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
  -derivedDataPath /tmp/llmchat-dd COMPILER_INDEX_STORE_ENABLE="YES"
xcodebuild build-for-testing \
  -project LLMChat.xcodeproj \
  -scheme LLMChat-Mac \
  -destination 'platform=macOS' \
  -derivedDataPath /tmp/llmchat-mac-dd COMPILER_INDEX_STORE_ENABLE="YES"
periphery scan --skip-build \
  --index-store-path /tmp/llmchat-dd/Index.noindex/DataStore \
  --index-store-path /tmp/llmchat-mac-dd/Index.noindex/DataStore
```
If the named simulator does not exist on the machine, pick an available iPhone sim from
`xcrun simctl list devices available` and note the substitution. Run focused tests first,
then the full gates, before each phase commit.

## Deploying a release

The full procedure (version bump, macOS install + ad-hoc re-sign, iOS device build/install) is in
`README.md` → **Releasing**. Follow it there; this section only records the traps that cost time:

- **The version is in `LLMChatApp/Resources/Info.plist`**. Bumping only
  `MARKETING_VERSION` ships the previous version, because `GENERATE_INFOPLIST_FILE` is `NO`.
- **macOS needs an ad-hoc re-sign after install** (`codesign --force --deep -s -`); the Release
  build has no bundle seal.
- **iOS device builds need the paired device id**, never `generic/platform=iOS`. The project
  sets `DEVELOPMENT_TEAM=TEAMID` directly, so no team override
  is needed on the command line. The profile is Xcode managed, so `CODE_SIGN_STYLE=Manual` fails
  — leave signing automatic. If the device isn't in the profile yet, add
  `-allowProvisioningUpdates -allowProvisioningDeviceRegistration` (requires an Apple ID signed
  into Xcode).
- **Battery on the device**: bump `CFBundleVersion`, or the install will not replace the build
  already on the phone.

## Xcode project file
`LLMChat.xcodeproj` was migrated off XcodeGen to the Xcode 27.2 JSON format. `project.xcproj` is
the source of truth — edit it directly (hierarchical JSON, no UUID wrangling), then canonicalize
with `xcprojformatter --update LLMChat.xcodeproj`. For build settings, targets, and groups prefer
the `xcodeproj` CLI (`xcodeproj setting|target|group ...`). Full reference: workspace root
`AGENTS.md`.

## Definition of done
A task is **not done** until all of the following are true:
1. All quality gates pass.
2. New behavior has tests written first (per the coverage tiers above).
3. `PLAN.md` reflects reality: phase checkboxes checked, Progress Ledger status + commit hash updated.
4. `README.md` updated if user-facing behavior or architecture changed.
5. Diff reviewed for accidental unrelated changes.
6. Committed with the convention below and pushed.

## Session recovery protocol
Work must be resumable by any agent in a fresh session:
1. Read `PLAN.md` → **Progress Ledger**. The first non-`done` phase is the current phase.
2. `git log --oneline -15` and match landed phases; if the ledger disagrees with git, fix the ledger first.
3. If uncommitted changes exist on disk, they belong to the current phase — validate (run gates) and land them before starting anything new.
4. Never renumber phases or reuse phase numbers. Append new phases at the end.
5. Update the ledger's Status/Commit columns as part of the phase commit itself.

## Commit conventions
- One commit per completed phase after all gates pass
- Format: `phase N: <summary>`
- Push to the configured remote with `git push origin main`

## Test server safety
The `MockLLMServer` (NWListener-based) **must never** bind to port 5801 — a real local
server listens there, and a test bind would shadow it.
Default test port is random (pass `onPort: 0`). Never hard-code a port in tests.

## Key reference files
In-repo:
- `LLMChat.xcodeproj/project.xcproj` — project definition (JSON format: targets, schemes, macOS test bundles)
- `LLMChatKit/Sources/LLMChatKit/Runtime/AgentRuntime.swift` — agent loop, narrated-tool repair
- `LLMChatKit/Sources/LLMChatKit/Providers/ChatProvider.swift` — provider seam + stream chunk model
- `LLMChatTests/Helpers/MockLLMServer.swift` — scripted SSE test server

Sibling projects (read-only, for borrowing):
- `../PiChat/` — context/token budget (`Tool/ContextBudget.swift`), session compaction
  (`Tool/SessionCompactor.swift`), model picker UX, session import/export, credential vault
  (`Core/Models/ProviderTokenVault.swift` — single keychain item, adopted in `KeychainStore`)
- `../ZeroControl/Sources/ZeroControl/Views/Components/` — DesignTokens + GlassCard design system,
  tool-permission approval sheet (`Views/Chat/PermissionApprovalSheet.swift`)
- `../LLMServerControl/LLMServerControl/Views/Settings/InsightsView.swift` — usage/insights dashboard
- `../llmservercontrol/` — SSE streaming pattern, NWListener mock pattern
- `../PiChat/AGENTS.md` — TDD-first phase discipline, per-phase commit convention
