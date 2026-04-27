import LLMChatKit

struct ProjectContextChatRuntime: ChatRuntime {
    let base: any ChatRuntime
    let projectRootPath: String?
    let baseSystemPrompt: String

    func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatRuntimeEvent, Error> {
        var request = request

        if let firstMessage = request.messages.first, firstMessage.role == "system" {
            request.messages[0] = ChatMessage(
                id: firstMessage.id,
                role: firstMessage.role,
                content: ProjectContext.buildSystemPrompt(
                    base: firstMessage.content,
                    projectRootPath: projectRootPath
                ),
                reasoningContent: firstMessage.reasoningContent,
                toolCalls: firstMessage.toolCalls,
                toolCallId: firstMessage.toolCallId,
                toolName: firstMessage.toolName
            )
        } else if !(projectRootPath?.isEmpty ?? true) {
            request.messages.insert(
                ChatMessage(
                    role: "system",
                    content: ProjectContext.buildSystemPrompt(
                        base: baseSystemPrompt,
                        projectRootPath: projectRootPath
                    )
                ),
                at: 0
            )
        }

        return base.stream(request)
    }
}
