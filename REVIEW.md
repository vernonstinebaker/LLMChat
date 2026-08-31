# LLMChat Codebase Review

Initial audit completed 2026-08-31. The findings below were subsequently used as
the remediation backlog for the current change set; their original severity is
preserved so the assessment remains useful.

## Remediation status (2026-08-31)

Resolved in the current change set:

- **R-01:** profile tokens are migrated into the user-presence Keychain vault and
  stripped from the persisted profile JSON and legacy config.
- **R-03/R-04:** every production chat runtime is compacted; it captures the
  conversation-resolved provider and model instead of the active UI selection.
- **R-06:** approvals are queued by owning conversation and “Always Allow” is
  persisted against that owner, not the currently visible conversation.
- **R-07:** Anthropic catalog requests now include their required API-key and
  version headers.
- **R-10/R-11 (partial):** workspace reads are capped at 1 MB and search skips
  individual files above 500 KB. Broader scanner/time/result ceilings remain
  worthwhile follow-up work.
- **R-13 (tool discovery aspect):** MCP discovery now follows `nextCursor` until
  exhausted and accepts tools whose optional descriptions are absent. This fixes
  incomplete tool counts/listing; cross-server name collisions remain a distinct
  follow-up item.

The requested MCP editor now uses the same structured settings surfaces as the
LLMServerPlus reference. Composer labels/tooltips now distinguish read-only
workspace access from permissioned file mutation.

## Executive summary

LLMChat has a solid foundation: the provider/runtime seams are clear, the agent-loop
transcript model is thoughtful, and the focused iOS tests pass. The main concern is
that the newer multi-provider and per-conversation designs coexist with older
single-provider code. That duplication has created real correctness, security, and
platform-parity failures rather than merely aesthetic debt.

Prioritize credentials, iOS provider configuration, compaction routing, archive
fidelity, and approval concurrency before adding further features.

| Severity | Count |
| --- | ---: |
| Critical | 1 |
| High | 6 |
| Medium | 8 |
| Low | 5 |

## Findings

### Critical

#### R-01 — Provider API keys are persisted in plaintext UserDefaults

`ProviderProfile` stores `apiKey`, and `ProviderProfileStore.save` JSON-encodes the
entire profile array into `UserDefaults`. The legacy migration copies the existing
Keychain values into those profiles. This negates the single-item, user-presence
Keychain vault and leaves cloud and relay tokens readable from the app preference
store and backups.

- Evidence: `LLMChatApp/Models/ProviderProfile.swift:39-43, 83-97, 110-131`.
- Impact: credentials are materially less protected after phase 28; changing a
  provider in the new macOS UI also persists its secret outside Keychain.
- Recommendation: persist only a stable Keychain credential reference (preferably
  profile UUID + credential kind) in `ProviderProfile`; move every profile secret
  into the vault; migrate and erase plaintext defaults once the secret is confirmed
  in Keychain. Add a regression test that inspects encoded profile data and proves
  it has no credential value.

### High

#### R-02 — iOS still uses the obsolete single-provider settings and model path

The iOS settings sheet edits `ServerConnectionConfig` and the two legacy keychain
keys, whereas execution resolves a `ProviderProfile`. Its model picker is also the
old flat `ModelPickerSheet`, while macOS uses `ModelSelectorSheet` and records a
profile owner. `loadModels()` branches on the legacy `config.providerType`; after
multi-provider migration that value normally remains OpenAI-compatible, so manual
refreshes can query the old endpoint instead of the configured profiles.

- Evidence: `LLMChatApp/Views/SettingsView.swift:7-18, 86-143, 193-212`,
  `LLMChatApp/Views/ChatView.swift:193-207`, and
  `LLMChatApp/AppState+ProviderProfiles.swift:191-201`.
- Impact: iOS cannot correctly create/manage profile registry entries or reliably
  select the provider that owns a model; edits to the visible settings can be
  ineffective for requests.
- Recommendation: use one registry-based Providers/Models experience on both
  platforms and retire the legacy settings/model picker path. Keep a narrowly
  scoped migration type only, not a live alternative configuration system.

#### R-03 — Automatic compaction is skipped unless a project folder is attached

`makeChatRuntime()` returns the unwrapped runtime when no project root exists. The
compaction decorator is added only after `ProjectContextChatRuntime`, although
compaction is a chat-level setting and is advertised as such.

- Evidence: `LLMChatApp/AppState.swift:180-194`.
- Impact: normal non-workspace conversations never compact, regardless of the
  enabled setting or context badge. Tests assert the wrapped case only when a
  workspace is attached.
