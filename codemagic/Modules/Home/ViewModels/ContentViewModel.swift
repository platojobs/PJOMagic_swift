import Combine
import Foundation

/// 最近动态视图模型：维护条目状态与搜索条件，并通过 Combine 发布变更。
@MainActor
final class ContentViewModel: ObservableObject {
    // MARK: - Published State

    @Published private(set) var items: [Item] = []
    @Published var searchText: String = ""

    // MARK: - Dependencies

    private let store: ItemStoring

    // MARK: - Computed

    /// 按搜索关键字过滤后的条目；关键字为空时返回全量。
    var visibleItems: [Item] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.subtitle.localizedCaseInsensitiveContains(query)
        }
    }

    // MARK: - Init

    init(store: ItemStoring = JSONItemStore.defaultStore()) {
        self.store = store
        // 读取失败（如文件损坏）时降级为空列表；损坏文件已由存储层备份保留。
        items = (try? store.load()) ?? []
    }

    // MARK: - Mutations

    /// 新增条目并立即持久化。标题为空时忽略；副标题为空时自动生成序号描述。
    func addItem(title: String, subtitle: String) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        let trimmedSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSubtitle = trimmedSubtitle.isEmpty ? "第 \(items.count + 1) 条记录" : trimmedSubtitle

        items.append(Item(title: trimmedTitle, subtitle: resolvedSubtitle))
        persist()
    }

    /// 删除指定位置的条目。
    func removeItem(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
        persist()
    }

    /// 清空所有条目。
    func clear() {
        items.removeAll()
        persist()
    }

    // MARK: - Private

    private func persist() {
        try? store.save(items)
    }
}
