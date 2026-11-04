import Foundation

/// 列表条目 / 最近动态模型，遵循 Codable 以支持 JSON 持久化。
struct Item: Identifiable, Equatable, Codable {
    let id: UUID
    var title: String
    var subtitle: String
    var timestamp: Date

    init(id: UUID = UUID(), title: String, subtitle: String, timestamp: Date = Date()) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.timestamp = timestamp
    }
}
