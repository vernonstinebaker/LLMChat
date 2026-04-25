# LLMChat Runtime Refactor Plan

This file is the authoritative implementation checklist for the runtime and agent refactor.

Use it as a strict execution sequence.

## Global Execution Rules

- [ ] Keep `LLMChatKit` free of SwiftUI and UIKit imports.
- [ ] Keep `ChatViewModel` as `@MainActor @Observable`.
- [x] Keep `ChatViewModel.send(provider:)` public and working.
- [x] Add `ChatViewModel.send(runtime:)` without removing the provider path.
- [ ] Preserve `ChatMessage.reasoningContent`, `toolCalls`, `toolCallId`, and `toolName` end-to-end.
- [ ] Do not make broad UI changes unless tests prove they are required.
- [ ] Do not delete `MCPClientProvider` until the app no longer depends on it and replacement tests are green.
- [ ] Use TDD for every behavior change.
- [ ] Run focused tests before broader tests.
- [ ] Run full validation for the phase before committing.
- [ ] Create one commit per phase using `phase N: ...`.
- [ ] Push after each successful phase commit before starting the next phase.
- [ ] Do not start the next phase until the current phase has been fully tested, validated, committed, and pushed.

## Already Completed Before This Plan

- [x] Baseline cleanup commit was created and pushed.
- [x] MCP setup validation and related UI/test hardening were completed.
- [x] Narrated-tool recovery exists in `MCPClientProvider`.
- [x] `ChatViewModel.send` transcript metadata preservation bug was fixed.
- [x] Regression coverage was added for transcript fidelity.

Do not redo those items unless a later phase requires touching the same code.

## Done Definition

- [ ] Simple chat is unchanged.
- [ ] Thinking and response bubble UX is unchanged.
- [ ] MCP tool orchestration lives in `AgentRuntime`.
- [ ] MCP tool listing and execution are separate seams.
- [ ] App runtime selection happens in `AppState`.
- [ ] Transcript metadata is preserved across all providers and tool turns.
- [ ] Narrated repair text never appears in visible UI.
- [ ] Unit, integration, and UI regressions pass.
- [ ] Full lint, format, and test gates pass.

## Target Architecture

- [x] Introduce `ChatRuntime` as the generic runtime abstraction.
- [x] Introduce `ProviderChatRuntime` as the simple adapter over `ChatProvider`.
- [x] Introduce `AgentRuntime` as the tool-orchestration runtime.
- [x] Introduce `ToolCatalog` for tool discovery.
- [x] Introduce `ToolExecutor` for tool execution.
- [x] Introduce `MCPToolCatalog` for tool discovery from MCP clients.
- [x] Introduce `MCPToolExecutor` for tool execution through MCP clients.
- [x] Introduce `AppState.makeChatRuntime(...)` for runtime selection.

## Recommended New Files

- [x] `LLMChatKit/Sources/LLMChatKit/Runtime/ChatRuntime.swift`
- [x] `LLMChatKit/Sources/LLMChatKit/Runtime/ProviderChatRuntime.swift`
- [x] `LLMChatKit/Sources/LLMChatKit/Runtime/ToolCatalog.swift`
- [x] `LLMChatKit/Sources/LLMChatKit/Runtime/ToolExecutor.swift`
- [x] `LLMChatKit/Sources/LLMChatKit/Runtime/MCPToolCatalog.swift`
- [x] `LLMChatKit/Sources/LLMChatKit/Runtime/MCPToolExecutor.swift`
- [x] `LLMChatKit/Sources/LLMChatKit/Runtime/AgentRuntime.swift`
- [x] `LLMChatTests/Unit/ProviderChatRuntimeTests.swift`
- [x] `LLMChatTests/Unit/AgentRuntimeTests.swift`
- [x] `LLMChatTests/Unit/MCPToolRuntimeTests.swift`
- [x] `LLMChatTests/Integration/AgentRuntimeIntegrationTests.swift`

## Minimal Runtime Contract

- [x] Start with this minimal runtime contract:

```swift
public enum ChatRuntimeEvent: Sendable, Equatable {
    case reasoningDelta(String)
    case contentDelta(String)
    case usage(ChatUsage)
    case error(String)
}

public protocol ChatRuntime: Sendable {
    func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatRuntimeEvent, Error>
}
```

- [ ] Do not add tool-specific UI event types unless tests force it.
- [ ] Emit tool-status text as `.contentDelta("Calling tool: ...")` if needed.
- [ ] Keep the contract minimal until tests require more.

