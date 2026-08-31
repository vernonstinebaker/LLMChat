struct MCPToolGroupExpansionState: Equatable {
    private var defaultExpanded = true
    private var overrides: [String: Bool] = [:]

    func isExpanded(groupID: String) -> Bool {
        overrides[groupID] ?? defaultExpanded
    }

    mutating func setExpanded(_ expanded: Bool, for groupID: String) {
        if expanded == defaultExpanded {
            overrides[groupID] = nil
        } else {
            overrides[groupID] = expanded
        }
    }

    mutating func setAllExpanded(_ expanded: Bool) {
        defaultExpanded = expanded
        overrides.removeAll()
    }
}
