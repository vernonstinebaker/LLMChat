import Foundation
import LLMChatKit

// MARK: - JSON Fixtures for All Chat API Responses

enum TestFixtures {
    // MARK: - Models

    static let modelsResponseJSON = """
    {
        "object": "list",
        "data": [
            {
                "id": "mlx-community/Phi-4-mini-reasoning-MLX-4bit",
                "object": "model",
                "created": 0,
                "owned_by": "llmserverplus"
            },
            {
                "id": "mlx-community/Llama-3.2-3B-4bit",
                "object": "model",
                "created": 0,
                "owned_by": "llmserverplus"
            },
            {
                "id": "mlx-community/Qwen3.5-9B-MLX-4bit",
                "object": "model",
                "created": 0,
                "owned_by": "llmserverplus"
            }
        ]
    }
    """

    static let emptyModelsJSON = """
    {"object":"list","data":[]}
    """

    // MARK: - Chat Completions

    static let chatCompletionStreamEvents: [String] = [
        "data: {\"id\":\"chatcmpl-abc123\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-abc123\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"Hello\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-abc123\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\" there!\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-abc123\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
        "data: [DONE]\n\n"
    ]

    static let structuredReasoningStreamEvents: [String] = [
        "data: {\"id\":\"chatcmpl-structured\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-structured\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"reasoning_content\":\"step 1\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-structured\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"reasoning_content\":\" step 2\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-structured\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"final\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-structured\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\" answer\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-structured\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
        "data: [DONE]\n\n"
    ]

    static let invertedReasoningStreamEvents: [String] = [
        "data: {\"id\":\"chatcmpl-inverted\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Qwen3.5-9B-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-inverted\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Qwen3.5-9B-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"Thinking Process:\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-inverted\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Qwen3.5-9B-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"\\n\\n1. Analyzing: 2+2.\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-inverted\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Qwen3.5-9B-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"\\n2. The answer is 4.\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-inverted\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Qwen3.5-9B-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"reasoning_content\":\"4\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-inverted\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Qwen3.5-9B-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
        "data: [DONE]\n\n"
    ]

    static let compatibilityReasoningStreamEvents: [String] = [
        "data: {\"id\":\"chatcmpl-compat\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-compat\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"<think>step 1\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-compat\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\" step 2<\\/think>final\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-compat\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\" answer\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-compat\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
        "data: [DONE]\n\n"
    ]

    static let genericReasoningOnlyStreamEvents: [String] = [
        "data: {\"id\":\"chatcmpl-generic-only\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-generic-only\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"reasoning_content\":\"Okay, so the user wants me to say hi.\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-generic-only\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"reasoning_content\":\" I should respond with a greeting. Hello!\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-generic-only\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Phi-4-mini-reasoning-MLX-4bit\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
        "data: [DONE]\n\n"
    ]

    static let codeBlockStreamEvents: [String] = [
        "data: {\"id\":\"chatcmpl-code\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Llama-3.2-3B-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-code\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Llama-3.2-3B-4bit\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"Here is Swift code:\\n```swift\\nlet greeting = \\\"Hello\\\"\\nprint(greeting)\\n```\"},\"finish_reason\":null}]}\n\n",
        "data: {\"id\":\"chatcmpl-code\",\"object\":\"chat.completion.chunk\",\"created\":1700000000,\"model\":\"mlx-community/Llama-3.2-3B-4bit\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n",
        "data: [DONE]\n\n"
    ]

    // MARK: - Errors

    static let errorResponseJSON = """
    {"error":{"message":"Invalid request body","type":"invalid_request_error"}}
    """

    static let authErrorJSON = """
    {"error":{"message":"Invalid access key","type":"authentication_error"}}
    """

    static let notFoundJSON = """
    {"error":{"message":"Not found","type":"not_found"}}
    """

    // MARK: - Helpers

    static func data(_ json: String) -> Data {
        json.data(using: .utf8)! // swiftlint:disable:this force_unwrapping
    }

    static func decode<T: Decodable>(_ type: T.Type, from json: String) -> T {
        try! JSONDecoder().decode(type, from: data(json)) // swiftlint:disable:this force_try
    }

    static func encode(_ value: some Encodable) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try! encoder.encode(value) // swiftlint:disable:this force_try
        return String(data: data, encoding: .utf8)! // swiftlint:disable:this force_unwrapping
    }
}