- Recommendation: make compaction wrap every production runtime, then add project
  context conditionally inside that chain. Cover no-project and MCP-only requests.

#### R-04 — Compaction can summarize through the wrong provider/model

`makeCompactingRuntime` constructs its summarizer from `activeProviderProfile` and
the currently visible model. Request dispatch itself correctly resolves the owning
profile from the conversation. A conversation owned by a non-active profile can
therefore have its summary sent to another provider.

- Evidence: `LLMChatApp/AppState+ModelCatalog.swift:94-114` compared with
  `LLMChatApp/AppState+ProviderProfiles.swift:116-140`.
- Impact: summaries can fail with unsupported-model errors or disclose prior
  transcript content to the wrong endpoint.
- Recommendation: resolve and capture the same conversation-specific provider and
  model exactly once when building the runtime. Test an inactive owning profile.

#### R-05 — Archive import/export silently loses core conversation data

`ConversationArchive` stores only basic parameters and text/tool fields. It omits
message attachments, provider profile ownership, MCP activation, project path,
workspace/mutating-tool preferences, approval state, pinned state, usage, and
original timestamps. `importArchive` consequently restores a conversation that may
route to another provider and cannot reproduce the original tool-enabled exchange.

- Evidence: `LLMChatApp/Models/ConversationExport.swift:75-139` and
  `LLMChatApp/Services/ConversationStore.swift:169-193`.
- Impact: a feature described as backup/restore is lossy, including image
  attachments and the phase-42 routing invariant.
- Recommendation: introduce a backward-compatible archive version 2 containing
  all user-visible conversation state and attachments (but never secrets), preserve
  timestamps where intended, and add a full equivalence round-trip test.

#### R-06 — Parallel conversations make the tool-approval continuation unsafe

The active per-conversation VM work deliberately permits simultaneous background
turns. Approval state remains one global `pendingToolApproval`; a second mutating
tool call replaces the first pending continuation. The first loop can then wait
forever. If the user switches conversations, “Always Allow” is applied to the
currently visible conversation rather than necessarily the conversation that owns
the tool call.

- Evidence: concurrent VMs in `LLMChatApp/AppState.swift:203-249, 370-380`; a
  single global pending value in `LLMChatApp/AppState.swift:348-349`; approval
  resolution uses `currentConversation` in
  `LLMChatApp/Models/ApprovingToolExecutor.swift:52-67`.
- Impact: a security prompt can be attributed to the wrong session or permanently
  suspend an agent loop.
- Recommendation: make approval requests carry a conversation ID and unique request
  ID; queue them or present only the active session’s request while retaining a
  per-conversation queue. Resolve/persist the decision against the request owner.
  Add a two-conversation, two-approval integration test.

#### R-07 — Anthropic model discovery omits mandatory authentication headers

`AnthropicProvider.fetchModels()` sends a bare request, while chat requests set
`x-api-key` and `anthropic-version`. The real models endpoint will reject the
catalog request.

- Evidence: `LLMChatKit/Sources/LLMChatKit/Providers/AnthropicProvider.swift:17-29`
  versus `152-160`.
- Impact: Anthropic catalog refresh/health reporting fails in production despite
  parser-only unit tests passing.
- Recommendation: share authenticated request construction between catalog and chat
  calls; test request headers with `MockURLProtocol`, not only response decoding.

### Medium

#### R-08 — Model identity is not provider-qualified

Models and favorites are keyed only by model ID. `ModelPickerAggregator.entry` picks
the first matching enabled profile, `ModelSelectorBar` does not pass the current
conversation’s `providerProfileID`, and every duplicate-ID row shows selected. This
undermines the profile-routing fix when two servers expose the same model ID.

- Evidence: `LLMChatApp/Models/ModelPickerAggregator.swift:41-68` and
  `LLMChatApp/Views/ModelSelectorBar.swift:15-21, 213-220`.
- Recommendation: treat `(profileID, modelID)` as the selection/favorite identity;
  pass the conversation owner into display and resolution; add duplicate-ID tests.

#### R-09 — Static cloud fallbacks are dead and the advertised fallback is absent

Anthropic and Gemini both define `knownModels`, but production code never reads
them. On a failed live refresh `refreshCatalog` records an unhealthy profile and
leaves it without catalog entries; it does not use the static fallback called for
by the phase-23 plan.

