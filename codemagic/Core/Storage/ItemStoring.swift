import Foundation

/// 条目存储协议。
protocol ItemStoring {
    func load() throws -> [Item]
    func save(_ items: [Item]) throws
}

/// 所有 JSON 存储共用的错误类型。
enum ItemStoreError: Error, Equatable {
    /// 文件内容损坏：已备份到 `backupURL`，调用方可降级为空数据。
    case corrupted(backupURL: URL)
}
