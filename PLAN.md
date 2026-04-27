# LLMChat PiChat Borrow Plan

This file is the authoritative implementation checklist for borrowing the best parts of `../PiChat` into `LLMChat` without weakening the current `LLMChatKit` runtime/provider architecture.

Use it as a strict execution sequence.

## Goal

- [ ] Keep everything `LLMChat` already does well: multi-provider chat, MCP integration, runtime-based orchestration, transcript fidelity, persisted conversations, and current validation quality.
- [ ] Borrow the parts PiChat does better: simpler UI, code-aware assistant rendering, first-class tool UX, optional agent trace UI, project/workspace context, and carefully-scoped local workspace tools.
- [ ] Implement the work phase-by-phase with TDD and full validation discipline.

## Non-Goals

- [ ] Do not replace `LLMChatKit` with PiChat's architecture.
- [ ] Do not regress or remove Anthropic / Gemini / OpenAI-compatible provider support.
- [ ] Do not replace external MCP support with only local tools.
- [ ] Do not switch conversation persistence away from SwiftData.
- [ ] Do not use prompt-parsed tool calling as the primary orchestration path when structured tool calling already works.

## Global Execution Rules

- [ ] Keep `LLMChatKit` free of SwiftUI and UIKit imports.
- [ ] Keep `ChatViewModel` as `@MainActor @Observable`.
- [ ] Keep `ChatViewModel.send(provider:)` public and working.
- [ ] Keep `ChatViewModel.send(runtime:)` as the app/runtime execution path.
- [ ] Preserve `ChatMessage.reasoningContent`, `toolCalls`, `toolCallId`, and `toolName` end-to-end.
- [ ] Preserve current multi-provider support and its settings flows.
- [ ] Preserve external MCP server configuration, activation, and execution flows.
- [ ] Preserve current SwiftData conversation history and loading/saving behavior.
- [ ] Prefer the smallest correct change in each phase.
- [ ] Do not start a new phase until the current phase has been tested, validated, committed, and pushed.
- [ ] Use TDD for every new behavior change: tests first, then minimal production code.
- [ ] Run focused tests before broader tests.
- [ ] Run full lint / format / test gates before each phase commit.
- [ ] Use one commit per phase using `phase N: ...`.
- [ ] Push after each successful phase commit before starting the next phase.
- [ ] If a phase reveals that the chosen approach is wrong, update this plan before continuing.

## Architecture Guardrails

- [ ] Runtime orchestration continues to live behind `ChatRuntime` / `AgentRuntime`.
- [ ] App orchestration selection continues to happen in `AppState.makeChatRuntime()`.
- [ ] Local workspace tools, if added, must plug into runtime seams (`ToolCatalog`, `ToolExecutor`) rather than creating a parallel agent stack.
- [ ] UI-only improvements stay in `LLMChatApp` unless the code is genuinely reusable and UI-free.
- [ ] Do not add fallback prompt-parsed tool calling to `LLMChat` unless a specific provider or test proves it is required.
- [ ] macOS-first desktop features are acceptable when the feature is inherently desktop-oriented (trace pane, workspace tools, shell tools, folder attachments).
- [ ] iOS must remain clean and fully functional even if desktop-only power features are unavailable there.

## Borrow Scope From PiChat

- [ ] Borrow code-aware assistant rendering.
- [ ] Borrow simpler message/composer visual structure where it improves clarity.
- [ ] Borrow first-class live tool execution UI.
- [ ] Borrow transcript-visible tool call/result presentation.
- [ ] Borrow an optional trace/debug view for agent execution.
- [ ] Borrow project/workspace attachment and prompt context.
- [ ] Borrow local workspace tools only through `LLMChat` runtime seams.

## Keep From Current LLMChat

- [ ] Keep `LLMChatKit` as a reusable library.
- [ ] Keep `AgentRuntime` as the orchestration core.
- [ ] Keep provider-specific transcript correctness.
- [ ] Keep external MCP support over HTTP and stdio.
- [ ] Keep conversation persistence and history UI.
- [ ] Keep current reasoning extraction behavior unless tests prove a change is better.

## Recommended Commit Sequence

