import Foundation

/// 自动化规则持久化协议：视图模型只依赖该协议，单元测试可注入内存实现。
protocol AutomationRuleStoring {
    func load() throws -> [AutomationRule]
    func save(_ rules: [AutomationRule]) throws
}

/// JSON 文件实现，复用 `JSONFileStore` 的原子写入与损坏备份策略。
final class JSONAutomationRuleStore: AutomationRuleStoring {
    static let fileName = "rules.json"

    private let store: JSONFileStore<[AutomationRule]>

    init(fileURL: URL, fileManager: FileManager = .default) {
        self.store = JSONFileStore(fileURL: fileURL, fileManager: fileManager)
    }

    static func defaultStore(fileManager: FileManager = .default) -> JSONAutomationRuleStore {
        JSONAutomationRuleStore(
            fileURL: AppStorageLocation.fileURL(named: fileName, fileManager: fileManager),
            fileManager: fileManager
        )
    }

    func load() throws -> [AutomationRule] {
        try store.load() ?? []
    }

    func save(_ rules: [AutomationRule]) throws {
        try store.save(rules)
    }
}

/// 内存实现：测试与预览用。
final class InMemoryAutomationRuleStore: AutomationRuleStoring {
    private(set) var rules: [AutomationRule]
    private(set) var saveCount = 0

    init(rules: [AutomationRule] = []) {
        self.rules = rules
    }

    func load() throws -> [AutomationRule] {
        rules
    }

    func save(_ rules: [AutomationRule]) throws {
        self.rules = rules
        saveCount += 1
    }
}