---

## Phase 1: Runtime Contract And Provider Adapter

### Goal

- [ ] Introduce the runtime seam without changing application behavior.

### Read First

- [ ] Read `LLMChatKit/Sources/LLMChatKit/Providers/ChatProvider.swift`.
- [ ] Read `LLMChatKit/Sources/LLMChatKit/ViewModels/ChatViewModel.swift`.
- [ ] Read `LLMChatKit/Sources/LLMChatKit/Models/ChatMessage.swift`.
- [ ] Read `LLMChatKit/Sources/LLMChatKit/Models/ChatCompletionRequest.swift`.

### Files To Create

- [ ] Create `LLMChatKit/Sources/LLMChatKit/Runtime/ChatRuntime.swift`.
- [ ] Create `LLMChatKit/Sources/LLMChatKit/Runtime/ProviderChatRuntime.swift`.
- [ ] Create `LLMChatTests/Unit/ProviderChatRuntimeTests.swift`.

### Implementation Steps

- [x] Define `ChatRuntimeEvent`.
- [x] Define `ChatRuntime`.
- [x] Implement `ProviderChatRuntime` as a thin wrapper over `any ChatProvider`.
- [x] Map `deltaReasoning` to `.reasoningDelta`.
- [x] Map `deltaContent` to `.contentDelta`.
- [x] Map `usage` to `.usage`.
- [x] Map `errorMessage` to `.error`.
- [x] Do not add tool-loop logic here.
- [x] Do not change `ChatViewModel` in this phase.

### Tests To Add

- [x] Add `testForwardsContentDeltasInOrder`.
- [x] Add `testForwardsReasoningDeltasInOrder`.
- [x] Add `testForwardsUsage`.
- [x] Add `testForwardsErrorChunkAsRuntimeErrorEvent`.
- [x] Add `testForwardsMixedReasoningAndContentWithoutDroppingEither`.

### Focused Validation

- [ ] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatUnitTests/ProviderChatRuntimeTests
```

### Phase Completion Requirements

- [x] New runtime files compile.
- [x] Provider runtime unit tests pass.
- [x] No app behavior has changed.
- [x] Review diff for accidental unrelated changes.
- [x] Commit with `phase N: add runtime contract and provider adapter`.
- [x] Push the phase commit.

---

## Phase 2: Move ChatViewModel Onto Runtime Consumption

### Goal

- [ ] Make `ChatViewModel` consume `ChatRuntime` while preserving all current simple-chat behavior and bubble behavior.

### Files To Edit

- [ ] Edit `LLMChatKit/Sources/LLMChatKit/ViewModels/ChatViewModel.swift`.
- [ ] Edit `LLMChatTests/Unit/ChatViewModelUnitTests.swift`.

### Implementation Steps

- [x] Add `public func send(runtime: any ChatRuntime)`.
- [x] Keep `public func send(provider: any ChatProvider)`.
- [x] Make `send(provider:)` create a `ProviderChatRuntime` and delegate.
- [x] Reuse the existing request-building code.
- [x] Reuse the existing stream-state and finalization logic.
- [x] Replace direct iteration over `provider.stream(request)` with iteration over `runtime.stream(request)`.
- [x] Map runtime events onto the same view-model state transitions used today.
- [x] Do not change `finalizeStructuredMessage()` behavior.
- [x] Do not change `finalizeCompatibilityMessage()` behavior.
- [x] Do not change `ChatView.swift` in this phase.

### Tests To Add

- [x] Add `testSendRuntimeAppendsUserMessage`.
- [x] Add `testSendRuntimeAppendsAssistantReply`.
- [x] Add `testSendRuntimeHandlesStructuredReasoning`.
- [x] Add `testSendRuntimeHandlesErrorEvent`.
- [x] Add `testSendProviderStillWorksViaRuntimeAdapter`.
- [x] Add a minimal `MockRuntime` helper.

### Focused Validation

- [ ] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatUnitTests/ChatViewModelUnitTests
```

