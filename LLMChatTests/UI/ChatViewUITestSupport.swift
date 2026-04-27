import XCTest

@MainActor
extension ChatViewUITests {
    var toolCallStreamEvents: [String] {
        [
            sseEvent(id: "chatcmpl-tool-1", delta: #"{"role":"assistant"}"#),
            sseEvent(
                id: "chatcmpl-tool-1",
                delta: #"{"tool_calls":[{"index":0,"id":"call_weather","type":"function","function":{"name":"get_weather","arguments":""}}]}"#
            ),
            sseEvent(
                id: "chatcmpl-tool-1",
                delta: #"{"tool_calls":[{"index":0,"function":{"arguments":"{}"}}]}"#
            ),
            sseFinishEvent(id: "chatcmpl-tool-1", finishReason: "tool_calls"),
            "data: [DONE]\n\n"
        ]
    }

    var finalAnswerStreamEvents: [String] {
        [
            sseEvent(id: "chatcmpl-tool-2", delta: #"{"role":"assistant"}"#),
            sseEvent(id: "chatcmpl-tool-2", delta: #"{"content":"The weather is Sunny"}"#),
            sseFinishEvent(id: "chatcmpl-tool-2", finishReason: "stop"),
            "data: [DONE]\n\n"
        ]
    }

    var narratedToolPlanStreamEvents: [String] {
        [
            sseEvent(id: "chatcmpl-plan", delta: #"{"role":"assistant"}"#),
            sseEvent(id: "chatcmpl-plan", delta: #"{"content":"I'll use get_weather to check."}"#),
            sseFinishEvent(id: "chatcmpl-plan", finishReason: "stop"),
            "data: [DONE]\n\n"
        ]
    }

    var directAnswerStreamEvents: [String] {
        [
            sseEvent(id: "chatcmpl-direct", delta: #"{"role":"assistant"}"#),
            sseEvent(id: "chatcmpl-direct", delta: #"{"content":"Here is a direct answer."}"#),
            sseFinishEvent(id: "chatcmpl-direct", finishReason: "stop"),
            "data: [DONE]\n\n"
        ]
    }

    var failedLocalWriteToolCallStreamEvents: [String] {
        [
            sseEvent(id: "chatcmpl-local-write-fail-1", delta: #"{"role":"assistant"}"#),
            sseEvent(
                id: "chatcmpl-local-write-fail-1",
                delta: #"{"tool_calls":[{"index":0,"id":"call_write_fail","type":"function","function":{"name":"write_file","arguments":""}}]}"#
            ),
            sseEvent(
                id: "chatcmpl-local-write-fail-1",
                delta: #"{"tool_calls":[{"index":0,"function":{"arguments":"{\"filePath\":\"../escape.txt\",\"content\":\"ship it\"}"}}]}"#
            ),
            sseFinishEvent(id: "chatcmpl-local-write-fail-1", finishReason: "tool_calls"),
            "data: [DONE]\n\n"
        ]
    }

    var finalWriteFailureAnswerStreamEvents: [String] {
        [
            sseEvent(id: "chatcmpl-local-write-fail-2", delta: #"{"role":"assistant"}"#),
            sseEvent(
                id: "chatcmpl-local-write-fail-2",
                delta: #"{"content":"The write failed because the path is outside the attached project"}"#
            ),
            sseFinishEvent(id: "chatcmpl-local-write-fail-2", finishReason: "stop"),
            "data: [DONE]\n\n"
        ]
    }

    private func sseEvent(id: String, delta: String) -> String {
        let event = [
            "data: {\"id\":\"\(id)\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,",
            "\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":",
            delta,
            ",\"finish_reason\":null}]}"
        ].joined()

        return "\(event)\n\n"
    }

    private func sseFinishEvent(id: String, finishReason: String) -> String {
        let event = [
            "data: {\"id\":\"\(id)\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,",
            "\"model\":\"test-model\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"",
            finishReason,
            "\"}]}"
        ].joined()

        return "\(event)\n\n"
    }
}
