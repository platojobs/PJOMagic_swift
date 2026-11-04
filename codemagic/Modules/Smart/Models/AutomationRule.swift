import Foundation

/// 自动化规则模型：一条「当…则…」的规则。
struct AutomationRule: Identifiable, Equatable, Codable {
    let id: UUID
    var name: String
    var triggerDescription: String
    var actionDescription: String
    var isEnabled: Bool
    let createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        triggerDescription: String,
        actionDescription: String,
        isEnabled: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.triggerDescription = triggerDescription
        self.actionDescription = actionDescription
        self.isEnabled = isEnabled
        self.createdAt = createdAt
    }

    var summary: String {
        "当 \(triggerDescription) 则 \(actionDescription)"
    }

    /// 首启动样本：仅在本地没有任何规则时写入一次，方便直接体验启停与持久化。
    static let samples: [AutomationRule] = [
        AutomationRule(
            name: "回家自动亮灯",
            triggerDescription: "到达家门附近",
            actionDescription: "开启客厅灯并调节空调到 26°C",
            isEnabled: true
        ),
        AutomationRule(
            name: "夜间布防",
            triggerDescription: "每天 22:00",
            actionDescription: "关闭灯光并启动安防",
            isEnabled: true
        ),
        AutomationRule(
            name: "高温提醒",
            triggerDescription: "室内温度高于 30°C",
            actionDescription: "推送通知并开启风扇",
            isEnabled: false
        ),
    ]
}