- [ ] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatUITests/ChatViewUITests
```

### Phase Completion Requirements

- [x] Existing `ChatViewModel` behavior is preserved.
- [x] New runtime-path tests pass.
- [x] Existing UI bubble tests still pass.
- [x] Review diff for accidental unrelated changes.
- [x] Commit with `phase N: move chat view model onto runtime consumption`.
- [x] Push the phase commit.

---

## Phase 3: Separate Tool Discovery And Tool Execution

### Goal

- [ ] Introduce explicit tool seams independent of orchestration.

### Files To Create Or Edit

- [x] Create `LLMChatKit/Sources/LLMChatKit/Runtime/ToolCatalog.swift`.
- [x] Create `LLMChatKit/Sources/LLMChatKit/Runtime/ToolExecutor.swift`.
- [x] Create `LLMChatKit/Sources/LLMChatKit/Runtime/MCPToolCatalog.swift`.
- [x] Create `LLMChatKit/Sources/LLMChatKit/Runtime/MCPToolExecutor.swift`.
- [x] Create `LLMChatTests/Unit/MCPToolRuntimeTests.swift`.

### Implementation Steps

- [x] Add `ToolCatalog`.
- [x] Add `ToolExecutor`.
- [x] Implement `MCPToolCatalog` over `[MCPClient]`.
- [x] Implement `MCPToolExecutor` over `[MCPClient]`.
- [x] Preserve current first-match-by-tool-name behavior.
- [x] Keep the first discovered definition for duplicate tool names.
- [x] Return the same JSON error string used today when a tool is missing.
- [x] Do not wire these seams into app flow yet.
- [x] Do not change `MCPClientProvider` yet.

### Tests To Add

- [x] Add `testCatalogAggregatesToolsAcrossClients`.
- [x] Add `testCatalogKeepsFirstDefinitionForDuplicateToolNames`.
- [x] Add `testExecutorRoutesToolCallToMatchingClient`.
- [x] Add `testExecutorReturnsErrorStringForUnknownTool`.

### Focused Validation

- [ ] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatUnitTests/MCPToolRuntimeTests
```

### Phase Completion Requirements

- [x] Tool listing and execution are isolated seams.
- [x] No app wiring has changed.
- [x] Existing MCP behavior remains intact.
- [x] Review diff for accidental unrelated changes.
- [x] Commit with `phase N: split MCP tool catalog and execution`.
- [x] Push the phase commit.

---

## Phase 4: Implement AgentRuntime Core Loop

### Goal

- [ ] Build a dedicated runtime for tool orchestration, without narrated-tool repair yet.

### Files To Create Or Edit

- [x] Create `LLMChatKit/Sources/LLMChatKit/Runtime/AgentRuntime.swift`.
- [x] Create `LLMChatTests/Unit/AgentRuntimeTests.swift`.

### Implementation Steps

- [x] Accept `base`, `toolCatalog`, `toolExecutor`, and `maxIterations`.
- [x] Fetch available tools when a stream begins.
- [x] Fall back to `ProviderChatRuntime` behavior when no tools are available.
- [x] Build mutable transcript from `request.messages`.
- [x] For each iteration, rebuild request from transcript plus tools.
- [x] Stream from the base provider.
- [x] Buffer per-turn runtime events.
- [x] Accumulate assistant text.
- [x] Accumulate emitted tool calls.
- [x] If the turn ends without tool calls, flush buffered events and finish.
- [x] If the turn ends with tool calls, suppress buffered assistant narration from UI.
- [x] Append assistant transcript message with `content` and `toolCalls`.
- [x] Emit `Calling tool: <name>` before each tool execution.
- [x] Execute each tool call.
- [x] Append tool transcript message with `role`, `content`, `toolCallId`, and `toolName`.
- [x] Preserve `model`, `maxTokens`, `temperature`, and `includeReasoning`.
- [x] Stop at `maxIterations` gracefully.
- [x] Preserve cancellation behavior.

### Tests To Add

- [x] Add `testFallsBackToSimplePathWhenNoToolsAvailable`.
- [x] Add `testExecutesSingleToolCallAndContinuesConversation`.
- [x] Add `testExecutesMultipleToolCallsInOneTurn`.
- [x] Add `testAppendsAssistantToolCallMessageToTranscript`.
- [x] Add `testAppendsToolResultMessageWithToolCallIDAndToolName`.
- [x] Add `testSuppressesAssistantNarrationWhenTurnEndsInToolCalls`.
- [x] Add `testPassesThroughDirectAnswerWhenNoToolCallIsRequested`.
- [x] Add `testStopsAfterMaxIterations`.
- [x] Add `testForwardsUsageEvents`.
- [x] Add `testPropagatesProviderThrownError`.
- [x] Add `testCancellationStopsLoop`.

### Focused Validation

