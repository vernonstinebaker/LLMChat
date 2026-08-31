@testable import LLMChatKit
import XCTest

// MARK: - MCP Tool Grouper Tests

final class MCPToolGrouperTests: XCTestCase {
    private func tool(_ name: String) -> ToolDefinition {
        ToolDefinition(name: name, description: "desc", inputSchema: [:])
    }

    func testGroupsByPrefixAndSorts() {
        let groups = MCPToolGrouper.group([
            tool("webdav_copy"),
            tool("mempalace_recall"),
            tool("mempalace_backup"),
            tool("imcp_events_create")
        ])

        XCTAssertEqual(groups.map(\.prefix), ["imcp", "mempalace", "webdav"])
        XCTAssertEqual(groups[1].tools.map(\.name), ["mempalace_backup", "mempalace_recall"])
        XCTAssertEqual(groups[2].tools.map(\.name), ["webdav_copy"])
    }

    func testToolsWithoutPrefixGroupUnderOwnName() {
        let groups = MCPToolGrouper.group([tool("search")])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].prefix, "search")
        XCTAssertEqual(groups[0].tools.map(\.name), ["search"])
    }

    func testSinglePrefixYieldsSingleGroup() {
        let groups = MCPToolGrouper.group([
            tool("mempalace_backup"),
            tool("mempalace_recall")
        ])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].prefix, "mempalace")
    }

    func testGroupsWithinSortedAlphabetically() {
        let groups = MCPToolGrouper.group([
            tool("mempalace_z"),
            tool("mempalace_a")
        ])
        XCTAssertEqual(groups[0].tools.map(\.name), ["mempalace_a", "mempalace_z"])
    }

    func testFilteringMatchesToolNamesAndDescriptionsIgnoringCase() {
        let tools = [
            ToolDefinition(name: "lightpanda_click", description: "Click an interactive element"),
            ToolDefinition(name: "lightpanda_goto", description: "Navigate to a URL"),
            ToolDefinition(name: "web_search", description: "Search the web")
        ]

        XCTAssertEqual(
            MCPToolGrouper.filter(tools, matching: "INTERACTIVE").map(\.name),
            ["lightpanda_click"]
        )
        XCTAssertEqual(
            MCPToolGrouper.filter(tools, matching: "goto").map(\.name),
            ["lightpanda_goto"]
        )
    }

    func testFilteringWithAnEmptyQueryKeepsAllTools() {
        let tools = [tool("mempalace_backup"), tool("webdav_copy")]

        XCTAssertEqual(MCPToolGrouper.filter(tools, matching: "   "), tools)
    }
}