- [ ] `phase 1: add code-aware assistant rendering`
- [ ] `phase 2: simplify chat shell and composer UI`
- [ ] `phase 3: add first-class live tool activity state`
- [ ] `phase 4: surface tool calls and tool results in chat`
- [ ] `phase 5: add macOS agent trace view`
- [ ] `phase 6: add per-conversation project context attachment`
- [ ] `phase 7: add local read-only workspace tools`
- [ ] `phase 8: add guarded local mutating tools`

## Phase 1: Add Code-Aware Assistant Rendering

### Goal

- [ ] Make assistant responses render code blocks and inline code more clearly, inspired by PiChat, while preserving current reasoning bubble behavior and transcript data.

### Read First

- [ ] Read `LLMChatApp/Views/ChatView.swift`.
- [ ] Read `LLMChatTests/UI/ChatViewUITests.swift`.
- [ ] Read `LLMChatTests/Helpers/TestFixtures.swift`.
- [ ] Read `../PiChat/Sources/PiChat/Core/Models/CodeBlockParser.swift`.
- [ ] Read `../PiChat/Sources/PiChat/UI/CodeBlockView.swift`.

### Files To Create Or Edit

- [ ] Create `LLMChatApp/Models/CodeBlockParser.swift` or move the parser to a more appropriate UI-free location if reuse justifies it.
- [ ] Create a code-aware rendering view in `LLMChatApp/Views/`.
- [ ] Edit `LLMChatApp/Views/ChatView.swift`.
- [ ] Add unit tests for the parser.
- [ ] Add or extend UI coverage for code-aware rendering.

### Implementation Steps

- [ ] Add a lightweight parser for text blocks, inline code, and fenced code blocks.
- [ ] Keep the parser UI-free and `Sendable`/`Equatable` where useful.
- [ ] Replace plain assistant `MarkdownText` rendering with the new code-aware renderer for final assistant responses.
- [ ] Preserve existing user bubble rendering.
- [ ] Preserve current thinking bubble behavior.
- [ ] Preserve copy affordances.
- [ ] Do not change runtime behavior in this phase.
- [ ] Do not change tool orchestration in this phase.

### Tests To Add First

- [ ] Add `CodeBlockParserTests.testDetectsFencedCodeBlock`.
- [ ] Add `CodeBlockParserTests.testDetectsLanguageHint`.
- [ ] Add `CodeBlockParserTests.testDetectsMultipleCodeBlocks`.
- [ ] Add `CodeBlockParserTests.testDetectsInlineCode`.
- [ ] Add `CodeBlockParserTests.testPlainTextRemainsSingleTextBlock`.
- [ ] Add a UI test or view-level behavioral test proving a response with a fenced block still appears correctly in chat.

### Focused Validation

- [ ] Run parser-focused tests.
- [ ] Run `ChatViewUITests`.

### Phase Completion Requirements

- [ ] Assistant code blocks render more clearly than plain text.
- [ ] Inline code renders distinctly.
- [ ] Thinking bubbles still work.
- [ ] No chat/runtime behavior changed.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase 1: add code-aware assistant rendering`.
- [ ] Push the phase commit.

---

## Phase 2: Simplify Chat Shell And Composer UI

### Goal

- [ ] Make the chat shell feel simpler and calmer, closer to PiChat's chat surface, without dropping current LLMChat capabilities.

### Read First

- [ ] Read `LLMChatApp/Views/ChatView.swift`.
- [ ] Read `LLMChatApp/Views/ContentView.swift`.
- [ ] Read `LLMChatApp/Views/ChatSettingsSheet.swift`.
- [ ] Read PiChat's `Sources/PiChat/UI/ChatView.swift` and `Sources/PiChat/UI/ChatBubbles.swift`.

### Files To Edit

- [ ] Edit `LLMChatApp/Views/ChatView.swift`.
- [ ] Edit `LLMChatApp/Views/ContentView.swift`.
- [ ] Edit `LLMChatApp/Views/ChatSettingsSheet.swift` as needed.
- [ ] Edit UI tests affected by layout/accessibility changes.

### Implementation Steps

- [ ] Reduce visual complexity in the model selector / composer area.
- [ ] Adopt PiChat-style chip/button language where it improves clarity.
- [ ] Preserve access to settings, history, and per-conversation MCP activation.
- [ ] Preserve existing accessibility identifiers or update UI tests alongside intentional changes.
- [ ] Keep iOS and macOS idiomatic to each platform.
- [ ] Do not change orchestration or transcript logic in this phase.

### Tests To Add First

- [ ] Add or update UI tests for model selection access.
- [ ] Add or update UI tests for settings access.
- [ ] Add or update UI tests for history access.
- [ ] Add or update UI tests for send/stop affordances.

### Focused Validation

- [ ] Run `ChatViewUITests`.

### Phase Completion Requirements

- [ ] The chat surface is visually simpler.
- [ ] All existing primary actions remain easy to reach.
- [ ] UI regressions are green.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase 2: simplify chat shell and composer UI`.
- [ ] Push the phase commit.