- [x] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatUnitTests/AgentRuntimeTests
```

### Phase Completion Requirements

- [x] `AgentRuntime` works in isolation.
- [x] Tool orchestration behavior is covered by unit tests.
- [x] No app wiring has changed yet.
- [x] Review diff for accidental unrelated changes.
- [ ] Commit with `phase N: add agent runtime tool loop`.
- [ ] Push the phase commit.

---

## Phase 5: Wire AppState And Send Flow To Runtime Selection

### Goal

- [ ] Switch application chat execution from provider wrapping to runtime selection.

### Files To Edit

- [ ] Edit `LLMChatApp/AppState.swift`.
- [ ] Edit `LLMChatApp/Views/ContentView.swift`.
- [ ] Edit any send-action caller still invoking provider-only flow.
- [ ] Edit `LLMChatTests/Unit/AppStateTests.swift`.
- [ ] Edit `LLMChatTests/Integration/AgentRuntimeIntegrationTests.swift`.

### Implementation Steps

- [x] Add `makeChatRuntime(...)` to `AppState`.
- [x] Build the base provider exactly as today.
- [x] Determine active MCP servers for the current conversation.
- [x] Create `MCPClient`s from active servers.
- [x] Return `ProviderChatRuntime` when there are no active MCP servers.
- [x] Return `AgentRuntime` with `MCPToolCatalog` and `MCPToolExecutor` when active MCP servers exist.
- [x] Update send call sites to use `viewModel.send(runtime: ...)`.
- [x] Do not change visible UI layout.
- [x] Do not remove old provider construction until runtime wiring is green.
- [x] Once runtime wiring is proven, stop using `MCPClientProvider` in the app path.

### Tests To Add

- [x] Add `testMakeChatRuntimeReturnsProviderRuntimeWhenNoActiveMCPServers`.
- [x] Add `testMakeChatRuntimeReturnsAgentRuntimeWhenActiveMCPServersExist`.
- [x] Add `testChatViewModelWithAppStateRuntimeExecutesToolLoop`.

### Focused Validation

- [x] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatUnitTests/AppStateTests
```

- [x] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatIntegrationTests/AgentRuntimeIntegrationTests
```

### Phase Completion Requirements

- [x] App now selects a runtime instead of relying on the MCP provider wrapper.
- [x] Simple conversations use `ProviderChatRuntime`.
- [x] MCP-enabled conversations use `AgentRuntime`.
- [x] Review diff for accidental unrelated changes.
- [ ] Commit with `phase N: wire app state to select chat runtime`.
- [ ] Push the phase commit.

---

## Phase 6: Move Narrated-Tool Repair Into AgentRuntime Policy

### Goal

- [x] Port the narrated-tool repair logic from `MCPClientProvider` into `AgentRuntime`.

### Files To Edit

- [ ] Edit `LLMChatKit/Sources/LLMChatKit/Runtime/AgentRuntime.swift`.
- [ ] Edit `LLMChatTests/Unit/AgentRuntimeTests.swift`.
- [ ] Edit `LLMChatKit/Sources/LLMChatKit/Providers/MCPClientProvider.swift` only after parity is green.
- [ ] Edit `LLMChatTests/Unit/MCPClientProviderTests.swift` only after parity is green.

### Implementation Steps

- [x] Move narrated-tool detection logic into `AgentRuntime`.
- [x] Move the repair prompt constant into `AgentRuntime`.
- [x] Preserve one-retry-only behavior.
- [x] Use actual runtime tool names when detecting narrated tool plans.
- [x] Preserve output buffering so narrated repair text never leaks into visible chat.
- [x] Reset repair state after a real tool-call turn.
- [ ] After parity is confirmed, stop using `MCPClientProvider` in app flow if not already removed.
- [ ] Decide whether to keep, adapt, or later delete `MCPClientProvider`.

### Tests To Add

- [x] Add `testRetriesWhenAssistantPromisesNamedToolWithoutCallingIt`.
- [x] Add `testDoesNotRetryWhenAssistantAnswersDirectly`.
- [x] Add `testNarratedRepairTextDoesNotAppearInOutput`.
- [x] Add `testRealToolCallDoesNotTriggerRepairRetry`.

### Focused Validation

- [x] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatUnitTests/AgentRuntimeTests
```

- [x] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatUnitTests/MCPClientProviderTests
```

### Phase Completion Requirements

- [ ] Narrated-tool repair lives in runtime policy.
- [ ] App path no longer depends on provider-wrapper orchestration.
- [ ] No repair narration leaks into chat output.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase N: move narrated tool repair into agent runtime`.
- [ ] Push the phase commit.

