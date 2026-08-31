import Foundation

struct MCPServerExpansionState: Equatable {
    private var defaultExpanded = false
    private var overrides: [UUID: Bool] = [:]

    func isExpanded(serverID: UUID) -> Bool {
        overrides[serverID] ?? defaultExpanded
    }

    mutating func setExpanded(_ expanded: Bool, for serverID: UUID) {
        if expanded == defaultExpanded {
            overrides[serverID] = nil
        } else {
            overrides[serverID] = expanded
        }
    }

    mutating func setAllExpanded(_ expanded: Bool) {
        defaultExpanded = expanded
        overrides.removeAll()
    }
}
