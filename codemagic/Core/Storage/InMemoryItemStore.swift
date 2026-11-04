import Foundation

/// 内存条目存储：单元测试与预览用，不触碰真实沙盒。
final class InMemoryItemStore: ItemStoring {
    private(set) var items: [Item]
    private(set) var saveCount = 0

    init(items: [Item] = []) {
        self.items = items
    }

    func load() throws -> [Item] {
        items
    }

    func save(_ items: [Item]) throws {
        self.items = items
        saveCount += 1
    }
}