---

## Phase 7: Harden Provider Compatibility

### Goal

- [ ] Ensure provider-specific tool and reasoning handling remains correct after the runtime refactor.

### Files To Audit And Edit If Needed

- [ ] Audit `LLMChatKit/Sources/LLMChatKit/Providers/OpenAICompatibleProvider.swift`.
- [ ] Audit `LLMChatKit/Sources/LLMChatKit/Providers/AnthropicProvider.swift`.
- [ ] Audit `LLMChatKit/Sources/LLMChatKit/Providers/GeminiProvider.swift`.
- [ ] Audit `LLMChatKit/Sources/LLMChatKit/Models/ChatMessage.swift`.
- [ ] Edit `LLMChatTests/Unit/OpenAIToolCallingTests.swift`.
- [ ] Edit `LLMChatTests/Unit/AnthropicToolCallingTests.swift`.
- [ ] Edit `LLMChatTests/Unit/GeminiToolCallingTests.swift`.

### Implementation Steps

- [ ] Add missing tests before editing provider code.
- [ ] Verify OpenAI `include_reasoning` encoding.
- [ ] Verify OpenAI assistant `tool_calls` encoding.
- [ ] Verify OpenAI tool result encoding.
- [ ] Verify OpenAI streaming tool-call accumulation.
- [ ] Verify Anthropic assistant tool-use mapping to `ChatMessage.toolCalls`.
- [ ] Verify Anthropic tool result encoding.
- [ ] Verify Anthropic mixed text and tool-use transcript fidelity.
- [ ] Verify Gemini tool results preserve `toolName`.
- [ ] Verify Gemini function response matching still works.
- [ ] Verify Gemini simple text-only path remains unchanged.
- [ ] Verify shared transcript fidelity across providers.
- [ ] Fix only what tests prove broken.

### Tests To Add

- [ ] Add `OpenAIToolCallingTests.testAssistantToolCallRoundTripsThroughTranscript`.
- [ ] Add `OpenAIToolCallingTests.testToolResultPreservesToolNameWhenPresent`.
- [ ] Add `AnthropicToolCallingTests.testAssistantToolUseMapsToToolCalls`.
- [ ] Add `AnthropicToolCallingTests.testToolResultMessageEncodesCorrectly`.
- [ ] Add `GeminiToolCallingTests.testToolResultRequiresAndPreservesToolName`.
- [ ] Add `GeminiToolCallingTests.testSimpleResponsePathUnaffectedByToolSupport`.

### Focused Validation

- [ ] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatUnitTests/OpenAIToolCallingTests \
  -only-testing:LLMChatUnitTests/AnthropicToolCallingTests \
  -only-testing:LLMChatUnitTests/GeminiToolCallingTests
```

### Phase Completion Requirements

- [ ] Provider transcript and tool behavior are proven across all supported providers.
- [ ] No provider regression remains.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase N: harden provider compatibility for tool transcripts`.
- [ ] Push the phase commit.

---

## Phase 8: Add Integration And UI Runtime Regression Coverage

### Goal

- [ ] Prove end-to-end behavior for both simple and agent chat without visual regressions.

### Files To Edit

- [ ] Edit `LLMChatTests/UI/ChatViewUITests.swift`.
- [ ] Edit `LLMChatTests/Helpers/MockLLMServer.swift` as needed.
- [ ] Edit `LLMChatTests/Helpers/TestFixtures.swift` as needed.
- [ ] Edit `LLMChatTests/Integration/AgentRuntimeIntegrationTests.swift`.
- [ ] Edit `LLMChatApp/Views/ChatView.swift` only if a test proves it is necessary.
- [ ] Edit `LLMChatKit/Sources/LLMChatKit/AssistantStreamState.swift` only if a test proves it is necessary.
- [ ] Edit `LLMChatKit/Sources/LLMChatKit/ThinkingContentExtractor.swift` only if a test proves it is necessary.

### Behaviors That Must Be Covered

- [ ] Simple text-only chat still works.
- [ ] Structured reasoning still shows collapsed thinking and separate response.
- [ ] Agent tool-call flow shows tool-status text and then final answer.
- [ ] Narrated repair text never appears.
- [ ] Direct-answer path with active MCP still works without forced tool use.
- [ ] Streaming bubble behavior remains coherent while runtime loops internally.

### Tests To Add Or Extend

