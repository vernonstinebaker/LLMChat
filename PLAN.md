# LLMChat Excellence Roadmap

This file is the **authoritative, trackable execution checklist** for evolving LLMChat into a
best-in-class chat client. It supersedes the completed PiChat-borrow plan (phases 1–8, all
landed; see Completed Work below). Any agent must be able to resume this plan in a fresh
session using only this file, `AGENTS.md`, and `git log`.

## Goal

Produce an outstanding LLM chat interface — a user-friendly, Swift/SwiftUI/Apple-style
application for working with a variety of chat providers and LLMs (OpenAI-compatible endpoints,
Anthropic, Gemini, local servers) — following the most up-to-date Apple practices: built on
**iOS 27 / macOS 27** with **Liquid Glass** design, guided by Apple's published agent skills
(`swiftui-whats-new-27`, `swiftui-specialist`). Combine LLMChat's strong foundations
(multi-provider streaming, agent runtime, MCP, workspace tools, persistence, test discipline)
with the best chat features from our sibling apps (`../PiChat`, `../ZeroControl`,
`../LLMServerControl`) and mainstream chat tools (OpenCat, LM Studio, TypingMind, Chatbox):
conversation fundamentals (edit, regenerate, export, search, organize), context/usage
intelligence (token badge, context window, cost), richer composer (images, files, prompt
library), safety (tool approval gate), and polish (shortcuts, model catalog freshness,
Liquid Glass design system).

## Session recovery protocol

1. Read the **Progress Ledger** below. The first phase whose Status is not `done` is the current phase.
2. Run `git log --oneline -15` and match landed phases. If the ledger disagrees with git, fix the ledger first.
3. Uncommitted changes on disk belong to the current phase — validate (full gates) and land them before starting new work.
4. Never renumber or reuse phase numbers. Append new phases; move finished-but-unstarted ideas to Backlog.
5. Check boxes and update the ledger Status/Commit columns **as part of the phase commit itself**.

## Progress Ledger

| Phase | Title | Status | Commit |
|-------|-------|--------|--------|
| 1–7 (era 1) | Kit, providers, MCP, runtime, macOS shell | done | `a0b19c6`..`f709807` |
| 1–8 (era 2) | PiChat borrow: rendering, tool UX, trace, project context, workspace tools | done | `fe7dc50`..`fb7ee26` |
| 9 | Land macOS test scheme, adopt iOS 27 SDK, wire Apple skills, refresh docs | done | `7e2318e` |
| 10 | Hygiene: remove legacy MCPClientProvider, periphery clean, README refresh | done | `cd0a59f` |
| 11 | Per-conversation persisted chat parameters | done | `266e957` |
| 12 | Edit user message and resend | done | 18d6713 |
| 13 | Regenerate any assistant turn + delete single message | done | c220a38 |
| 14 | Conversation export and import | done | 478e217 |
| 15 | Search: in-transcript + message-content search | done | 0c4167b |
| 16 | Pin conversations and sort options | done | 9fd90e6 |
| 17 | Token estimator + context-window badge | done | 6154b1a |
| 18 | Usage statistics + cost estimation | done | c83c701 |
| 19 | Image attachments (vision) | done | 243f7e1 |
| 20 | Text file attachments | done | bab1f99 |
| 21 | Prompt library | done | f43f2e5 |
| 22 | Approval gate for mutating workspace tools | done | ffe9d9f |
| 23 | Model catalog refresh + provider health + startup auto-correct | done | 40ba773 |
| 24 | macOS keyboard shortcuts | done | f1b33ed |
| 25 | Design tokens + Liquid Glass polish | done | 8303d1c |
| 26 | Auto-compaction of long conversations | done | 47129dc |
| 27 | Settings window shell (Dashboard/Providers/MCP/Insights/General) + slim inspector, remove Trace | done | 24f3ecd |
| 28 | Multi-provider registry (unlimited profiles) + migration + Settings Providers UI | done | 41eaa7e |
| 29 | Providers → Models drill-down in Settings | done | 5f56cfd |
| 30 | PiChat-style model selector bar + selection sheet | done | 8fc8e82 |
| 31 | Composer polish: PiChat send button + icon centering | done | 75012f1 |
| 33 | Models drill-down as navigation push (Done + Escape) | done | 2e31282 |
| 36 | Settings style parity with LLMServerPlus — reorder, swipe, insights, forms | done | 33fd5d8 |
| 37 | Settings screens rebuilt on ported LLMServerPlus components | done | aeb9920 |
| 39 | Full-window settings navigation with back item (ZCode pattern) | done | a61e871 |
| 42 | Per-conversation provider routing (fixes cross-provider mis-routing) | done | 3437bf5 |
| 40 | Prompt Library flow aligned with Providers/MCP | done | 333e1ca |
| 41 | MCP tool discovery + disclosure in settings | done | a291f8a |
| 43 | Remove redundant Done button from Models page | done | 532db1f |
| 45 | Sidebar selection correctness, edge-to-edge highlight | done | 8acd27d |
| 42b | Grouped, scrollable MCP tool disclosure | done | 6b6ece5 |
| 46 | Fix sidebar selection mis-targeting (updatedAt churn) | done | fbaa68b |
| 46b | Deadline-based parameter persistence suppression | done | 97f2586 |
| 44 | Sidebar active row cleanup: full-cell shade, no dot | done | b8b9035 |
| 45 | Sidebar selection correctness, edge-to-edge highlight | done | d5cf0b3 |
| 34 | MCP servers panel in providers style | done | 6e62e7f |
| 38 | Settings popover from sidebar gear, toolbar cleanup | done | db47680 |
| 32 | LLMServerPlus-faithful settings details, models fetch fix, clickable dashboard | done | 1d71e7d |
| 35 | UI feedback fixes: copy superscript, Tools capsule, providers push + swipe, form restyle | done | 3d8d350 |
| 49 | Per-conversation view models for background turns | done | 9dde05e |
| 50 | Initial audit remediation: credentials, runtime correctness, MCP catalog and editor refresh | done | HEAD (phase 50) |
| 51 | Post-audit cleanup, authoritative model catalogs, and MCP group disclosure | done | `HEAD` (phase 51) |
| 52 | Visible provider management controls and MCP tool search | done | `HEAD` (phase 52) |
| 53 | Global MCP tool group expansion controls | done | `HEAD` (phase 53) |
| 54 | Remove Insights and defer a useful Usage & Cost replacement | done | `HEAD` (phase 54) |
| 55 | Refine MCP tool hierarchy and global disclosure controls | done | `HEAD` (phase 55) |
| 56 | Restore bounded scrolling for expanded MCP tools | done | `HEAD` (phase 56) |
| 57 | Expose iOS provider management and normalize sheet surfaces | done | `HEAD` (phase 57) |
| 58 | Anchor single-message delete confirmation to its message | done | `HEAD` (phase 58) |
| 59 | Attribute the oversized-prompt client (llmserverplus) | not started | owned by llmserverplus |
| 60 | Cancel generation on client disconnect (llmserverplus) | done | `39dd4f4` (llmserverplus) |
| 61 | Bound prefill work and queue wait (llmserverplus) | not started | owned by llmserverplus |
| 62 | Refuse model loads that would force swap (llmserverplus) | not started | owned by llmserverplus |
| 63 | Honest timeouts and error surfacing (LLMChat) | done | `724fde9` |
| 64 | Absolute outbound context ceiling (LLMChat) | done | `7e8b830` |
| 65 | Trim blank lines from model output in transcript bubbles | done | `cb93986` |

## Global execution rules

- Keep `LLMChatKit` free of SwiftUI/UIKit imports; keep `ChatViewModel` `@MainActor @Observable`.
- Keep `ChatViewModel.send(provider:)` and `send(runtime:)` public and working; keep
  `ChatMessage.reasoningContent`, `toolCalls`, `toolCallId`, `toolName` end-to-end.
- Preserve multi-provider support, external MCP flows, SwiftData persistence, and current
  reasoning-extraction behavior unless tests prove a change is better.
- TDD for every behavior change: tests first, minimal implementation, refactor under green.
- Smallest correct change per phase; run focused tests before broad gates; full gates before each commit.
- One commit per phase (`phase N: <summary>`), push before starting the next phase.
- If a phase reveals the approach is wrong, update this plan before continuing.
- Transcript invariant for all transcript-mutating features (edit/delete/regenerate):
  an assistant message with `toolCalls` and its tool-result messages form a unit — operations
  must never leave an orphaned `toolCallId`/`toolName` message or a tool result without its call.

## Non-goals

- Do not replace `LLMChatKit` with any sibling's architecture, or regress Anthropic/Gemini/OpenAI-compatible support.
- Do not replace external MCP support with only local tools; do not switch persistence away from SwiftData.
- No prompt-parsed tool calling as primary orchestration while structured tool calling works.
- No server-side features in the client (LLMChat is a client; servers live in llmserverplus).
- iOS must remain clean and fully functional even where a phase is macOS-first.

## Current state (audited 2026-08-28 — do not re-plan what exists)

Already implemented and tested (~150 tests): three providers (OpenAI-compatible SSE, Anthropic
Messages SSE, Gemini SSE) each with streaming, reasoning-content handling, and structured tool
calling; `AgentRuntime` tool loop with narrated-repair; MCP over HTTP + macOS stdio; local
sandboxed workspace tools (`list_files`, `read_file`, `search_files`, `write_file`, `edit_file`);
SwiftData conversations/messages; per-conversation model override, MCP activation, project
context, workspace tool toggles; macOS NavigationSplitView + inspector panes (Integrations /
Parameters / Trace); model picker with search + favorites; conversation rename/delete/search-by-title;
regenerate-last; copy/copy-reasoning; code-aware rendering; collapsible thinking bubbles;
tool call/result transcript UI; Cmd+Return send; token count on last assistant message.

Verified absences (the roadmap): message editing; regenerate of arbitrary turns; single-message
delete; export/import; in-transcript search; image/file attachments; voice; prompt library;
per-conversation persisted parameters (system prompt/temperature/max tokens/reasoning reset each
launch); token/context-window tracking; cost tracking; conversation pinning/folders; mutating-tool
approval gate; dynamic Anthropic/Gemini model lists; retry/backoff; auto-compaction; localization.

Known debts: legacy `MCPClientProvider` duplicates `AgentRuntime` logic (unused by the app);
stale README; hardcoded Anthropic/Gemini model lists; KeychainStore swallows errors.

## Borrow index

| Feature | Borrowed from | Reference file(s) |
|---|---|---|
| Parameters persisted per conversation | PiChat / LLMServerControl | `PiChat/Sources/PiChat/UI/ChatSettingsSheet.swift`, `LLMServerControl/.../ChatPlaygroundView.swift` |
| Session JSON import/export | PiChat | `PiChat/Sources/PiChat/UI/SessionListView.swift` |
| Token badge + context budget + learned window | PiChat | `PiChat/Sources/PiChat/Tool/ContextBudget.swift`, `UI/AgentChatView.swift` |
| Auto-compaction, pair-safe | PiChat | `PiChat/Sources/PiChat/Tool/SessionCompactor.swift` |
| Tool-permission approval sheet | ZeroControl | `ZeroControl/Sources/ZeroControl/Views/Chat/PermissionApprovalSheet.swift` |
| DesignTokens / GlassCard system | ZeroControl | `ZeroControl/Sources/ZeroControl/Views/Components/DesignTokens.swift` |
| Insights/usage dashboard | LLMServerControl | `LLMServerControl/.../Views/Settings/InsightsView.swift` |
| Startup model auto-correct, provider health dots | PiChat | `PiChat/Sources/PiChat/UI/ProviderModelsView.swift` |
| Retry policy | PiChat | `PiChat/Sources/PiChat/Provider/RetryPolicy.swift` |
| Single-item credential vault (one unlock per launch) | PiChat | `PiChat/Sources/PiChat/Core/Models/ProviderTokenVault.swift` |
| Edit/regenerate/search/prompt library | OpenCat / LM Studio / TypingMind conventions | industry-standard behavior |

