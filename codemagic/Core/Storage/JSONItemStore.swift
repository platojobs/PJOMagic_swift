import Foundation

/// 条目存储的 JSON 文件实现，复用 `JSONFileStore` 的原子写入与损坏备份策略。
final class JSONItemStore: ItemStoring {
    // MARK: - Constants

    static let fileName = "items.json"

    // MARK: - Properties

    let fileURL: URL

    private let store: JSONFileStore<[Item]>

    // MARK: - Init

    init(fileURL: URL, fileManager: FileManager = .default) {
        self.fileURL = fileURL
        self.store = JSONFileStore(fileURL: fileURL, fileManager: fileManager)
    }

    /// 默认位置：Application Support/com.platojobs.codemagic/items.json。
    static func defaultStore(fileManager: FileManager = .default) -> JSONItemStore {
        JSONItemStore(
            fileURL: AppStorageLocation.fileURL(named: fileName, fileManager: fileManager),
            fileManager: fileManager
        )
    }

    // MARK: - ItemStoring

    func load() throws -> [Item] {
        try store.load() ?? []
    }

    func save(_ items: [Item]) throws {
        try store.save(items)
    }
}
