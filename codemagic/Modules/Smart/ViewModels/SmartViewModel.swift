import Combine
import Foundation

/// 智能模块视图模型：负责规则启停、新建、删除与持久化。
@MainActor
final class SmartViewModel: ObservableObject {
    // MARK: - Published State

    @Published private(set) var rules: [AutomationRule] = []

    // MARK: - Dependencies

    private let store: AutomationRuleStoring

    // MARK: - Init

    init(store: AutomationRuleStoring, seedRules: [AutomationRule] = AutomationRule.samples) {
        self.store = store

        var loadedRules = (try? store.load()) ?? []
        if loadedRules.isEmpty {
            loadedRules = seedRules
            // 首次启动写入样本；损坏文件已由存储层备份，降级后重新开始。
            try? store.save(loadedRules)
        }
        rules = loadedRules
    }

    // MARK: - Derived

    var enabledCount: Int {
        rules.filter(\.isEnabled).count
    }

    func rule(withID id: UUID) -> AutomationRule? {
        rules.first { $0.id == id }
    }

    // MARK: - Mutations

    func setEnabled(_ isEnabled: Bool, forRuleID id: UUID) {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[index].isEnabled = isEnabled
        persist()
    }

    @discardableResult
    func addRule(
        name: String,
        triggerDescription: String,
        actionDescription: String
    ) -> AutomationRule? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return nil }

        let trigger = triggerDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let action = actionDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let rule = AutomationRule(
            name: trimmedName,
            triggerDescription: trigger.isEmpty ? "满足自定义条件" : trigger,
            actionDescription: action.isEmpty ? "执行默认场景" : action
        )
        rules.append(rule)
        persist()
        return rule
    }

    func removeRule(withID id: UUID) {
        rules.removeAll { $0.id == id }
        persist()
    }

    // MARK: - Private

    private func persist() {
        try? store.save(rules)
    }
}