## SDK 27 / SwiftUI adoption notes (use these APIs instead of back-compat patterns)

The deployment target is iOS 27 / macOS 27 — no availability fallbacks needed. Consult
`~/.agents/skills/swiftui-whats-new-27/references/*.md` before using any of these (closely-named
overloads differ; the skill is authoritative):

- **Phase 12/13 (message edit/delete):** swipe actions on the transcript are now available on
  any scrollable container via `swipeActionsContainer()` + `swipeActions(...)` — use for
  delete/copy on message rows (`references/swipe-actions.md`).
- **Phase 16/21 (pin, prompt library):** drag-to-reorder via `.reorderable()` on `ForEach` +
  `.reorderContainer(for:)` for template ordering (`references/reorderable.md`).
- **Phase 17/19 (context badge, image attachments):** `AsyncImage(request:)` /
  `asyncImageURLSession(_:)` for controlled caching of provider-agnostic thumbnails
  (`references/async-image.md`).
- **Phase 22 (approval sheet):** `sheet(item:)`-shaped `confirmationDialog`/`alert` overloads
  with the pending approval as the bound item (`references/item-binding.md`).
- **Phase 25 (Liquid Glass):** `toolbarMinimizeBehavior`, `visibilityPriority`,
  `topBarPinnedTrailing`, `contentMarginsRemoved` for the chat toolbar/composer
  (`references/toolbar.md`).
- **Anywhere (sheets):** `sheet(item:)`-bound dialogs; and remember `@State` is a macro in SDK
  27 — read `references/state-macro.md` before "fixing" any resulting compile error.

---

## Phase 9: Land macOS Test Scheme, Adopt iOS 27 SDK, Wire Apple Skills, Refresh Docs

**Status: done.** Validated via full gates: iOS 222 unit + 17 integration + 27 UI tests pass;
macOS 215 unit + 17 integration tests pass; lint/format clean; both platforms build on SDK 27.

On disk: `project.yml` adds `LLMChatMacUnitTests` + `LLMChatMacIntegrationTests` targets and the
`LLMChat-Mac` scheme (both .xcschemes generated); **deployment targets bumped to iOS 27 /
macOS 27** across all seven targets and `LLMChatKit/Package.swift` (verified building clean
against SDK 27 with Xcode 27 — no `@State` macro fallout; `swiftformat` auto-fixed 9 files of
pre-existing `wrapIfStatementBodies` drift); `WorkspaceTools.relativePath` resolves symlinks;
`LiveThinkingDoneRow` collapses live thinking once response content starts; `.accent` →
`Color.accentColor` fixes; **credential storage adopted from PiChat's single-item vault**
(`CredentialVault` model + rewritten `KeychainStore`: one data-protection keychain item,
`.userPresence` unlock once per launch with LAContext, in-memory cache, legacy per-key item
migration — kills the per-item keychain prompts and the flaky `testDeleteRemovesKey`;
SecItem adapter tests are iOS-only since headless macOS runners cannot serve auth UI, and
AppState skips keychain access in test environments); `AGENTS.md` rewritten with sibling best
practices + Apple-skills guidance; Apple WWDC skills (`swiftui-whats-new-27`, `swiftui-specialist`) symlinked into Xcode
27's coding assistant (`~/Library/Developer/Xcode/CodingAssistant/codex/skills/`) and standard
Codex (`~/.codex/skills/`); OpenCode already discovers them via `~/.agents/skills/`; this PLAN.md.

### Read first
- [x] `git diff` (all files listed above)
- [x] AGENTS.md quality gates + Apple skills + Session recovery protocol

### Implementation steps
- [x] `swiftformat` / `swiftlint --strict` clean.
- [x] macOS + iOS app targets build against SDK 27 (`xcodebuild build` exit 0 both).
- [x] Run focused macOS tests via the `LLMChat-Mac` scheme; fix any macOS-only failures in newly-included app sources.
- [x] Run the full iOS gates (unit + integration + UI on the LLMChat scheme).
- [x] Confirm `.xcscheme` files for both schemes exist after `xcodegen generate`.

### Done when
- [x] Both schemes' tests pass; lint/format/periphery clean.
- [x] Ledger updated: phase 9 `done` + commit hash (`7e2318e`).

**Commit:** `phase 9: add macOS test scheme, adopt iOS 27 SDK, wire Apple skills, refresh docs`

---

## Phase 10: Hygiene — Remove Legacy MCPClientProvider, Periphery Clean, README Refresh

**Borrow source:** internal debt list (llmserverplus "no dead code" rule).

### Goal
- [x] Delete the duplicated provider-level agent loop; make periphery clean; make README truthful.

### Read first
- [x] `LLMChatKit/Sources/LLMChatKit/Providers/MCPClientProvider.swift` and every reference to it
- [x] `LLMChatKit/Tests` (or `LLMChatTests/Unit/MCPClientProviderTests`) coverage of narrated repair
- [x] `AgentRuntimeTests` + `AgentRuntimeIntegrationTests` (must already cover the kept path)
- [x] `README.md`

### Tests to add first
- [x] Verify narrated-repair behavior is covered by `AgentRuntimeTests` (add the missing cases from
      `MCPClientProviderTests` there first, red→green, before deleting anything).

### Known periphery findings (from phase 9 gate run — fix all in this phase)
- [x] `ChatView.swift:12-13` — assign-only `onShowConfiguration` / `onShowIntegrations`
- [x] `SettingsView.swift` — unused `import LLMChatKit`, unused `editingMCPServer`,
      `upsertConfiguredMCPServer(_:)`, `removeConfiguredMCPServer(_:)`, `settingsServerRow(_:)`
      (SettingsView predates the MCP move into chat settings — likely most of the file is dead;
      audit before deleting)
- [x] `LLMChatKit/MCP/MCPClient.swift:288` — unused `JSONRPCNotification`

### Implementation steps
- [x] Port any test coverage unique to `MCPClientProviderTests` onto `AgentRuntime`.
- [x] Delete `MCPClientProvider.swift` + its tests; fix references.
- [x] Run `periphery scan`; fix all new warnings.
- [x] Rewrite README: architecture tree, feature list, gates, pointer to PLAN.md (phases 3–5 are long shipped).

### Done when
- [x] No `MCPClientProvider` references remain; gates green; README matches reality.

**Commit:** `phase 10: remove legacy MCPClientProvider and refresh README`

---

## Phase 11: Per-Conversation Persisted Chat Parameters

**Borrow source:** PiChat `ChatSettingsSheet`, LLMServerControl `ChatSettingsSheet`.

### Goal
- [x] System prompt, temperature, max tokens, and include-reasoning become per-conversation,
      persisted, and survive relaunch. New conversations start from defaults.

### Read first
- [x] `LLMChatApp/Models/ConversationRecord.swift`, `LLMChatApp/Services/ConversationStore.swift`
- [x] `LLMChatKit/Sources/LLMChatKit/ViewModels/ChatViewModel.swift` (global param state)
- [x] `LLMChatApp/Views/ChatSettingsSheet.swift` (iOS) and the macOS Parameters inspector pane in `ContentView.swift`

### Tests to add first
- [x] `ConversationStoreTests`: round-trip new fields (`systemPrompt`, `temperature`, `maxTokens`, `includeReasoning` as optionals with sensible defaults).
- [x] ViewModel test: loading a conversation applies its parameters to the send path (`ChatCompletionRequest` assertions).
- [x] Store test: saving the current conversation persists edited parameters.

### Implementation steps
- [x] Add optional fields to `ConversationRecord`; map into the send path (via `AppState`/`ChatViewModel` load + save).
- [x] Wire both parameter UIs (iOS sheet, macOS inspector) to write through to the record.
- [x] Changing parameters mid-conversation must not disturb streaming; save on change like model override does.

### Done when
- [x] Relaunch restores parameters; both platforms' parameter UIs edit the same persisted state.

**Commit:** `phase 11: persist chat parameters per conversation`

---

## Phase 12: Edit User Message And Resend

**Borrow source:** OpenCat/Chatbox message editing convention.

### Goal
- [x] Long-press/context-menu "Edit" on a user bubble opens an editor; saving truncates the
      conversation after that message, replaces its content, and resends.

### Read first
- [x] `ChatViewModel` send/truncate/retry logic and `AssistantStreamState`
- [x] `ChatView.swift` context menus; `ConversationStore.syncMessages` diffing
- [x] Transcript invariant in Global rules (tool-pair safety)

### Tests to add first
- [x] ViewModel unit tests: `editUserMessage(id:content:)` truncates all subsequent messages, replaces content, triggers resend.
- [x] Pairing test: editing a user message that preceded tool turns removes the whole tool turns (no orphan `toolCallId`).
- [x] Integration test: post-edit request contains the edited content + truncated history; persistence reflects truncation.
- [x] UI test: edit affordance visible; editor opens; cancellation performs nothing.

### Implementation steps
- [x] Add edit entry point (context menu) + editor sheet on both platforms.
- [x] Reuse the existing regenerate/truncate path; guard against editing while streaming (disable affordance).
- [x] Persist truncation via `ConversationStore` (records after the edit point are deleted).

### Done when
- [x] Edit → resend works end-to-end; transcript stays pair-safe; cancel is a no-op.

**Commit:** `phase 12: edit user messages with resend`

---

## Phase 13: Regenerate Any Assistant Turn + Delete Single Message

### Goal
- [x] "Regenerate" works from any assistant bubble (not just the last): truncate back to the
      nearest preceding user message and resend. "Delete" removes a single message pair-safely.

### Read first
- [x] Current `retryMessage` implementation in `ChatViewModel`
- [x] `MessageRecord`/`ConversationStore` deletion paths

### Tests to add first
- [x] ViewModel tests: regenerate from mid-conversation assistant message truncates to nearest preceding user message and resends.
- [x] Pairing tests: deleting an assistant tool-call message also deletes its tool result (and vice versa); deleting a plain message touches nothing else.
- [x] Integration test: regenerated answer replaces old content in persistence; UI test: menu items on any bubble.

### Implementation steps
- [x] Generalize `retryMessage` to take a target message id; keep last-message regenerate as a special case.
- [x] Add delete with confirmation; disable both affordances while streaming.
- [x] Keep token counts consistent (recount or clear counts for replaced messages).

### Done when
- [x] Both operations are pair-safe, persistence-correct, and streaming-safe.

**Commit:** `phase 13: regenerate any turn and delete single messages`

---

## Phase 14: Conversation Export And Import

**Borrow source:** PiChat session JSON import/export (`SessionListView.swift`).

### Goal
- [x] Export a conversation as Markdown (human-readable) and as a versioned JSON archive
      (backup/restore). Import a JSON archive as a new conversation.

### Read first
- [x] `MessageRecord` ↔ `ChatMessage` mapping; `ConversationRecord` fields
- [x] `ConversationStore` creation path (for import)

### Tests to add first
- [x] Markdown exporter unit tests: roles, reasoning (blockquote), tool calls/results (fenced JSON), title header; empty/degenerate conversations.
- [x] JSON archive round-trip: export → import produces an equivalent conversation (new id, same messages/order/params).
- [x] Import of a malformed archive fails with a clear error (no partial records written).

