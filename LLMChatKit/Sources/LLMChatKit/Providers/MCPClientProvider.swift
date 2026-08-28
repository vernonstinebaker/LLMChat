import Foundation

// MARK: - MCP Client Provider

/// A `ChatProvider` that wraps another provider and augments it with
/// an agentic tool-calling loop powered by one or more MCP servers.
///
/// Flow:
/// 1. Collect all tool definitions from the MCP servers.
/// 2. Stream the base provider with the tools attached.
/// 3. When the stream yields a chunk with `toolCalls`, execute each call
///    against the appropriate MCP server and append tool-result messages.
/// 4. Re-stream the base provider with the updated conversation.
/// 5. Repeat up to `maxIterations` times or until the stream finishes
///    without requesting further tool calls.
///
/// Regular text/reasoning/usage chunks are forwarded to the caller
/// immediately; tool call and tool-result chunks are handled internally.
public final class MCPClientProvider: ChatProvider, @unchecked Sendable {
    // MARK: - Public API

    static let narratedToolRepairPrompt = [
        "You said you would use a tool. Do not describe the plan again.",
        "If a tool is needed, call it now.",
        "Otherwise answer directly without mentioning tool use."
    ].joined(separator: " ")

    public let base: any ChatProvider
    public let clients: [MCPClient]

    /// Maximum number of LLM → tools → LLM iterations before giving up.
    public static let maxIterations = 10

    public init(base: any ChatProvider, clients: [MCPClient]) {
        self.base = base
        self.clients = clients
    }

    // MARK: - ChatProvider

    public func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    // Gather tools from all MCP servers (cached per-client after first call)
                    var allTools: [ToolDefinition] = []
                    for client in self.clients {
                        let tools = try await client.listTools()
                        allTools.append(contentsOf: tools)
                    }

                    var messages = request.messages
                    var iteration = 0
                    var hasAttemptedNarratedToolRepair = false

                    while iteration < Self.maxIterations {
                        if Task.isCancelled {
                            break
                        }
                        iteration += 1

                        var updatedRequest = request
                        updatedRequest.messages = messages
                        if !allTools.isEmpty {
                            updatedRequest.tools = allTools
                        }

                        // Stream from the base provider
                        var toolCalls: [ToolCall] = []
                        var assistantContent = ""
                        var bufferedChunks: [ChatStreamChunk] = []

                        for try await chunk in self.base.stream(updatedRequest) {
                            if Task.isCancelled {
                                break
                            }

                            if let tcs = chunk.toolCalls {
                                // Accumulate tool calls — don't forward to caller
                                toolCalls = tcs
                            } else {
                                // Buffer assistant output until we know whether this is a
                                // real answer, a tool call, or a narrated tool plan we should repair.
                                bufferedChunks.append(chunk)
                                if let content = chunk.deltaContent {
                                    assistantContent += content
                                }
                                if chunk.errorMessage != nil {
                                    for bufferedChunk in bufferedChunks {
                                        continuation.yield(bufferedChunk)
                                    }
                                    continuation.finish()
                                    return
                                }
                            }
                        }

                        if Task.isCancelled {
                            break
                        }

                        // No tool calls → optionally retry once if the model only narrated tool usage.
                        if toolCalls.isEmpty {
                            let trimmedContent = assistantContent.trimmingCharacters(in: .whitespacesAndNewlines)
                            if
                                !hasAttemptedNarratedToolRepair,
                                Self.looksLikeNarratedToolPlan(trimmedContent, knownTools: allTools)
                            {
                                hasAttemptedNarratedToolRepair = true
                                messages.append(ChatMessage(role: "user", content: Self.narratedToolRepairPrompt))
                                continue
                            }
                            for bufferedChunk in bufferedChunks {
                                continuation.yield(bufferedChunk)
                            }
                            break
                        }

                        // Append assistant message carrying the tool calls
                        var assistantMsg = ChatMessage(role: "assistant", content: assistantContent)
                        assistantMsg.toolCalls = toolCalls
                        messages.append(assistantMsg)
                        hasAttemptedNarratedToolRepair = false

                        // Execute each tool call and append results
                        for toolCall in toolCalls {
                            if Task.isCancelled {
                                break
                            }

                            continuation.yield(ChatStreamChunk(
                                deltaContent: "\n[Calling tool: \(toolCall.name)]\n"
                            ))

                            let result = try await self.executeToolCall(toolCall)

                            var resultMsg = ChatMessage(role: "tool", content: result)
                            resultMsg.toolCallId = toolCall.id
                            resultMsg.toolName = toolCall.name
                            messages.append(resultMsg)
                        }
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { @Sendable _ in task.cancel() }
        }
    }

    // MARK: - Private

    private func executeToolCall(_ toolCall: ToolCall) async throws -> String {
        // Find the first client that advertises this tool (uses cached tool list)
        for client in clients {
            let tools = try await client.listTools()
            if tools.contains(where: { $0.name == toolCall.name }) {
                return try await client.callTool(
                    name: toolCall.name,
                    argumentsJSON: toolCall.argumentsJSON
                )
            }
        }
        return #"{"error":"Tool not found: \#(toolCall.name)"}"#
    }

    private static func looksLikeNarratedToolPlan(_ content: String, knownTools: [ToolDefinition]) -> Bool {
        guard !content.isEmpty else { return false }

        let lowercasedContent = content.lowercased()
        let narrationMarkers = [
            "i'll use",
            "i will use",
            "let me use",
            "i should use",
            "i need to use",
            "i can use",
            "using the"
        ]

        guard narrationMarkers.contains(where: { lowercasedContent.contains($0) }) else {
            return false
        }

        return knownTools.contains { tool in
            let name = tool.name.lowercased()
            return lowercasedContent.contains(name)
        }
    }
}