- [ ] Add `testSimpleChatStillShowsResponse`.
- [ ] Add `testStructuredReasoningStillShowsCollapsedThinkingAndResponse`.
- [ ] Add `testAgentToolCallShowsToolStatusThenFinalAnswer`.
- [ ] Add `testNarratedToolRepairTextNeverAppearsInChat`.
- [ ] Add `testActiveMCPConversationCanStillReceiveDirectAnswerWithoutToolCall`.

### Focused Validation

- [ ] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatIntegrationTests/AgentRuntimeIntegrationTests
```

- [ ] Run:

```bash
xcodebuild test \
  -project LLMChat.xcodeproj \
  -scheme LLMChat \
  -destination 'platform=iOS Simulator,id=18E23DEC-8282-4FE5-B61E-E6B5E6401B95' \
  -only-testing:LLMChatUITests/ChatViewUITests
```

### Phase Completion Requirements

- [ ] Simple bubble UX is unchanged.
- [ ] Agent/tool UX is covered and acceptable.
- [ ] No internal repair narration leaks into visible UI.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase N: add end-to-end runtime and UI regressions`.
- [ ] Push the phase commit.

---

## Phase 9: Cleanup And Full Validation

### Goal

- [ ] Remove dead wiring, validate the whole repository, and finalize the refactor.

### Files To Audit

- [ ] Audit `LLMChatApp/AppState.swift`.
- [ ] Audit `LLMChatKit/Sources/LLMChatKit/Providers/MCPClientProvider.swift`.
- [ ] Audit any runtime or provider call sites still using old orchestration paths.
- [ ] Audit any obsolete tests that cover dead behavior only.

### Implementation Steps

- [ ] Search for all references to `MCPClientProvider`.
- [ ] Decide whether to keep, adapt, or delete it once app code no longer uses it.
- [ ] Search for old provider-wrapping orchestration flow in `AppState`.
- [ ] Remove dead code only after replacement paths are fully green.
- [ ] Run lint.
- [ ] Run format lint.
- [ ] Run full tests.
- [ ] Fix any failure before final cleanup commit.

### Full Validation Commands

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

- [ ] If the named simulator is unreliable, use the stable UDID destination instead.

### Phase Completion Requirements

- [ ] App no longer depends on obsolete orchestration wiring.
- [ ] Full lint, format, and test gates pass.
- [ ] Refactor is complete and validated.
- [ ] Review diff for accidental unrelated changes.
- [ ] Commit with `phase N: remove dead MCP wrapper wiring and validate full suite`.
- [ ] Push the phase commit.

## Exact Commit Sequence

- [ ] `phase N: add runtime contract and provider adapter`
- [ ] `phase N: move chat view model onto runtime consumption`
- [ ] `phase N: split MCP tool catalog and execution`
- [ ] `phase N: add agent runtime tool loop`
- [ ] `phase N: wire app state to select chat runtime`
- [ ] `phase N: move narrated tool repair into agent runtime`
- [ ] `phase N: harden provider compatibility for tool transcripts`
- [ ] `phase N: add end-to-end runtime and UI regressions`
- [ ] `phase N: remove dead MCP wrapper wiring and validate full suite`

## Dumb-Agent Safety Rules

- [ ] Never start a phase without reading the target files first.
- [ ] Never implement two phases in one batch.
- [ ] Never skip writing tests for a new behavior.
- [ ] Never remove `send(provider:)`.
- [ ] Never strip transcript metadata from `ChatMessage`.
- [ ] Never let narrated repair text appear in visible chat bubbles.
- [ ] Never change `ChatView.swift` unless a failing test forces it.
- [ ] Never delete `MCPClientProvider` before app wiring is fully migrated.
- [ ] Never continue to the next phase if focused tests are failing.
- [ ] Always run focused tests before broader tests.
- [ ] Only run the full suite after focused slices are green.
- [ ] Prefer the smallest correct change in each phase.

## Per-Phase Workflow

- [ ] Read target files.
- [ ] Add or update tests first.
- [ ] Run focused tests and observe expected failure when adding new behavior.
- [ ] Implement the minimal production change.
- [ ] Re-run focused tests.
- [ ] Re-run nearby regression tests.
- [ ] If UI-impacting, run relevant UI tests.
- [ ] Validate the phase is complete.
- [ ] Commit the phase.
- [ ] Push the phase.
- [ ] Only then start the next phase.

## Final Reminder

- [ ] Preserve boringly identical simple-chat behavior while changing runtime internals.
- [ ] If architecture purity conflicts with user-visible stability, prefer user-visible stability and refactor incrementally.