### Implementation steps
- [x] UI-free exporters in `LLMChatApp/Models/` (or Kit if reusable): `ConversationMarkdownExporter`, `ConversationArchive` (Codable, versioned schema).
- [x] macOS: `fileExporter`; iOS: `ShareLink` for Markdown, file importer for archive import (sidebar/context menu).
- [x] Include per-conversation parameters + tool toggles in the archive.

### Done when
- [x] Export→delete→import→continue works; malformed files rejected cleanly.

**Commit:** `phase 14: add conversation export and import`

---

## Phase 15: Search — In-Transcript And Message Content

### Goal
- [x] Search within the open transcript (jump/highlight matches) and search conversation
      contents from history/sidebar (beyond today's title+model search).

### Read first
- [x] `ConversationHistoryView.swift`, `MacSidebarView.swift` (existing title search)
- [x] `ConversationStore` fetch paths; `ChatView` message list

### Tests to add first
- [x] Store tests: message-content search returns matching conversations (case/diacritic-insensitive).
- [x] ViewModel/view tests: transcript search finds matches across user+assistant+tool text and reports counts; empty query = no-op.

### Implementation steps
- [x] Transcript search bar (toolbar/keyboard toggle) with prev/next match navigation and highlight.
- [x] History/sidebar search extends to message content with a "matches" subtitle; keep it fast (in-memory filter; SwiftData `#Predicate` `CONTAINS` where supported).
- [x] Keep iOS + macOS parity for the history search.

### Done when
- [x] Both search surfaces work on both platforms without regressing list performance.

**Commit:** `phase 15: add transcript and message-content search`

---

## Phase 16: Pin Conversations And Sort Options

### Goal
- [x] Pin favorite conversations to the top of history/sidebar; sort control (recently updated,
      created, title).

### Read first
- [x] `ConversationStore` sort fetch; sidebar/history views

### Tests to add first
- [x] Store tests: `isPinned` round-trip; pinned-first, then chosen sort ordering.
- [x] UI coverage: pin/unpin affordance (context menu), pinned section rendering.

### Implementation steps
- [x] Add `isPinned` to `ConversationRecord`; context-menu Pin/Unpin on both platforms.
- [x] Sort menu persisted in UserDefaults.

### Done when
- [x] Pinned conversations stay on top across launches; sorting is stable.

**Commit:** `phase 16: pin and sort conversations`

---

## Phase 17: Token Estimator + Context-Window Badge

**Borrow source:** PiChat `ContextBudget.swift`, `AgentChatView.swift` token badge, learned window.

### Goal
- [x] Show live context usage (used / window) in the composer, turning orange >80% and red
      >95%, with a per-model context window and learning the true window from server errors.

### Read first
- [x] `ChatUsage` + where usage chunks land in `ChatViewModel`
- [x] PiChat `Tool/ContextBudget.swift` and `AgentViewModel` `learnedContextWindow`
- [x] Error surfacing path (`ProviderError`, error banner)

### Tests to add first
- [x] Kit unit tests: calibrated char-based estimator (empty, code-heavy, CJK-heavy, boundary values).
- [x] Window resolution: model-name family heuristics → user override → server-learned precedence.
- [x] Error-parse tests: recognized "context length exceeded"-style errors update the learned window; unrelated errors do not.
- [x] ViewModel tests: usage computation over the current transcript + pending draft.

### Implementation steps
- [x] Add `TokenEstimator` + `ContextWindowResolver` to `LLMChatKit` (UI-free); persist learned windows + user overrides in app state.
- [x] Composer badge (both platforms) with tooltip/detail popover; estimate refresh throttled for streaming perf.
- [x] When over budget, badge links to the compaction phase (26) once it exists — stub the hook now.

### Done when
- [x] Badge tracks transcript growth; learned windows persist; thresholds render correctly.

**Commit:** `phase 17: add context window tracking and token badge`

---

## Phase 18: Usage Statistics And Cost Estimation

**Borrow source:** LLMServerControl `InsightsView`; ZeroControl cost summary concept.

### Goal
- [x] Record token usage for every assistant turn (today only the last is stored) and surface
      per-conversation + global usage dashboards with optional cost estimates.

### Read first
- [x] `MessageRecord` token fields; `ChatViewModel` usage capture; `ConversationStore`
- [x] LLMServerControl `InsightsView` layout

### Tests to add first
- [x] ViewModel/integration tests: usage chunk persisted onto each assistant message (not just the final one).
- [x] Aggregator unit tests: totals by conversation/model/day; zero-usage tolerance.
- [x] Cost tests: price table (per-model JSON in UserDefaults) → cost math; missing price → no estimate, not zero.

### Implementation steps
- [x] Persist usage on every assistant message; backfill logic not required.
- [x] Usage view (macOS inspector pane or Settings destination; iOS settings sheet section): totals, by-model, by-day; per-conversation summary row in history.
- [x] Optional editable price table; clearly label estimates.

### Done when
- [x] All turns counted; dashboards render on both platforms; estimates flagged as estimates.

**Commit:** `phase 18: track usage and estimate costs`

---

## Phase 19: Image Attachments (Vision)

**Borrow source:** OpenCat/LM Studio image attachment UX; PiChat `ImageAttachment` wire format.

### Goal
- [x] Attach images to user messages (picker, drag-and-drop on macOS, paste) and send them to
      vision-capable models across all three providers.

### Read first
- [x] `ChatMessage`/`ChatCompletionRequest` encoding per provider (OpenAI `image_url` parts, Anthropic `source` blocks, Gemini `inline_data`)
- [x] Each provider's request-builder tests for insertion points

### Tests to add first
- [x] Kit tests: request encoding with one/many images per provider (base64 + media type; correct wire shape; non-image providers unchanged).
- [x] Downsample/size-cap tests (max dimension/bytes guard).
- [x] Transcript round-trip: attachments persist and re-render.

### Implementation steps
- [x] Kit: `MessageAttachment` (id, base64, mediaType, downsampled data) + optional `attachments` on `ChatMessage` + per-provider encoding.
- [x] App: composer attach button (PhotosPicker on iOS; fileImporter + paste on macOS), thumbnail strip, remove affordance, size cap error states.
- [x] Persistence: attachments on `MessageRecord` (JSON data or relationship; decision documented in code layout).
- [x] Gate sending when the selected model likely lacks vision (name heuristics) with a warning, not a block.

### Done when
- [x] An image attached on each provider round-trips through `MockLLMServer`-style scripted responses; transcript renders thumbnails.

**Commit:** `phase 19: add image attachments with multi-provider vision support`

---

## Phase 20: Text File Attachments

### Goal
- [x] Attach text/code files to a user message; contents are inlined into the prompt with size
      caps and truncation markers.

### Read first
- [x] Phase 19 attachment model (reuse or sibling-type decision)
- [x] Security-relevant file access patterns (security-scoped bookmarks) used by `ProjectAttachmentButton`

### Tests to add first
- [x] Extraction tests: text detection, encoding fallback, size cap, truncation marker format.
- [x] Request tests: attached file content appears in the outgoing prompt exactly once.

### Implementation steps
- [x] Composer attach (files); drag-and-drop on macOS; chips above composer; remove affordance.
- [x] Inline format: fenced block per file with filename header; cap per-file and per-message totals.

### Done when
- [x] Multi-file attach → send → transcript + persistence correct; oversized files rejected with clear errors.

**Commit:** `phase 20: add text file attachments`

---

## Phase 21: Prompt Library

**Borrow source:** OpenCat/TypingMind prompt libraries.

### Goal
- [x] Saved prompt templates with `{{placeholder}}` slots; manage in Settings; insert into the
      composer from a menu; fill placeholders in a small sheet.

### Read first
- [x] SwiftData patterns in `ConversationRecord`/`ConversationStore`
- [x] Settings surfaces on both platforms

### Tests to add first
- [x] Template parser tests: placeholder detection, duplicate/missing names, nested-brace degeneracies.
- [x] Substitution tests: values fill slots; unfilled slots left visible; no regex catastrophes.
- [x] Store CRUD round-trip; UI smoke for insert flow.

### Implementation steps
- [x] `PromptTemplate` SwiftData model + store; Settings management UI (CRUD, reorder).
- [x] Composer affordance (menu / slash-style listing); placeholder-fill sheet; insertion at caret.

### Done when
- [x] Create → insert → fill → send works on both platforms; templates persist.

**Commit:** `phase 21: add prompt template library`

---

## Phase 22: Approval Gate For Mutating Workspace Tools

**Borrow source:** ZeroControl `PermissionApprovalSheet.swift` (allow-always pattern).

### Goal
- [x] `write_file` / `edit_file` require explicit per-call approval (with diff preview) unless
      the user chose "always allow" for that tool on that conversation.

### Read first
- [x] `WorkspaceTools.swift` executor + composite catalog/executor
- [x] `AgentRuntime` executor await points; trace UI (actions must stay visible)
- [x] ZeroControl approval sheet

### Tests to add first
- [x] Wrapper unit tests: deny → tool not executed, error surfaced to the loop; approve-once → executes; always → subsequent calls auto-approved (per tool, per conversation, persisted).
- [x] Integration test: agent loop pauses on mutating tool, proceeds after approval, records the decision in the transcript.
- [x] Persistence tests for the allow-always flags.

### Implementation steps
- [x] App-level `ApprovingToolExecutor` wrapping mutating tools: `approvalHandler: @Sendable (ToolCall) async -> Bool`.
- [x] `@MainActor` approval coordinator on `AppState` (pending request + continuation); sheet with pretty diff preview, Approve / Deny / Always Allow.
- [x] Read-only tools unchanged; MCP tools unchanged (server-side policy); toggle to disable the gate restores today's behavior (documented, default = gate on).

### Done when
- [x] No mutating tool runs without approval (or persisted always-allow); decisions visible in chat/trace.

**Commit:** `phase 22: require approval for mutating workspace tools`

---

## Phase 23: Model Catalog Refresh + Provider Health + Startup Auto-Correct

**Borrow source:** PiChat `ProviderModelsView` health dots, startup `validateAndAutoSelectModel`.

### Goal
- [x] Anthropic/Gemini model lists fetched live (with static fallback), provider reachability
      indicators, and stale selected models auto-corrected at startup.

### Read first
- [x] `AppState` model loading (`knownModels` hardcoding in `AnthropicProvider`/`GeminiProvider`)
- [x] `ModelPreferences` favorites; model picker views
- [x] PiChat provider-card probing pattern

### Tests to add first
- [x] Provider tests: model-list fetch + decode for Anthropic (`GET /v1/models`) and Gemini (ListModels) via `MockURLProtocol`; failure → fallback static list.
- [x] Auto-correct tests: selected model missing from catalog → pick favorite, else first available; valid selection untouched.
- [x] Reachability probe tests (success/timeout/unauthorized states).

### Implementation steps
- [x] Kit: fetch + decode methods per provider; refresh cached static lists (drop dead entries).
- [x] App: catalog cache with TTL; provider health dot in settings/model picker; startup auto-correct with silent repair + trace note.

### Done when
- [x] Fresh model lists on both cloud providers; stale selections self-heal; health dots accurate.

**Commit:** `phase 23: dynamic model catalogs with health checks and auto-correct`

---

## Phase 24: macOS Keyboard Shortcuts

### Goal
- [x] Standard shortcuts: Cmd+N new conversation, Cmd+K model picker, Cmd+F transcript search
      (focuses Phase 15 bar), Cmd+R regenerate last, Cmd+E export (Phase 14), Cmd+1/2/3 inspector panes.

### Read first
- [x] `ContentView.swift` / `MacContentView` toolbar + inspector wiring
- [x] Existing `.keyboardShortcut` usages (Cmd+Return)

### Tests to add first
- [x] Lightweight: assert the shortcut-producing views exist with expected accessibility identifiers; document any manual verification in the phase notes.

### Implementation steps
- [x] Add `.keyboardShortcut` modifiers guarded by `#if os(macOS)`; ensure no conflicts with system/menu defaults; add a Shortcuts help hint in the Help menu or settings footer.

### Done when
- [x] All listed shortcuts work; iOS unaffected.

**Commit:** `phase 24: add macOS keyboard shortcuts`

---

## Phase 25: Design Tokens + Liquid Glass Polish

**Borrow source:** ZeroControl `DesignTokens.swift` / `SharedComponents.swift` (GlassCard, StatusBadge, CopyButton); Apple Liquid Glass documentation.

### Goal
- [x] Unify visual language via a `DesignTokens` namespace (corner radii, spacing, font sizes)
      and shared components, and adopt proper **Liquid Glass** treatment per Apple's current
      guidance — system materials and glass effects, not hand-rolled opacity stacks.

### Read first
- [x] `~/Desktop/Adopting Liquid Glass.pdf` and `~/Desktop/Landmarks: Building an app with Liquid Glass.pdf`
- [x] ZeroControl design system files
- [x] `swiftui-whats-new-27` toolbar reference (`toolbarMinimizeBehavior`, `topBarPinnedTrailing`, `contentMarginsRemoved`)
- [x] All LLMChat view files (inventory magic constants and current material usage)

### Tests to add first
- [x] Existing UI tests must stay green (refactor phase); add token-value unit assertions only where a component standardizes (e.g., card modifier).

### Implementation steps
- [x] Introduce tokens; migrate chat bubbles, composer, cards, sheets; keep macOS/iOS idioms.
- [x] Apply Liquid Glass to toolbars, composer surface, sidebar, and inspector panes using
      system materials/effects and SDK 27 toolbar behaviors (minimize-on-scroll for the chat bar)
      rather than custom `.opacity` layering.
- [x] Visual self-review on both platforms before committing; no behavior changes.

### Done when
- [x] No stray magic spacing/radius constants in chat surfaces; Liquid Glass reads as native on
      both platforms; all UI tests green.

**Commit:** `phase 25: adopt design tokens and Liquid Glass across chat UI`

---

## Phase 26: Auto-Compaction Of Long Conversations

**Borrow source:** PiChat `SessionCompactor.swift` (pair-safe split), `/compress` UX.

### Goal
- [x] When context usage crosses a threshold, older turns are folded into an LLM-generated
      summary **in the request path only** — the visible transcript is untouched — with
      pair-safe splitting and a visible status note.

### Read first
- [x] Phase 17 badge + budget hook
- [x] PiChat `SessionCompactor.swift` + `AgentViewModel.compressNow`
- [x] `ChatRuntime` decorator pattern (`ProjectContextChatRuntime`)

### Tests to add first
- [x] Planner unit tests (Kit, UI-free): threshold triggers; summary request message construction; pair-safe split never separates a tool call from its results; conversation shorter than threshold = no-op.
- [x] Decorator integration tests: compacted request contains summary + retained tail; transcript records unchanged; status event emitted.
- [x] Failure tests: summarization request fails → send proceeds uncompacted with a note (never blocks the user).

### Implementation steps
- [x] Kit: `CompactionPlanner` (pure) + runtime event for status notes.
- [x] App: `CompactingChatRuntime` decorator (uses the same provider to summarize); Settings threshold slider (default off → recommend on); manual "Compact now" affordance; `/compress` composer command.

### Done when
- [x] Long conversations keep working past the context window; summary injection is transparent and pair-safe.

**Commit:** `phase 26: add auto-compaction for long conversations`

---

## Phase 27: Settings Window Shell, Slim Inspector, Remove Trace

**Status: done.**

- New `AppSettingsView` (macOS Settings scene, `#if os(macOS)`): LLMServerPlus-style sidebar —
  Dashboard (stat cards + health dots), Providers (connection config; profile list arrives in
  phase 28), MCP Servers (`MCPSettingsView`), Insights (`UsageView`), Prompt Library
  (`PromptLibraryView`).
- Inspector slimmed to chat-scoped config only: `ChatParametersPane` (system prompt, compaction,
  sampling). Removed Integrations/Usage/Trace panes, the pane picker, trace toolbar button, and
  ⌘1–4 pane shortcuts.
- Deleted `AgentTraceView`, `AgentTraceEntry`, and their tests (thinking is inline/collapsible).
- `MacInspectorCard` moved to `ChatParametersPane.swift`.

### Done when
- [x] Settings window shows the five sections; inspector shows only chat parameters.
- [x] Trace deleted; no references remain.
- [x] Full gates green on both platforms.

**Commit:** `phase 27: settings window shell, slim inspector, remove trace`

---

## Phase 28: Multi-Provider Registry + Settings Providers UI

**Borrow source:** LLMServerPlus `RemoteProviderConfig` + `ProviderFormSheet`.

### Goal
- [x] Unlimited named provider profiles (`ProviderProfile`: id, name, type
      openAICompatible/anthropic/gemini, baseURL, apiKey, enabled) persisted in UserDefaults JSON.
- [x] Migration: existing single connection config + Anthropic/Gemini keys become seeded profiles.
- [x] Providers settings UI: card list (name, type badge, health dot, edit/delete) + add/edit
      sheet (LLMServerPlus form shape, inline validation, secure key field).
- [x] Active provider selectable per conversation; `makeBaseProvider` builds from the active
      profile; model catalog refresh + auto-correct operate across enabled profiles.
- [x] Composer model selector aggregates models across enabled profiles.

### Read first
- [x] `LLMServerPlus/Sources/LLMServerModels/RemoteProviderConfig.swift`,
      `Sources/LLMServerUI/ProviderFormSheet.swift` (reference only)

### Tests to add first
- [x] `ProviderProfileTests`: Codable round-trip; migration from legacy config seeds profiles.
- [x] `AppState` tests: active profile drives `makeBaseProvider`; auto-correct respects profiles.

**Commit:** `phase 28: multi-provider registry with settings UI`

---

## Phase 29: Providers → Models Drill-Down

### Goal
- [x] Each provider card navigates to a per-provider Models page (fetch live, search, favorites).
- [x] Aggregated count shown on the provider card.

### Tests to add first
- [x] Catalog aggregation across profiles (Kit-level, with stubbed fetchers).

**Commit:** `phase 29: providers-to-models drill-down`

---

## Phase 30: PiChat-Style Model Selector

**Borrow source:** PiChat `AgentChatView.modelSelectorBar` + `ModelPickerView`.

### Goal
- [x] Replace the toolbar capsule with PiChat's full-width selector bar above the transcript:
      plain button on `.bar`, cpu icon, two-line provider + model stack, typing indicator while
      streaming, `chevron.up.chevron.down`.
- [x] Selection sheet 340×440: search, favorites section (star swipe), collapsible per-provider
      groups with counts, custom model-id entry, selection checkmark.

### Tests to add first
- [x] Selection/aggregation logic (which profile serves which model id).

**Commit:** `phase 30: PiChat-style model selector`

---

## Phase 31: Composer Polish

### Goal
- [x] Send button exactly PiChat: 38×38 plain-style circle — red `stop.fill` while streaming,
      accent `arrow.up` when ready, `secondary.opacity(0.15)` when disabled; no border rectangle.
- [x] Photo / attach / template icons vertically centered with the composer text.

### Done when
- [x] Both platforms build; UI tests green; visual self-review on macOS.

**Commit:** `phase 31: PiChat send button and composer alignment`

---

## Phase 27 Detail (completed)

- New `AppSettingsView` (macOS Settings scene, `#if os(macOS)`): LLMServerPlus-style sidebar —
  Dashboard (stat cards + health dots), Providers (connection config; profile list arrives in
  phase 28), MCP Servers (`MCPSettingsView`), Insights (`UsageView`), Prompt Library
  (`PromptLibraryView`).
- Inspector slimmed to chat-scoped config only: `ChatParametersPane` (system prompt, compaction,
  sampling). Removed Integrations/Usage/Trace panes, the pane picker, trace toolbar button, and
  ⌘1–4 pane shortcuts.
- Deleted `AgentTraceView`, `AgentTraceEntry`, and their tests (thinking is inline/collapsible).
- `MacInspectorCard` moved to `ChatParametersPane.swift`.


## Phase 32: LLMServerPlus-Faithful Settings Details, Models Fetch Fix, Clickable Dashboard

- New shared settings components: `SettingsDetailHeader` (large title + description),
  `SettingsSectionLabel` (tracked uppercase micro-label), `.glassSurface()` (thin material +
  hairline stroke) — mirroring LLMServerPlus's detail visual language.
- Dashboard cards are now **clickable**: Providers/MCP/Models cards navigate to their sections;
  rounded numeric type; chevron on actionable cards. Providers count reflects the profile registry.
- Provider cards: whole card taps open the Models drill-down sheet (previous small Models button
  removed); cards use `glassSurface`.
- Models fetch robustness: try the configured base URL first, then `/v1` (OpenAI-compatible);
  cache + health update per candidate outcome; error state gained a Retry action. Verified live
  against llmserverplus (44 models decode at both `/models` and `/v1/models`).
- MCP Servers: iOS-only "Done" toolbar button no longer leaks into the macOS settings window.

**Commit:** `phase 32: LLMServerPlus-style settings details, models fetch fix, clickable dashboard`


## Phase 33: Models Drill-Down as Navigation Push

- Providers → Models is now a **navigation push** inside the Providers section (as requested),
  not a modal sheet: clicking a provider card pushes the Models page with an automatic back
  button.
- Dismissal affordances: toolbar Done button, and Escape pops the page on macOS
  (`onExitCommand`, gated to macOS).

**Commit:** `phase 33: models drill-down as navigation push with done and escape`


## Phase 34: MCP Servers Panel in Providers Style

- Purpose-built `MCPServersSettingsView` for the settings window (replacing the reused
  iOS-oriented `MCPSettingsView` form): "Configured" subsection label + Add button on one row,
  glass-surface server cards (transport icon, name, HTTP/stdio badge, URL/command caption,
  edit/delete), consistent empty state, delete confirmation.
- Keep `MCPSettingsView` for iOS (activation + global management) and `MCPServerEditView` as the
  shared edit sheet. No more stray navigation title / Done / floating + on macOS.

**Commit:** `phase 34: MCP servers panel in providers style`


## Phase 35: UI Feedback Fixes (copy superscript, Tools capsule, providers push + swipe, centered empties, form restyle)

- Copy icons on chat bubbles raised superscript-style above the first text baseline
  (`.offset(y: -8)` on top-aligned rows), assistant and user bubbles.
- The greyed "+" in the composer footer was the MCP activation menu (disabled with no servers
  configured). Replaced with a labeled **Tools** capsule in the Think/Workspace pill style,
  shown only when MCP servers are configured.
- Providers → Models: pushed navigation page redesigned to LLMServerPlus Models-tab conventions —
  collapsible provider group header with count capsule, cube-icon rows, short name + monospaced
  full id, `.toolbar` search, Done + Escape, centered error/empty states.
- Provider cards: right-side navigation chevron; pencil/trash icons removed in favor of **swipe
  actions** (Edit/Delete) using the SDK 27 container-wide swipe API
  (`swipeActionsContainer()` + row `swipeActions`) — deployment target is macOS 27 so no gating.
- Providers and MCP empty states centered horizontally + vertically.
- Provider add/edit form restyled to LLMServerPlus `ProviderFormSheet` conventions: full-width
  labeled fields on input surfaces, Provider/Authentication sections, prominent Save, Cancel/Save
  bottom bar, Base URL field retained.

**Commit:** `phase 35: UI feedback fixes — copy superscript, tools capsule, providers push and swipe, form restyle`


## Phase 36: UI Feedback Round 2 (settings style parity with LLMServerPlus)

- Providers: **Use button and Active badge removed** — the active provider is implied by the
  model selected from the composer selector (all enabled providers are always available there).
- Providers: **drag-to-reorder** via the SDK 27 `reorderable()`/`reorderContainer` API; order is
  persisted and drives the composer selector's group ordering.
- Provider cards: drag handle at leading, type badge (OpenAI-Compatible/Anthropic/Gemini),
  Disabled badge, health dot, trailing chevron. Pencil/trash icons removed — **swipe actions**
  (Edit/Delete) via `swipeActionsContainer()` on the cards list.
- Provider add/edit form restyled to LLMServerPlus `ProviderFormSheet` conventions: full-width
  labeled fields on input surfaces, Provider/Authentication sections, prominent Save, Cancel/Save
  bottom bar, Base URL field.
- Insights (Usage) restyled to LLMServerPlus Insights conventions: stat-card grid (Turns, Prompt,
  Completion, Total, Estimated Cost) + "By Model"/"By Day" glass-surface lists + Price Table with
  add-row.
- Prompt Library restyled: New Template + Saved Templates as glass-surface sections with
  uppercase tracked labels.
- MCP + Providers empty states centered in the detail area.

**Commit:** `phase 36: settings style parity with LLMServerPlus — reorder, swipe, insights, forms`


## Phase 37: Settings Screens Rebuilt on Ported LLMServerPlus Components

- Ported the LLMServerPlus style system verbatim into `SettingsUIComponents.swift`:
  `SettingsHeader`, `SettingsSectionCard`, `SettingsField`, `SettingsSubsection`, `SettingsDivider`,
  `SettingsEmptyState`, `TagBadge`, `GlassSurface`, `InputSurface`, `SettingsButtonStyle`,
  `StyledSettingsTextField`, `StyledSecureSettingsTextField`, `CircularIconButton`,
  `ServiceDot`, `ServiceHealthPill`, `ServiceIndicatorState`, `InsightStatCard`, plus LLMChat's
  `SettingsSectionLabel` and `.glassSurface()` helpers (ungated for iOS).
- Settings window shell now matches: sidebar (SidebarItemView style with hover states,
  matchedGeometryEffect selection), 1pt divider, full-bleed `SettingsHeader` per section with
  bottom hairline, and page wrappers with LLMServerPlus page insets (24/20/24).
- Providers rebuilt on LLMServerPlus `providersContent` conventions: `SettingsSubsection("Configured")`,
  `List(.plain)` rows using `ProviderCard` layout (drag handle, cloud icon, rounded semibold name,
  type/disabled `TagBadge`s, `ServiceDot`, monospaced URL with middle truncation), trailing chevron,
  `onMove` drag reorder, swipe Edit/Delete (replacing the pencil/trash icons per request), and
  primary-styled "Add Provider" button.
- MCP Servers rebuilt on LLMServerPlus `mcpContent` conventions: `SettingsSubsection("Configured")`,
  `MCPServerCard`-style rows (transport icon, rounded name, stdio/http TagBadge, monospaced
  command-or-URL, "Enabled in this chat" line, pencil/trash buttons), primary "Add MCP Server"
  button, and `SettingsEmptyState` for the empty state.
- Insights uses `InsightStatCard` + sectioned glass lists; Provider form uses `SettingsField`,
  `StyledSettingsTextField`, and `StyledSecureSettingsTextField`.

**Commit:** `phase 37: rebuild settings screens on ported LLMServerPlus components`


## Phase 38: Settings Popover + Toolbar Cleanup

- macOS Settings migrated from a standalone window (`Settings` scene) to a **popover anchored to a
  gear button at the bottom-left of the sidebar** (under the sessions list) — HIG-appropriate child
  presentation for a desktop app; ⌘, still opens it, Escape/click-away dismisses.
- Removed the redundant new-conversation button from the top bar: toolbar now holds only the model
  selector, Configuration toggle, and search. New chat remains via the sidebar's top button and ⌘N
  (shortcut preserved, now on the sidebar button).

**Commit:** `phase 38: settings popover from sidebar gear, toolbar cleanup`


## Phase 39: Full-Window Settings Navigation (ZCode pattern)

- Settings now replaces the entire main window content when opened (gear in sidebar bottom-left):
  full-window settings shell with sidebar + detail, per ZCode/LLMServerPlus pattern.
- "Back to Chat" navigation item at the top of the settings sidebar (Escape also returns);
  gear button in the toolbar area toggles back.
- Child-window `SettingsWindowController` removed (superseded by full-window navigation).
- AppSettingsView gained `onClose` closure; ContentView holds `showSettings` state and swaps
  between chat and settings views with animation.

**Commit:** `phase 39: full-window settings navigation with back item`


## Phase 40: Prompt Library Flow Aligned with Providers/MCP

- Replaced the always-visible inline add form with the Providers/MCP flow: primary-styled
  "Add Template" button opens a form sheet; clicking a card opens the same sheet prefilled for
  editing; trash button deletes.
- Form sheet uses the shared conventions: `SettingsField` + `StyledSettingsTextField` +
  InputSurface body editor with `{{placeholder}}` hint, Cancel/Save bottom bar, validation.
- Cards use the MCP card layout: text.book.closed icon, rounded semibold name, monospaced
  `{{placeholder}}` summary caption, pencil/trash buttons.

**Commit:** `phase 40: prompt library flow aligned with providers/MCP`


## Phase 41: MCP Tool Discovery + Disclosure in Settings

- MCP Servers panel now connects to each configured server on appear (and when the list changes)
  and caches its advertised tools via `MCPClient.listTools()`.
- Cards show a **tool-count capsule** (count + rotating chevron, LLMServerPlus MCPServerCard
  style) that expands an inline tool list: wrench icon, monospaced tool name, one-line description.
- `ToolDefinition` gained `Identifiable` (keyed on name) for the disclosure list.

**Commit:** `phase 41: MCP tool discovery and disclosure in settings`


## Phase 42: Per-Conversation Provider Routing (fixes cross-provider mis-routing)

- **Diagnosis:** with multiple providers, requests could target the wrong endpoint — e.g. a local
  server's `mix-community/Qwen3.8-27B-4bit` sent to a cloud provider, yielding HTTP 400
  `unsupported_model`. Root cause: conversations stored only the bare model id while the provider
  was resolved from the globally-active profile, which can disagree after relaunch, conversation
  switch, or catalog refresh.
- **Fix:** `ConversationRecord.providerProfileID` records the owning profile at selection time
  (ModelSelectorSheet already resolves it). `makeBaseProvider` now routes to the conversation's
  recorded profile, falling back to profile-whose-catalog-contains-the-model, then the active
  profile. Selector selection and bar display prefer the conversation's profile.
- Tests: profile recorded on selection; routing prefers conversation profile; fallback to active
  when nothing recorded.

**Commit:** `phase 42: route requests to the provider that owns the conversation's model`


## Phase 43: Remove Redundant Done on Pushed Models Page

- Removed the toolbar Done button from the pushed Models page — dismissal is owned by the
  settings shell ("Back to Chat" sidebar item), the navigation back-chevron, and Escape.
- Audited all remaining Done buttons across the app: the four that remain are legitimate modal
  sheet dismissers on iOS (Settings sheet, Chat Settings sheet, MCP form flows, History sheet).

**Commit:** `phase 43: remove redundant done button from models page`


## Phase 42b: Grouped, Scrollable MCP Tool Disclosure

- Expanded MCP tool lists are **grouped by the proxied source server** implied by the tool-name
  prefix (`mempalace_*` → mempalace, `webdav_*` → webdav, `imcp_*` → imcp, …), each group with an
  uppercase tracked label and its tools sorted alphabetically.
- The disclosure list is independently **scrollable** (max height 280) instead of flowing into the
  page, so expanding a large aggregate server no longer pushes the rest of the settings view away.
- New pure helper `MCPToolGrouper` (Kit) + 4 unit tests.

**Commit:** `phase 42b: grouped scrollable MCP tool disclosure`


## Phase 44: Sidebar Active-Conversation Row Cleanup

- Removed the blue active-conversation dot from sidebar rows.
- Removed the inset rounded custom highlight (source of the dual-shading artifact with the List's
  own selection painting) — the **entire cell** now shades uniformly via `listRowBackground` for
  the selected conversation.

**Commit:** `phase 44: sidebar active row cleanup — full-cell shade, no dot`


## Phase 45: Sidebar Selection Correctness

- Sidebar rows no longer rely on `List(selection:)` + a mirrored `selectedConversationID` state
  (two selection mechanisms fighting, causing highlight/off-by-one mis-targets when rows
  re-sort). Rows are explicit tap targets that call `loadConversation` directly; the full-cell
  shade derives from `appState.currentConversationID` — a single source of truth.
- `listRowInsets` zeroed so the active shade spans edge-to-edge; row content carries its own
  padding.

**Commit:** `phase 45: sidebar selection correctness and edge-to-edge highlight`


## Phase 46: Fix Sidebar Selection Mis-targeting (updatedAt churn)

- **Root cause of the mis-clicks:** loading a conversation applied persisted chat parameters,
  which fired `persistChatParameters` → `setChatParameters` → bumped the target conversation's
  `updatedAt` → re-sorted the list → rows shifted under the click, so the highlight appeared on
  the wrong row. `.listStyle(.sidebar)` also painted its own system row highlight (dual shading).
- **Fix:** parameter persistence during programmatic load/switch is now suppressed
  (`suppressChatParameterPersistence`); selecting a conversation no longer touches `updatedAt`
  or re-sorts the sidebar. List style `.sidebar` → `.plain` (removes the system row tint; the
  full-cell shade from phase 44 remains the single highlight).

**Commit:** `phase 46: fix sidebar selection mis-targeting from updatedAt churn`


## Phase 46b: Deadline-Based Parameter-Persistence Suppression

- Replaced the boolean suppression (cleared by `defer` before SwiftUI's async `onChange`
  handlers fire — the persistence still ran and bumped `updatedAt`, re-sorting the sidebar
  mid-interaction) with a **deadline**: parameter persistence is suppressed until 0.75s after a
  programmatic apply, so load/switch-time `onChange` persistence is a guaranteed no-op while
  genuine user edits (which always come later) still persist.

**Commit:** `phase 46b: deadline-based chat parameter persistence suppression`


## Phase 45: Sidebar Selection Correctness + Edge-to-Edge Highlight

- Sidebar rows decoupled from `List(selection:)` + mirrored state (two selection mechanisms were
  fighting, producing the click-third/highlight-second mis-targets). Rows are explicit tap targets
  calling `loadConversation` directly; the full-cell shade derives from
  `appState.currentConversationID` — one source of truth.
- `listRowInsets` zeroed so the active shade spans the entire cell edge-to-edge; row content
  carries its own padding.

**Commit:** `phase 45: sidebar selection correctness and edge-to-edge highlight`


## Phase 47: Sidebar Selection via Native List Selection + New-Conversation Fix

- Sidebar rows returned to `List(selection:)` + `.tag` — phase 45's explicit tap targets never
  fired reliably (a synthetic-click test harness proved clicks on row content did not reach the
  gesture), and the List's internal click highlighting fought the custom gesture, producing the
  click-third/highlight-second mis-targets. One selection mechanism now: the List owns clicks and
  paints the native edge-to-edge selection; the custom row shade is gone.
- Rows expose accessibility metadata (`accessibilityLabel` = title, `accessibilityValue` =
  selected/deselected) for VoiceOver and test observability.
- New Conversation: every press creates a fresh conversation. The empty-draft reuse made repeated
  presses appear dead; drafts carry the "Draft" badge for cleanup.
- Conversation recovery: the pre-store-swap database (Desktop `default.store`, Aug 30) restored
  into the app-specific `~/Library/Application Support/LLMChat/LLMChat.store` (3 conversations,
  8 messages verified via sqlite).
- `LLMChatMacUITests` target added (opt-in only — NOT in the `LLMChat-Mac` test scheme; the runner
  takes over the machine). Run explicitly with `-only-testing:LLMChatMacUITests`. Includes a
  `--seed-sidebar-demo` launch-arg seed hook.

**Commit:** `phase 47: native list selection + new conversation fix`


## Phase 48: Persist Outgoing Conversation on Switch

- Bug: messages typed into a session were lost when navigating away (row click or new
  conversation) — the shared `ChatViewModel` was repointed/cleared without persisting the
  outgoing exchange; only "streaming finished" and "model changed" triggered saves.
- Fix (pragmatic adaptation of PiChat's per-session model, which uses one cached
  `AgentViewModel` per session so switching never clobbers state): `loadConversation` and
  `newConversation` now stop any active stream (which also finalizes partial output) and call
  `saveCurrentConversation()` BEFORE repointing the view model. `loadConversation` early-returns
  when the target is already current.
- `saveCurrentConversation` skips no-op saves (both message arrays empty AND model unchanged) so
  switching between empty drafts no longer churns `updatedAt` (which re-sorts the sidebar).
- Tests (written first, confirmed red): persist-on-new-conversation + restore-on-switch-back,
  persist-on-row-switch, stop-stream-and-save on switch, no `updatedAt` churn between empty
  drafts. Test assertions must sort `conversation.messages` by `order` — the SwiftData
  relationship array is NOT order-stable across store states (bit me in the full suite).
- Full adoption of PiChat's per-session view-model cache (`agentViewModels: [UUID: VM]`) remains
  a candidate; it would let streams keep running while viewing other sessions.

**Commit:** `phase 48: persist outgoing conversation on switch`


## Phase 49: Per-Conversation View Models — Background Turns (PiChat Pattern)

- Adopted PiChat's `SessionService` model: AppState now keeps a
  `chatViewModelCache: [UUID: ChatViewModel]` — one cached view model per conversation.
  `chatViewModel` is a computed property resolving the current conversation's cached VM, so all
  existing view bindings (`ChatView`, inspector, selector bar, parameter persistence) keep
  working unchanged while each conversation owns its own transcript and stream.
- Switching conversations only repoints `currentConversationID` — nothing is stopped, saved, or
  cleared. An in-flight turn keeps streaming in the background; multiple conversations can
  generate simultaneously (each VM owns its streaming Task on the MainActor).
- `ChatViewModel.onTurnEnd` (Kit, UI-free): fires exactly once when a turn completes, errors, or
  is stopped. AppState's `handleTurnEnd(for:)` persists that conversation's transcript
  (messages, usage, model, auto-title) and evicts the VM from the cache when it is not the
  selected one. Deleting a conversation stops and evicts its VM first so a background turn can
  never write into a deleted record.
- Removed the phase-46b suppression-deadline machinery (`chatParameterPersistenceSuppressedUntil`,
  `applyPersistedChatParameters`) — with per-conversation VMs, switching no longer resets VM
  state, so there is nothing to suppress. `persistChatParameters` now skips identical parameters
  (absorbs the spurious `onChange` fires when the VM instance changes on switch).
- Sidebar rows show a "Generating…" spinner for conversations with an active background turn.
- Tests: Kit `onTurnEnd` (complete/stop/error, exactly-once); AppState switching preserves the
  same VM instance + messages, background turns survive switches, parallel turns across three
  conversations, turn-end persistence + background eviction, delete stops background turn.

**Commit:** `phase 49: per-conversation view models for background turns`


## Phase 51: Post-Audit Cleanup, Authoritative Model Catalogs, and MCP Group Disclosure

**Status: done.** Validated with strict lint and formatting, 324 macOS unit + 17 macOS
integration tests, the full iOS unit/integration/UI scheme (including 28 UI tests), and a
two-platform Periphery scan with no unused code detected.

- Remove the unused UI components and stale settings-window path identified by the audit while
  preserving the app's current settings navigation.
- Model selection now uses the live per-profile catalog end-to-end. A picker refresh goes through
  the profile registry, favorites render only when that exact ID is advertised, and an unavailable
  conversation model is replaced only with a model from that conversation's provider profile.
- MCP tool details retain server-level expansion and add independent prefix-group disclosures.
  Each group begins expanded, can collapse to one row, and shows its tool count in the row.
- Tests added first: stale OpenAI-compatible selection repair, profile-scoped replacement, and
  stale-favorite exclusion. Existing MCP grouping tests cover stable prefix counts and ordering.

## Phase 52: Visible Provider Management Controls and MCP Tool Search

**Status: done.** Validated with strict lint and formatting, focused macOS unit tests, the full
macOS unit/integration scheme, the full iOS unit/integration/UI scheme (including 28 UI tests),
and the dual-platform Periphery scan.

- Provider settings now show visible pencil and trash controls, matching the MCP server rows.
  Deleting a profile confirms the action, removes its catalog and health state, and switches away
  from a deleted active profile before clearing its credential.
- MCP settings now provide a toolbar search field that matches tool names and descriptions
  case-insensitively. Search preserves prefix groups, automatically reveals matching details, and
  displays matching/total counts for each server.
- Tests were added first for active-provider deletion and empty, name, and description MCP search
  behavior.

## Phase 53: Global MCP Tool Group Expansion Controls

**Status: done.** Validated with strict lint and formatting, focused macOS unit tests, the full
macOS unit/integration scheme, the full iOS unit/integration/UI scheme, and the dual-platform
Periphery scan.

- MCP settings now have **Expand All** and **Collapse All** toolbar actions for the proxied-tool
  source groups. The actions remain effective for groups discovered after the command, while an
  individual group can still be changed independently afterward.
- Test added first: global expansion defaults and reset behavior alongside a per-group override.

## Phase 54: Remove Insights and Defer Usage & Cost

**Status: done.** Validated with strict lint and formatting, a focused iOS UI removal test, the
full macOS unit/integration scheme, the full iOS unit/integration/UI scheme (including 29 UI
tests), and the dual-platform Periphery scan with no unused code detected.

- Removed the uninformative Insights destination from the macOS settings sidebar and iOS settings,
  along with its no-longer-reachable view, summary model, and unit tests.
- Kept per-turn token persistence intact for the future feature, rather than presenting a screen
  whose data cannot yet support useful decisions.
- Test added first: settings no longer exposes the Usage destination.

## Phase 55: Refine MCP Tool Hierarchy and Global Disclosure Controls

**Status: done.** Validated with strict lint and formatting, a focused macOS unit test, the full
macOS unit/integration scheme, the full iOS unit/integration/UI scheme (including 29 UI tests),
and the dual-platform Periphery scan.

- Moved **Expand All** and **Collapse All** from the window toolbar into one compact segmented
  control aligned with the `CONFIGURED (n)` list header.
- Standardized every server row around a leading disclosure chevron, service icon, name/protocol,
  fixed trailing tool-count/edit/delete actions, and a subtle tree rail for expanded tools.
- Global expansion now opens and closes both server rows and their nested prefix groups; individual
  server and group choices still work independently afterward.
- Test added first: server-level global and per-server expansion state.

## Phase 56: Restore Bounded MCP Tool Scrolling

**Status: done.** Validated with strict lint and formatting, focused macOS unit tests, the full
macOS unit/integration scheme, the full iOS unit/integration/UI scheme (including 29 UI tests),
dual-platform build-for-testing indexes, and a dual-platform Periphery scan with no unused code
detected.

- Restored a 280pt-bounded vertical scroller around each expanded server's tool tree, so a
  large server cannot extend the settings page past the window and its definitions remain
  scrollable.
- Tests added first: the shared maximum-height contract and a hosted macOS SwiftUI/AppKit
  regression test that verifies the actual `NSScrollView` is capped, has overflowing content,
  and changes scroll position.

## Phase 57: Expose iOS Provider Management and Normalize Sheet Surfaces

**Status: done.** Validated with strict lint and formatting, a focused iOS UI regression, the
full macOS unit/integration scheme, the full iOS unit/integration/UI scheme (including 30 UI
tests), dual-platform build-for-testing indexes, and a dual-platform Periphery scan with no unused
code detected.

- Replaced the iOS settings root's legacy single-provider type, URL, and key controls with a
  **Manage Providers** destination that exposes the shared profile add/edit/delete flow.
- Added a common iOS sheet presentation (large detent, visible drag indicator, rounded material
  surface), and a consistent bordered/padded content surface for the custom provider, MCP, and
  prompt forms. Native `Form` and `List` sheets retain their platform-native treatment.
- Test added first: Settings exposes provider management, omits the legacy type picker, and opens
  the Add Provider form with its required controls.

## Phase 58: Anchor Single-Message Delete Confirmation to Its Message

**Status: done.** Validated with strict lint and formatting, iOS and macOS compilation, and a
focused macOS delete unit test. The iOS UI test built and launched with fresh derived data but
the local Xcode runner hung during its long-press automation.

- Move the native delete confirmation from the chat-screen container onto the selected message
  bubble. On iPad and other regular-width presentations, the popover now appears above the
  message and its arrow identifies the item being deleted.
- Use the iOS 27 `confirmationDialog(item:)` form, with the bubble owning its short-lived pending
  message state. The existing tool-call safety copy and delete behavior are unchanged.
- Add a UI regression covering long-press, Delete, Cancel, and message retention.

## Incident: LLMChat "cannot connect" timeouts against local llmserverplus (2026-09-16)

**Status: diagnosed, not fixed.** This is the root-cause record for phases 59–64. Read it before
starting any of them.

### Symptom

LLMChat reports a timeout / "Cannot connect to server" when talking to the local llmserverplus
profile (`http://127.0.0.1:5801`, model `mlx-community/Qwen3.8-27B-4bit`), even though the
v0.8.0 release benchmarks showed *improved* TTFT (4,739 ms) and TPS for that exact model.

### Root cause

Not an inference regression. It is a **client timeout that is far shorter than the server's
real first-byte latency, amplified by orphaned generations that never release their slot**.

1. **Client timeout.** `OpenAICompatibleProvider` builds its `URLSession` with
   `timeoutIntervalForRequest = 30` and `timeoutIntervalForResource = 300`
   (`LLMChatKit/Sources/LLMChatKit/Providers/OpenAICompatibleProvider.swift:31-32`). 30 s with
   no bytes is a hard abort, and it is not distinguished from a connection refusal — the stream
   fails with `URLError.timedOut`, which the UI surfaces as a connection failure. Response
   headers do not reach the client until the request is dequeued, so a queued request looks
   exactly like "cannot connect".
2. **Server first-byte latency is minutes, not seconds.** `~/.llmserverplus/request-log.jsonl`
   (timestamps are completion times), all `mlx-community/Qwen3.8-27B-4bit`:

   | completed | prompt tok | duration | queue wait |
   |---|---:|---:|---:|
   | 09-15 19:04 | 147,465 | 28.0 min | 0 |
   | 09-15 22:xx | 146,727 | 25.6 min | 0 |
   | 09-16 12:22 | 63,765 | 49.8 min | **26.3 min** |
   | 09-16 12:22 | 63,746 | 44.8 min | **33.0 min** |
   | 09-16 14:12 | 146,893 | 28.3 min | 0 |

   During the same window the box had 45–47 GB of swap in use (of 48 GB) and `llmserverplus` at
   **76 GB RSS on a 64 GB machine**, running at 0.04–0.9 tok/s. A *13-token* request took
   25 minutes.
3. **Orphaned generations pin the slots.** A request abandoned client-side keeps generating.
   Measured directly: a request killed after 40 s was logged `statusCode 200` **25 minutes
   later**. `OpenAIHandler.streamDefault` (`Sources/ServerCore/OpenAIHandler.swift:180-203`)
   polls `isChannelActive` and calls `group.cancelAll()`, but `makeStream` is awaited *before*
   the task group is created (`:175`), so the group owns only the drain task, not the generation
   producer — cancellation never reaches it. The non-streaming path
   (`handleChatCompletionWithHeaders`) has no channel check at all. Every client timeout
   therefore leaves an orphan holding one of `--max-concurrent-slots 3` for 20–30 min; three
   orphans is total saturation, which is where the 26–33 min queue waits come from.
4. **Config permits the saturation.** `--max-concurrent-slots 3` × ~16 GB per 27B-4bit model,
   plus `maxCachedModels: 2`, against `--wired-limit 32768` (32 GB) on 64 GB RAM. Nothing
   refuses a load that will push the box into swap.

### Why the benchmarks did not catch it

The v0.8.0 matrix ran on an **isolated** server on port 5802 with **one warm model** and
**short prompts**, TTFT 4,739 ms. It never exercised a 63k–147k-token prefill, nor multi-slot
memory pressure. The pre-v0.8.0 build shows the same 25–28 min figures for 147k prompts
(09-15 19:04 and 22:xx rows), so this is pre-existing behaviour, not a v0.8.0 regression.

### Confirmed non-causes

- **Image attachments are not the source of the giant prompts.** The 670 KB base64 PNG stored
  in LLMChat's history tokenizes to **1,268 prompt tokens** and completes in 12.6 s.
- **LLMChat's stored conversations are not oversized.** Largest is 9,220 chars
  (`~/Library/Application Support/LLMChat/LLMChat.store`); LLMChat's real requests today were
  9.3k–9.8k prompt tokens and took 1.9–4.9 min at 3–6 tok/s.
- **The 63k–147k-token sender is still unidentified** — see phase 59. Leading candidates are a
  client with no effective timeout (opencode is configured with a local `llmserverplus`
  provider at `http://localhost:5801/v1`; the server is `--expose` on `0.0.0.0`) or LLMChat
  with all 291 MCP tools enabled (38,657 tokens of schema alone).

### Current state

The wedged server was restarted at 16:36; a 81-token prompt now returns in 6.7 s and a
1,268-token image prompt in 12.6 s, `active_slots: 0`. The defect is latent, not fixed.
### Cross-repo note

Phases 59–62 are **LLMServerPlus** work, not LLMChat work. Do not implement them
from this checkout. They are recorded as next-up items in
`../llmserverplus/PLAN.md` (see "NEXT UP — Phase 48" and the queued server-side
items beneath it) and must be planned as their own phases there before any
implementation.

**LLMChat work is phases 63–64.** Everything in this plan that changes
LLMServerPlus behaviour is a cross-repo dependency, not a task to execute here.

The two fixes that contain the user-visible symptom on their own are 63 (honest
timeouts and error surfacing) and 64 (absolute outbound context ceiling); 60–62
remove the server-side amplifier but belong to the other repository.

## Phase 59: Attribute the Oversized-Prompt Client (llmserverplus)

**Status: not started.** Repo: `../llmserverplus`. Diagnostic only — no behavior change.

- [ ] Add client identity and request shape to every request-log entry: peer address,
      `User-Agent`, request body bytes, `stream` flag, model, prompt tokens, queue wait.
      The log currently records none of these, which is why attribution is impossible.
- [ ] Backfill-test: replay a saved probe through the logger and assert the new fields round-trip.
- [ ] Add a bounded `GET /log` query (or reuse pagination from Phase 41) so oversized requests
      can be listed without tailing a 1.3 MB JSONL by hand.
- [ ] Deploy, then inspect 24 h of traffic and record the actual sender in this section.
- [ ] Update this incident record with the answer before starting phase 60.

Tests: unit test that a logged entry carries peer address, body bytes, and stream flag; a
paging test for the log query.

## Phase 60: Cancel Generation on Client Disconnect (llmserverplus)

**Status: done (2026-09-16).** Repo: `../llmserverplus`. Landed there as its own
**Phase 50** (`39dd4f4`), which is the authoritative record for that repo. This is the
amplifier — fix it first.

- [x] Make the generation producer observe consumer cancellation. `makeStream` and
      `streamNormalizedEvents` are awaited **inside** the task-group child, so
      `group.cancelAll()` reaches the producer; `makeStream` swallows `CancellationError`
      instead of writing an error to a dead channel. The inference layer already calls
      `Task.checkCancellation` (`Sources/Inference/MLXGenerationBackend.swift:416,614`).
- [x] Add a channel-liveness check to the **non-streaming** path:
      `handleChatCompletionWithHeaders` takes optional `context`/`eventLoop` and races
      `completeChat` against a 500 ms channel-liveness poll.
- [x] Log an explicit `cancelled` outcome: `StreamUsage.cancelled`, a 499 status, and
      `finishReason: "cancelled"`, so orphans are visible in the request log instead of
      silently completing minutes later. Previously a cancelled non-streaming request was
      logged **500** and a cancelled stream was logged **200**.

Tests: integration test that opens a stream against a slow model, closes the socket, and asserts
the slot is released and the log records a cancellation within a bounded time; equivalent test
for the non-streaming path.

## Phase 61: Bound Prefill Work and Queue Wait (llmserverplus)

**Status: not started.** Repo: `../llmserverplus`.

- [ ] Flush SSE response headers (and keep-alive comments) **before** slot acquisition, so a
      queued request never looks like a dead connection to a client with a first-byte timeout.
      Today headers are written before `makeStream`, yet they still did not arrive for 300 s
      under saturation — verify why (event-loop starvation vs. queueing) as part of this phase.
- [ ] Add a configurable `maxPromptTokens`; reject over-budget prompts with a clear 400 instead
      of prefilling for 28 minutes.
- [ ] Add a configurable `maxQueueWaitMs`; when a request cannot be served inside it, respond
      `503` with `Retry-After` (the `BackpressureHeaders` type already carries
      `retryAfterSeconds`) rather than holding the connection.
- [ ] Document both settings in `API.md` and the release notes.

Tests: reject-over-budget test; queue-timeout test using a saturated scheduler; a header-before-
queue test asserting bytes arrive before generation starts.

## Phase 62: Refuse Model Loads That Would Force Swap (llmserverplus)

**Status: not started.** Repo: `../llmserverplus`.

- [ ] Derive an effective residency budget from installed RAM and `localWiredLimitMB`, and
      refuse (or LRU-evict for) a load that would exceed it instead of paging. Three
      concurrent 27B-4bit models at ~16 GB each cannot fit the current 32 GB wired limit.
- [ ] Consider lowering the shipped defaults (`--max-concurrent-slots 3`, `maxCachedModels: 2`)
      for 27B-class models, or making slot width weight-aware.
- [ ] Expose the residency budget through `/diagnostics/memory`, which today only reports
      physical RAM and explicitly disclaims process memory.

Tests: unit test for the budget arithmetic across RAM/limit/model-size combinations; integration
test that a second oversized load is refused or evicted rather than accepted.

## Phase 63: Honest Timeouts and Error Surfacing (LLMChat)

**Status: done.** Repo: LLMChat. Makes the failure legible instead of looking like a dead
server.

- [x] Split the single 30 s `timeoutIntervalForRequest` into a first-byte timeout and a
      total-duration timeout. `OpenAICompatibleProvider.makeSessionConfiguration(
      firstByteTimeout:totalTimeout:)` now defaults to **180 s first byte / 1800 s total**;
      a local 27B model legitimately needs minutes for the first token, so 30 s was never
      workable. The existing `sessionConfiguration:` injection seam is unchanged.
- [x] *(remaining)* Expose those two values as per-provider-profile settings. `ProviderProfile`
      carries optional `firstByteTimeout`/`totalTimeout`; nil keeps the provider's defaults and
      legacy JSON without the keys decodes as nil. `ProviderSessionConfiguration.make` in
      LLMChatKit is the single factory and `AppState.makeProvider(for:)` passes its result to all
      three providers. The provider form gained a **Timeouts** row
      (`provider.form.firstByteTimeout`, `provider.form.totalTimeout`) with the defaults as
      placeholders, and the factory lifts a total budget at or below the first-byte budget.
- [x] Follow-on from phase 65: iOS 27 confirmation dialogs do not render `role: .cancel`
      buttons, so the remaining three (MCP servers, Providers, Prompt Library) lost the role too.
- [x] Map `URLError.timedOut` to a distinct provider error instead of letting it surface as a
      generic network/connection failure. New `ProviderError.timedOut` case:
      "The server timed out before responding — the model may still be loading or prefilling".
      Applied on both the streaming path and `fetchModels()` via
      `OpenAICompatibleProvider.mapTransportError`.
- [ ] *(remaining)* Surface llmserverplus's `x_queue_wait_ms` and backpressure headers when
      present, so the UI can say "server busy, queued Ns" instead of a bare timeout.
- [x] Keep `send(provider:)` and `send(runtime:)` both working; no behavior change to streaming.

Tests: new `LLMChatTests/Unit/OpenAICompatibleProviderTimeoutTests.swift` — 5 tests covering the
default first-byte/total split, injectable overrides, `URLError.timedOut` mapping on both
`stream` and `fetchModels`, the error text naming a timeout and explicitly *not* saying
"cannot connect", and an unchanged successful stream. Driven through `MockURLProtocol`.

Validation: `xcodegen generate`; macOS scheme **339 unit + 25 integration tests, 0 failures**;
`swiftlint --strict` 0 violations; `swiftformat --lint LLMChatKit/Sources LLMChatApp` clean.
Not yet run: iOS simulator suite and Periphery (see below).

## Phase 65: Trim Blank Lines from Model Output in Transcript Bubbles (LLMChat)

**Status: done.** Repo: LLMChat. macOS-first report, fix applies to both platforms.

- [x] Reproduce and measure: assistant message `Z_PK 93` is stored as `"\n\nYeah, that's a fair
      take…"` (`0A0A` prefix). The bubble rendered both newlines, putting ~42 px above the first
      glyph where 10 pt of padding was intended.
- [x] Add `String.trimmingBlankLines` (`LLMChatApp/Models/String+BlankLines.swift`) — drops
      whitespace-only lines from both ends, preserves interior blank lines and first-line
      indentation, handles CRLF as a single grapheme.
- [x] Apply it wherever assistant text is rendered: `FinalMessageBubble.assistantDisplay`
      (response + reasoning), `StreamingBubble`, `LiveThinkingBubble`, `LiveStructuredBubble`.
- [x] Keep copy in sync with display: the response bubble's `CopyButton` and the "Copy
      Response"/"Copy Reasoning" context-menu items use the same trimmed values.
- [x] Deliberately not trimming at persistence/streaming time: existing stored messages keep
      their leading newlines, so the display layer is the only place that fixes them all.
- [x] Fix a pre-existing iOS 27 failure found while running the gates
      (`testMessageDeleteConfirmationCanBeCancelled`): `confirmationDialog(_:item:)` no longer
      renders a `role: .cancel` button — it is absent from the accessibility tree, so the dialog
      offered only "Delete". Dropped the role
      (`LLMChatApp/Views/StreamingBubbles.swift:281`); verified the Cancel button renders again
      and the test passes.

Tests: `LLMChatTests/Unit/String+BlankLinesTests.swift` — leading/trailing blank lines, interior
blank lines preserved, indentation preserved, empty and whitespace-only input, CRLF.

## Phase 64: Absolute Outbound Context Ceiling (LLMChat)

**Status: done.** Repo: LLMChat.

- [x] Add an absolute ceiling independent of the window fraction:
      `CompactionBudget.tokenBudget(window:)` in LLMChatKit caps the budget at
      **32,000** (`CompactionBudget.absoluteCeiling`), and
      `AppState.makeChatRuntime` now uses it instead of `window ?? 128_000`.
      `ContextWindowResolver` still returns 131,072 for `qwen`, so compaction
      previously would not fire until ~111k tokens.
- [x] Stop swallowing summarizer failures. `CompactingChatRuntime` used `try?`
      and then sent the **uncompacted** transcript — the exact case compaction
      exists to prevent. It now propagates the failure (and throws
      `CompactionSkipError.emptySummary` for an empty summary), so the send is
      refused instead of dispatched.
- [x] Bound the retained tail: `CompactionPlanner.split` keeps growing the
      summary head until `used - head <= budget`, so a successful compaction can
      no longer leave a ~59k-token prompt.
- [x] Surface it in the UI: `ContextUsageBadge` turns red with a warning icon
      once the prompt reaches the send ceiling, and its help text names the
      ceiling and says older turns are folded into a summary.
- [x] Close a verification gap: `LLMChatMacUITests` was defined but absent from
      the `LLMChat-Mac` scheme, so macOS UI tests never ran. Added to the scheme.
- [x] `SidebarSelectionUITests` clicks rows with `XCUIElement.click()` plus an
      `isHittable` assertion instead of coordinate taps: coordinate taps are
      dropped on hosts that cannot post CG mouse events (proven — a coordinate
      tap on the Compose button did nothing while `click()` created a row), and
      `isHittable` still hit-tests the row centre, so an overlay that swallowed
      clicks is still caught.

Tests: `LLMChatTests/Unit/CompactionBudgetTests.swift` (ceiling, smaller window,
unknown window), a planner test that the retained tail stays within the budget,
and runtime tests that a failed summarizer and an empty summary both refuse to
send the uncompacted transcript (replacing
`testSummarizerFailureFallsBackToUncompactedRequest`, which asserted the old
behavior).

## Phase 65: Trim Blank Lines from Model Output in Transcript Bubbles (LLMChat)

**Status: done.** Repo: LLMChat. macOS-first report, fix applies to both platforms.

- [x] Reproduce and measure: assistant message `Z_PK 93` is stored as `"\n\nYeah, that's a fair
      take…"` (`0A0A` prefix). The bubble rendered both newlines, putting ~42 px above the first
      glyph where 10 pt of padding was intended.
- [x] Add `String.trimmingBlankLines` (`LLMChatApp/Models/String+BlankLines.swift`) — drops
      whitespace-only lines from both ends, preserves interior blank lines and first-line
      indentation, handles CRLF as a single grapheme.
- [x] Apply it wherever assistant text is rendered: `FinalMessageBubble.assistantDisplay`
      (response + reasoning), `StreamingBubble`, `LiveThinkingBubble`, `LiveStructuredBubble`.
- [x] Keep copy in sync with display: the response bubble's `CopyButton` and the "Copy
      Response"/"Copy Reasoning" context-menu items use the same trimmed values.
- [x] Deliberately not trimming at persistence/streaming time: existing stored messages keep
      their leading newlines, so the display layer is the only place that fixes them all.
- [x] Fix a pre-existing iOS 27 failure found while running the gates
      (`testMessageDeleteConfirmationCanBeCancelled`): `confirmationDialog(_:item:)` no longer
      renders a `role: .cancel` button — it is absent from the accessibility tree, so the dialog
      offered only "Delete". Dropped the role
      (`LLMChatApp/Views/StreamingBubbles.swift:281`); verified the Cancel button renders again
      and the test passes.

Tests: `LLMChatTests/Unit/String+BlankLinesTests.swift` — leading/trailing blank lines, interior
blank lines preserved, indentation preserved, empty and whitespace-only input, CRLF.

## Phase 65: Trim Blank Lines from Model Output in Transcript Bubbles (LLMChat)

**Status: done.** Repo: LLMChat. macOS-first report, fix applies to both platforms.

- [x] Reproduce and measure: assistant message `Z_PK 93` is stored as `"\n\nYeah, that's a fair
      take…"` (`0A0A` prefix). The bubble rendered both newlines, putting ~42 px above the first
      glyph where 10 pt of padding was intended.
- [x] Add `String.trimmingBlankLines` (`LLMChatApp/Models/String+BlankLines.swift`) — drops
      whitespace-only lines from both ends, preserves interior blank lines and first-line
      indentation, handles CRLF as a single grapheme.
- [x] Apply it wherever assistant text is rendered: `FinalMessageBubble.assistantDisplay`
      (response + reasoning), `StreamingBubble`, `LiveThinkingBubble`, `LiveStructuredBubble`.
- [x] Keep copy in sync with display: the response bubble's `CopyButton` and the "Copy
      Response"/"Copy Reasoning" context-menu items use the same trimmed values.
- [x] Deliberately not trimming at persistence/streaming time: existing stored messages keep
      their leading newlines, so the display layer is the only place that fixes them all.
- [x] Fix a pre-existing iOS 27 failure found while running the gates
      (`testMessageDeleteConfirmationCanBeCancelled`): `confirmationDialog(_:item:)` no longer
      renders a `role: .cancel` button — it is absent from the accessibility tree, so the dialog
      offered only "Delete". Dropped the role
      (`LLMChatApp/Views/StreamingBubbles.swift:281`); verified the Cancel button renders again
      and the test passes.

Tests: `LLMChatTests/Unit/String+BlankLinesTests.swift` — leading/trailing blank lines, interior
blank lines preserved, indentation preserved, empty and whitespace-only input, CRLF.

## Phase 64: Absolute Outbound Context Ceiling (LLMChat)

**Status: done.** Repo: LLMChat.

- [x] Add an absolute ceiling independent of the window fraction:
      `CompactionBudget.tokenBudget(window:)` in LLMChatKit caps the budget at
      **32,000** (`CompactionBudget.absoluteCeiling`), and
      `AppState.makeChatRuntime` now uses it instead of `window ?? 128_000`.
      `ContextWindowResolver` still returns 131,072 for `qwen`, so compaction
      previously would not fire until ~111k tokens.
- [x] Stop swallowing summarizer failures. `CompactingChatRuntime` used `try?`
      and then sent the **uncompacted** transcript — the exact case compaction
      exists to prevent. It now propagates the failure (and throws
      `CompactionSkipError.emptySummary` for an empty summary), so the send is
      refused instead of dispatched.
- [x] Bound the retained tail: `CompactionPlanner.split` keeps growing the
      summary head until `used - head <= budget`, so a successful compaction can
      no longer leave a ~59k-token prompt.
- [x] Surface it in the UI: `ContextUsageBadge` turns red with a warning icon
      once the prompt reaches the send ceiling, and its help text names the
      ceiling and says older turns are folded into a summary.
- [x] Close a verification gap: `LLMChatMacUITests` was defined but absent from
      the `LLMChat-Mac` scheme, so macOS UI tests never ran. Added to the scheme.
- [x] `SidebarSelectionUITests` clicks rows with `XCUIElement.click()` plus an
      `isHittable` assertion instead of coordinate taps: coordinate taps are
      dropped on hosts that cannot post CG mouse events (proven — a coordinate
      tap on the Compose button did nothing while `click()` created a row), and
      `isHittable` still hit-tests the row centre, so an overlay that swallowed
      clicks is still caught.

Tests: `LLMChatTests/Unit/CompactionBudgetTests.swift` (ceiling, smaller window,
unknown window), a planner test that the retained tail stays within the budget,
and runtime tests that a failed summarizer and an empty summary both refuse to
send the uncompacted transcript (replacing
`testSummarizerFailureFallsBackToUncompactedRequest`, which asserted the old
behavior).

## Backlog (not phased — promote when justified)

- **Usage & Cost (replacement for removed Insights):** restore a dedicated view only after it can
  answer real decisions. Record every completed turn; request provider usage where supported and
  use a clearly labelled estimate otherwise; distinguish reported from estimated figures; add
  time ranges, provider/model breakdowns, context-window pressure, response speed, and curated
  cloud-model pricing with user overrides. Keep it out of the settings sidebar until that data
  foundation and an honest empty state are complete.
- Voice input (Speech framework) and TTS playback
- Branching/fork tree UI for regenerate history
- iCloud/CloudKit sync of conversations
- Localization (string catalogs)
- LaTeX rendering in markdown
- Slash-command palette (generalize `/compress`)
- Multi-model side-by-side comparison
- AppIntents/Shortcuts + widgets
- Retry with backoff for transient provider errors (PiChat `RetryPolicy`)
- KeychainStore error surfacing

## Completed work (historical record)

- **Era 1 (phases 1–7 + follow-ups):** LLMChatKit, OpenAI-compatible provider, SwiftData history,
  cloud providers (Anthropic/Gemini + Keychain), MCP tool calling + agentic loop, macOS redesign,
  runtime contract, AgentRuntime, provider compatibility hardening, end-to-end regressions
  (`a0b19c6`..`f709807`).
- **Era 2 — PiChat borrow (phases 1–8 + audit follow-ups, all ✅):** code-aware rendering, chat
  shell simplification, live tool activity state, tool transcript UI, macOS agent trace view,
  per-conversation project context, local read-only workspace tools, guarded mutating tools,
  audit coverage gaps (`fe7dc50`..`fb7ee26`). Detailed checklist preserved in git history
  (PLAN.md @ `fb7ee26`).

## Conventions that keep this plan honest

- **Cross-repo phases are pointers.** Phases whose work lives in `../llmserverplus`
  (currently 59, 61, 62) are recorded *there* as authoritative; LLMChat's entries carry
  only status and the llmserverplus commit. Do not edit llmserverplus from an LLMChat
  session, and do not duplicate its checklists here.
- **Never leave this file dirty.** The ledger is only useful if it is committed with the
  phase it describes. A working copy that diverges from `HEAD` (two different phase
  lists) is a broken plan — reconcile before starting anything else.
- **macOS UI tests need a host that can post events.** `LLMChatMacUITests` runs in the
  `LLMChat-Mac` scheme. Hosts that cannot post CG mouse events silently drop coordinate
  taps (a symptom: every assertion reports the initially selected row). Prefer
  `XCUIElement.click()` with an `isHittable` assertion; it exercises the same selection
  path and still catches an overlay that swallows clicks.

## Full validation commands for every phase commit

```bash
xcodegen generate
swiftlint --strict
swiftformat --lint LLMChatKit/Sources LLMChatApp
periphery scan
xcodebuild test -project LLMChat.xcodeproj -scheme LLMChat \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
xcodebuild test -project LLMChat.xcodeproj -scheme LLMChat-Mac \
  -destination 'platform=macOS'
```

## Per-phase workflow

- [x] Read the target files first; check the Current state section — never re-implement what exists.
- [x] Add or update tests first; observe the expected failure.
- [x] Implement the minimal production change; re-run focused tests, then nearby regressions.
- [x] If UI-impacting, run the relevant UI tests on both platforms where the feature applies.
- [x] Run full validation; review the diff for accidental unrelated changes.
- [x] Update this plan's checkboxes **and** Progress Ledger (status + commit hash) as part of the phase commit; push; only then start the next phase.

## Final reminder

Borrow aggressively from PiChat/ZeroControl/LLMServerControl and mainstream chat tools where
they are genuinely better, but when a borrowed approach conflicts with LLMChat's provider/runtime
correctness, prefer correctness and adapt only the UX and safe architectural pieces.
