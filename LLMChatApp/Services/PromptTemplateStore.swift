import Foundation
import SwiftData

/// CRUD access to saved prompt templates.
@MainActor
@Observable
final class PromptTemplateStore {
    private(set) var templates: [PromptTemplateRecord] = []

    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        refresh()
    }

    func refresh() {
        let descriptor = FetchDescriptor<PromptTemplateRecord>(
            sortBy: [SortDescriptor(\.name, order: .forward)]
        )
        templates = (try? modelContext.fetch(descriptor)) ?? []
    }

    @discardableResult
    func add(name: String, body: String) -> PromptTemplateRecord {
        let record = PromptTemplateRecord(name: name, body: body)
        modelContext.insert(record)
        try? modelContext.save()
        refresh()
        return record
    }

    func update(_ record: PromptTemplateRecord, name: String, body: String) {
        record.name = name
        record.body = body
        try? modelContext.save()
        refresh()
    }

    func delete(_ record: PromptTemplateRecord) {
        modelContext.delete(record)
        try? modelContext.save()
        refresh()
    }
}