---

## Phase 3: Add First-Class Live Tool Activity State

### Goal

- [ ] Stop flattening live tool execution into plain assistant text and expose structured tool activity to the UI.

### Read First

- [ ] Read `LLMChatKit/Sources/LLMChatKit/Runtime/ChatRuntime.swift`.
- [ ] Read `LLMChatKit/Sources/LLMChatKit/Runtime/AgentRuntime.swift`.
- [ ] Read `LLMChatKit/Sources/LLMChatKit/ViewModels/ChatViewModel.swift`.
- [ ] Read PiChat's `ChatViewModel.swift` and `LiveToolCallBubble` implementation.

### Files To Create Or Edit

- [ ] Edit `LLMChatKit/Sources/LLMChatKit/Runtime/ChatRuntime.swift`.
- [ ] Edit `LLMChatKit/Sources/LLMChatKit/Runtime/AgentRuntime.swift`.
- [ ] Edit `LLMChatKit/Sources/LLMChatKit/ViewModels/ChatViewModel.swift`.
- [ ] Edit `LLMChatApp/Views/ChatView.swift`.
- [ ] Edit runtime, view-model, and integration tests.

### Implementation Steps

- [ ] Introduce the smallest runtime event(s) required for live tool activity.
- [ ] Add view-model state for in-flight tool calls.
- [ ] Show a dedicated live tool execution bubble in the streaming area.
- [ ] Preserve current content/reasoning streaming.
- [ ] Remove reliance on plain `Calling tool: ...` content for the primary live UX.
- [ ] Keep compatibility if tests prove some fallback text is still needed.

### Tests To Add First

- [ ] Add runtime unit tests for live tool activity events.
- [ ] Add view-model unit tests for storing/clearing streaming tool state.
- [ ] Add integration tests proving live tool activity appears before the final answer.

### Focused Validation

- [ ] Run `AgentRuntimeTests`.
- [ ] Run `ChatViewModelUnitTests`.
- [ ] Run `AgentRuntimeIntegrationTests`.

### Phase Completion Requirements

- [ ] Live tool execution is visible as structured UI state.
- [ ] Final assistant content no longer depends on mashed-in tool-status text.
- [ ] Direct-answer and narrated-repair paths still behave correctly.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase 3: add first-class live tool activity state`.
- [ ] Push the phase commit.

---

## Phase 4: Surface Tool Calls And Tool Results In Chat

### Goal

- [ ] Make completed tool calls and tool results visible in chat as first-class UI elements, similar to PiChat, while keeping transcripts correct and compact.

### Read First

- [ ] Read `LLMChatKit/Sources/LLMChatKit/Models/ChatMessage.swift`.
- [ ] Read `LLMChatKit/Sources/LLMChatKit/ViewModels/ChatViewModel.swift`.
- [ ] Read PiChat's `ToolCallChip` and `ToolResultBubble` UI.

### Files To Edit

- [ ] Edit `LLMChatApp/Views/ChatView.swift`.
- [ ] Edit `LLMChatKit/Sources/LLMChatKit/ViewModels/ChatViewModel.swift` only if required by tests.
- [ ] Edit integration / UI tests.

### Implementation Steps

- [ ] Render assistant `toolCalls` as expandable/collapsible chips or rows.
- [ ] Render tool result messages as dedicated collapsible tool result UI.
- [ ] Keep transcript metadata unchanged.
- [ ] Keep direct-answer chats uncluttered.
- [ ] Keep tool details discoverable but collapsed by default when appropriate.

### Tests To Add First

- [ ] Add integration coverage proving assistant tool-call transcript messages render tool call UI.
- [ ] Add integration/UI coverage proving tool result messages render dedicated tool result UI.
- [ ] Add regression coverage for direct-answer path and reasoning path.

### Focused Validation

- [ ] Run `AgentRuntimeIntegrationTests`.
- [ ] Run `ChatViewUITests`.

### Phase Completion Requirements

- [ ] Tool calls and results are visible in chat.
- [ ] Chat remains readable for non-tool conversations.
- [ ] Transcript fidelity remains intact.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase 4: surface tool calls and tool results in chat`.
- [ ] Push the phase commit.