- Evidence: provider constants at
  `LLMChatKit/Sources/LLMChatKit/Providers/AnthropicProvider.swift:31-38` and
  `GeminiProvider.swift:34-41`; no production references; failure handling at
  `LLMChatApp/AppState+ModelCatalog.swift:28-36`.
- Recommendation: either remove the static lists and document online-only model
  discovery, or deliberately register them as a stale/offline fallback with tests.

#### R-10 — Image size policy is declared but never enforced

`MessageAttachment.maxBytes` and `exceedsMaxBytes` exist only in model tests.
PhotosPicker directly appends full image data, and `AttachmentLoader` similarly
returns unbounded data. There is no downsampling despite the roadmap’s explicit
size-cap requirement.

- Evidence: `LLMChatKit/Sources/LLMChatKit/Models/MessageAttachment.swift:13-36`,
  `LLMChatApp/Views/AttachmentComposerUI.swift:89-107`, and
  `LLMChatApp/Views/ChatView.swift:642-661`.
- Impact: avoidable request failures, high memory/network use, and oversized
  persisted SwiftData blobs.
- Recommendation: centralize validation/downsampling in one loader and reject with
  an actionable composer error before mutating state. Test picker/file paths.

#### R-11 — Workspace and project scanning have no resource ceilings and perform synchronous I/O

`read_file` reads full files; `search_files` recursively reads every decodable file
and splits every file into all lines; project-context prompt construction recursively
enumerates files synchronously. These paths have no byte, file-count, time, or
ignored-directory policy beyond hidden/package files.

- Evidence: `LLMChatApp/Models/WorkspaceTools.swift:240-306` and
  `LLMChatApp/Models/ProjectContext.swift:3-55`.
- Impact: a large repository can block generation/UI work, exhaust memory, and
  send unexpectedly large tool results to the model.
- Recommendation: use a bounded asynchronous scanner, skip known build/VCS trees,
  cap file bytes/line length/result bytes, and surface truncation metadata. Reuse
  one scanner for project context and workspace tools.

#### R-12 — Persistence/import failures are hidden from users and callers

`ConversationStore.save()` discards every SwiftData error. Import UI discards an
archive error with `try?`, so malformed or inaccessible files fail silently despite
the archive design requiring a clear error.

- Evidence: `LLMChatApp/Services/ConversationStore.swift:284-286` and
  `LLMChatApp/Views/ConversationHistoryView.swift:125-133`.
- Recommendation: make persistence operations return/throw errors, present an
  import error alert, and test a failed save/import path. Avoid presenting a
  successful-looking state when data was not committed.

#### R-13 — MCP duplicate tool names are silently routed to the first server

The catalog drops later same-name tool definitions; executor lookup also selects the
first matching client. A user can activate two servers with colliding generic names
and call a different tool than expected.

- Evidence: `LLMChatKit/Sources/LLMChatKit/Runtime/MCPToolCatalog.swift:10-23` and
  `MCPToolExecutor.swift:10-22`.
- Recommendation: namespace tool names by server, or reject/report conflicts before
  a runtime starts. Carry server identity into transcript and approval UI.

#### R-14 — Transcript-search work is recomputed across the whole conversation on body updates

`ChatView` calculates filtered matches and a Set from all messages in computed
properties. Streaming deltas invalidate the parent view repeatedly, which can make
long transcripts increasingly expensive. These helpers do not create a narrower
SwiftUI invalidation boundary.

- Evidence: `LLMChatApp/Views/ChatView.swift:26-43, 246-325`.
- Recommendation: cache match IDs/count when query or messages change in a
dedicated observable search model or narrow subview. Preserve stable message IDs and
keep row input minimal.

#### R-15 — The project attachment is stored as a path, not durable sandbox access

The folder picker writes `url.path`; it does not create/store a security-scoped
bookmark or reacquire access on later launches. In a sandboxed distribution, an
outside-app folder attachment will cease working after relaunch.

- Evidence: `LLMChatApp/Views/ProjectAttachmentButton.swift:54-79` and
  `LLMChatApp/Models/ConversationRecord.swift:18`.
- Recommendation: persist a bookmark data value per conversation, resolve it while
  using workspace tools, and expose a recovery/reselect state for stale bookmarks.

### Low

#### R-16 — Superseded settings/window and attachment code remains compiled

`SettingsWindowController` is no longer invoked after full-window settings replaced
the child window. `ToolbarTypingIndicatorBadge` is unused. `AttachmentLoader` is
unused because the composer has a separate photos path. The macOS branch of legacy
`SettingsView` is also superseded by `AppSettingsView`.

