import Foundation

/// 收藏存储协议：产品与商城模块共用，键由各模块自行加前缀避免冲突。
protocol FavoriteStoring {
    func load() throws -> Set<String>
    func save(_ identifiers: Set<String>) throws
}

/// 基于 `JSONFileStore` 的收藏实现，复用同一套原子写入与损坏备份策略。
final class JSONFavoriteStore: FavoriteStoring {
    static let fileName = "favorites.json"

    private let store: JSONFileStore<Set<String>>

    init(fileURL: URL, fileManager: FileManager = .default) {
        self.store = JSONFileStore(fileURL: fileURL, fileManager: fileManager)
    }

    static func defaultStore(fileManager: FileManager = .default) -> JSONFavoriteStore {
        JSONFavoriteStore(
            fileURL: AppStorageLocation.fileURL(named: fileName, fileManager: fileManager),
            fileManager: fileManager
        )
    }

    func load() throws -> Set<String> {
        try store.load() ?? []
    }

    func save(_ identifiers: Set<String>) throws {
        try store.save(identifiers)
    }
}

/// 内存实现：单元测试与预览用，不触碰真实沙盒。
final class InMemoryFavoriteStore: FavoriteStoring {
    private(set) var identifiers: Set<String>
    private(set) var saveCount = 0

    init(identifiers: Set<String> = []) {
        self.identifiers = identifiers
    }

    func load() throws -> Set<String> {
        identifiers
    }

    func save(_ identifiers: Set<String>) throws {
        self.identifiers = identifiers
        saveCount += 1
    }
}