---

## Phase 5: Add macOS Agent Trace View

### Goal

- [ ] Add an optional macOS-first trace/debug view for agent execution, inspired by PiChat's `AgentTraceView`, without cluttering the main chat surface.

### Read First

- [ ] Read `LLMChatApp/Views/ContentView.swift`.
- [ ] Read PiChat's `UI/AgentTraceView.swift`.

### Files To Create Or Edit

- [ ] Create `LLMChatApp/Views/AgentTraceView.swift`.
- [ ] Edit `LLMChatApp/Views/ContentView.swift`.
- [ ] Edit `LLMChatApp/Views/ChatView.swift` if required for access points.
- [ ] Add macOS UI coverage where feasible.

### Implementation Steps

- [ ] Add a trace pane, inspector section, or sheet on macOS.
- [ ] Show assistant turns, tool calls, and tool results in execution order.
- [ ] Keep it optional and out of the main chat flow.
- [ ] Do not change runtime behavior in this phase.

### Tests To Add First

- [ ] Add UI coverage for opening/closing the trace view if feasible.
- [x] Add lightweight state/view tests if UI automation is too awkward.

### Focused Validation

- [x] Run relevant lightweight trace presentation coverage.

### Phase Completion Requirements

- [ ] Trace UI exists and is optional.
- [ ] Main chat remains uncluttered.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase 5: add macOS agent trace view`.
- [ ] Push the phase commit.

---

## Phase 6: Add Per-Conversation Project Context Attachment

### Goal

- [ ] Add optional project/workspace context attachment per conversation, inspired by PiChat, while keeping it bounded and deterministic.

### Read First

- [ ] Read PiChat's `ProjectContext.swift`.
- [ ] Read `LLMChatApp/AppState.swift`.
- [ ] Read `LLMChatApp/Models/ConversationRecord.swift`.
- [ ] Read conversation persistence tests.

### Files To Create Or Edit

- [ ] Create a project-context helper.
- [ ] Edit `LLMChatApp/AppState.swift`.
- [ ] Edit `LLMChatApp/Models/ConversationRecord.swift`.
- [ ] Edit `LLMChatApp/Views/ChatView.swift` or settings UI to attach/clear a folder.
- [ ] Add persistence/unit/UI tests.

### Implementation Steps

- [ ] Add per-conversation storage for an attached workspace path or bookmark as appropriate.
- [ ] Add a bounded project summary generator.
- [ ] Inject project context into the request-building path without overwhelming prompts.
- [ ] Keep the feature optional.
- [ ] Prefer macOS-first folder picking if platform constraints require it.

### Tests To Add First

- [ ] Add unit tests for bounded file listing / summary generation.
- [ ] Add persistence tests for attached workspace metadata.
- [x] Add UI-free selection/persistence coverage for attach/clear project flow where UI automation is awkward.

### Focused Validation

- [x] Run new unit tests.
- [ ] Run conversation persistence tests.
- [ ] Run impacted UI tests.

### Phase Completion Requirements

- [ ] Conversations can optionally carry workspace context.
- [ ] Context injection is bounded and deterministic.
- [ ] History persistence still works.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase 6: add per-conversation project context attachment`.
- [ ] Push the phase commit.

---

## Phase 7: Add Local Read-Only Workspace Tools

### Goal

- [ ] Add local read-only workspace tools through the existing runtime seams.

### Read First