- Evidence: `LLMChatApp/Views/SettingsWindowController.swift`,
  `LLMChatApp/Views/ContentView.swift:113-136`, and
  `LLMChatApp/Views/AttachmentComposerUI.swift:89-107`.
- Recommendation: delete superseded implementations after replacing the iOS legacy
  settings path, keeping only a tested migration layer where needed.

#### R-17 — Legacy provider configuration duplicates the registry

`ServerConnectionConfig`, `config`, `openAIProvider`, `rebuildProvider`, legacy key
properties, and old model-loading methods remain active alongside profile routing.
This is the root cause of R-02 and creates two sources of truth.

- Evidence: `LLMChatApp/AppState.swift:76-82, 110-121, 254-255` and
  `LLMChatApp/AppState+ProviderProfiles.swift:64-83, 104-145, 191-201`.
- Recommendation: finish one-time migration, then delete the old runtime state and
  derive all providers/catalogs from the registry.

#### R-18 — Build tooling emits warnings and static-unused analysis is unreliable

The focused build emits self-import warnings for `CompactionPlanner.swift` and
`MCPToolGrouper.swift`. Periphery reports declaration conflicts because app sources
are compiled into several test modules, so its “no unused code” result cannot prove
reachability (as R-16 demonstrates).

- Evidence: `LLMChatKit/Sources/LLMChatKit/Models/CompactionPlanner.swift:2`,
  `MCPToolGrouper.swift:2`, and `project.yml:39-138`.
- Recommendation: remove package self-imports. Keep the test-source arrangement if
  required for `@testable import`, but run dead-code analysis against a dedicated,
  conflict-free app/index configuration or supplement it with an explicit
  reachability allowlist.

#### R-19 — Documentation and execution ledger are stale/internally inconsistent

README still describes removed Trace inspector UI and omits the major shipped
conversation, attachment, registry, and compaction features. PLAN’s ledger stops at
phase 35, repeats phase 45, and does not list phases 47–48 even though their detail
sections and commits exist.

- Evidence: `README.md:7-39`, `PLAN.md:31-77, 1047-1099`.
- Recommendation: update README after behavior changes; make the ledger canonical
again before the next phase, with one unique row per landed phase.

#### R-20 — User-facing strings are not localizable

There is no string catalog/localization resource and views embed English copy
directly. This is a known backlog item, but the project now has enough customer
surface that it should be planned rather than left incidental.

- Evidence: all user-facing SwiftUI views, for example
  `LLMChatApp/Views/ChatView.swift:338-343` and `SettingsView.swift:86-188`.
- Recommendation: introduce a String Catalog and use `LocalizedStringResource` for
  non-view types; retain format-style APIs for dates/numbers.

## Positive observations

- `LLMChatKit` remains free of SwiftUI/UIKit imports and the `ChatProvider`,
  `ChatRuntime`, `ToolCatalog`, and `ToolExecutor` seams are appropriately explicit.
- The agent loop preserves tool-call/result ordering and cancellation handling well.
- Workspace path resolution defends against absolute paths and symlink escape.
- Focused iOS `ChatViewModelUnitTests` (34 tests) and `AppStateTests` (35 tests)
  both passed on the current working tree.

## Validation performed

| Check | Result |
| --- | --- |
| `swiftlint --strict` | Passed: 0 violations across 88 files |
| `swiftformat --lint LLMChatKit/Sources LLMChatApp` | Failed: 6 formatting diagnostics in `LLMChatApp/AppState.swift:409-424` |
| Periphery (both existing index stores) | No unused-code result, but emitted duplicate-USR/index conflicts; do not treat as authoritative |
| Focused iOS `ChatViewModelUnitTests` | Passed: 34 tests |
| Focused iOS `AppStateTests` | Passed: 35 tests |

The full iOS/macOS/UI suites and periphery rebuild were not run because this was a
review-only task and the working tree contains active, uncommitted implementation
changes. They should be run before landing that work.

## Recommended order of work

1. Move profile secrets into Keychain and remove plaintext profile credentials.
2. Unify iOS/macOS provider/catalog/model selection on the profile registry; delete
   the live legacy configuration path.
3. Correct compaction composition and provider capture; add routing/no-project tests.
4. Make archives complete and versioned, then expose import/save errors.
5. Make approval state conversation-scoped before landing parallel background turns.
6. Repair Anthropic catalog requests and decide/remove the cloud fallback design.
7. Bound file/image processing, then reduce the remaining dead/duplicate UI code.
8. Restore formatting, documentation, and a reliable unused-code-analysis workflow.
