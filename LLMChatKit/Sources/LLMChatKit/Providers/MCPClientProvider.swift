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

                    while iteration < Self.maxIterations {
                        if Task.isCancelled { break }
                        iteration += 1

                        var updatedRequest = request
                        updatedRequest.messages = messages
                        if !allTools.isEmpty {
                            updatedRequest.tools = allTools
                        }

                        // Stream from the base provider
                        var toolCalls: [ToolCall] = []
                        var assistantContent = ""

                        for try await chunk in self.base.stream(updatedRequest) {
                            if Task.isCancelled { break }

                            if let tcs = chunk.toolCalls {
                                // Accumulate tool calls — don't forward to caller
                                toolCalls = tcs
                            } else {
                                // Forward content/reasoning/usage/error chunks
                                continuation.yield(chunk)
                                if let content = chunk.deltaContent {
                                    assistantContent += content
                                }
                                if chunk.errorMessage != nil {
                                    continuation.finish()
                                    return
                                }
                            }
                        }

                        if Task.isCancelled { break }

                        // No tool calls → the model has finished
                        if toolCalls.isEmpty { break }

                        // Append assistant message carrying the tool calls
                        var assistantMsg = ChatMessage(role: "assistant", content: assistantContent)
                        assistantMsg.toolCalls = toolCalls
                        messages.append(assistantMsg)

                        // Execute each tool call and append results
                        for toolCall in toolCalls {
                            if Task.isCancelled { break }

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
}