- [ ] Read `ToolCatalog`, `ToolExecutor`, `AgentRuntime`, and MCP tool implementations.
- [ ] Read PiChat's `ReadTool` and related local tools.

### Files To Create Or Edit

- [ ] Create local read-only tool implementations and their catalog/executor integration.
- [ ] Edit `LLMChatApp/AppState.swift`.
- [ ] Edit chat settings/UI for per-conversation enablement.
- [ ] Add unit and integration tests.

### Implementation Steps

- [ ] Add read-only tools such as file read, directory list, and safe search.
- [ ] Scope all operations to the attached project/workspace.
- [ ] Compose local tool availability with existing external MCP tools.
- [ ] Keep the feature off unless explicitly enabled.
- [ ] Start macOS-only if required.

### Tests To Add First

- [ ] Add tool unit tests.
- [ ] Add runtime integration tests using local read-only tools.
- [ ] Add negative-path tests for out-of-scope access.

### Focused Validation

- [ ] Run tool unit tests.
- [ ] Run `AgentRuntimeIntegrationTests`.

### Phase Completion Requirements

- [ ] Local read-only tools work through `AgentRuntime`.
- [ ] Workspace scoping is enforced.
- [ ] MCP support still works unchanged.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase 7: add local read-only workspace tools`.
- [ ] Push the phase commit.

---

## Phase 8: Add Guarded Local Mutating Tools

### Goal

- [ ] Add higher-risk local tools only after the UI, trace, project context, and read-only path are stable.

### Read First

- [ ] Read PiChat's `WriteTool`, `EditTool`, and `ZshTool`.
- [ ] Audit any security and scoping implications in `LLMChat`.

### Files To Create Or Edit

- [ ] Create mutating local tool implementations.
- [ ] Edit runtime/tool configuration UI.
- [ ] Edit trace UI if needed for visibility.
- [ ] Add targeted unit/integration tests.

### Implementation Steps

- [ ] Add file write / edit tools with strict workspace scoping.
- [ ] Optionally add shell execution with strong guardrails.
- [ ] Require explicit enablement.
- [ ] Ensure all mutating actions remain visible in chat and/or trace UI.
- [ ] Keep the feature unavailable on unsupported platforms.

### Tests To Add First

- [ ] Add unit tests for each mutating tool.
- [ ] Add failure-path tests for invalid paths / denied operations.
- [ ] Add integration coverage for successful and failed mutating runs.

### Focused Validation

- [ ] Run new tool tests.
- [ ] Run `AgentRuntimeIntegrationTests`.

### Phase Completion Requirements

- [ ] Mutating local tools are explicitly gated and scoped.
- [ ] Tool activity is visible to the user.
- [ ] Failures surface clearly.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase 8: add guarded local mutating tools`.
- [ ] Push the phase commit.

## Full Validation Commands For Every Phase Commit

- [ ] Run:

```bash
swiftlint --strict
```

- [ ] Run:

```bash
swiftformat --lint LLMChatKit/Sources LLMChatApp
```

- [ ] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
```

## Post-Phase Audit Follow-Ups

- [x] Remove duplicate reasoning UI coverage.
- [x] Replace timeout-based `XCTSkip` helpers with hard failures.
- [x] Expand `CodeBlockParser` edge-case coverage.
- [x] Expand workspace tool edge/failure-path coverage.
- [x] Add failed mutating-tool integration/UI coverage.

## Per-Phase Workflow

- [ ] Read the target files first.
- [ ] Add or update tests first.
- [ ] Run focused tests and observe the expected failure for new behavior.
- [ ] Implement the minimal production change.
- [ ] Re-run focused tests.
- [ ] Re-run nearby regressions.
- [ ] If UI-impacting, run relevant UI tests.
- [ ] Run full validation for the phase.
- [ ] Review the diff for accidental unrelated changes.
- [ ] Commit the phase.
- [ ] Push the phase.
- [ ] Only then start the next phase.

## Final Reminder

- [ ] Borrow from PiChat where it is actually better.
- [ ] Keep `LLMChat`'s stronger provider/runtime/MCP foundations.
- [ ] If PiChat's approach conflicts with current provider/runtime correctness, prefer correctness and adapt only the UX / safe architectural pieces.
