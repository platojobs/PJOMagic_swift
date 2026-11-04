import Combine
import Foundation

/// 首页视图模型：维护概览快照与场景快捷入口，最近动态复用 `ContentViewModel`。
@MainActor
final class HomeViewModel: ObservableObject {
    // MARK: - Published State

    @Published private(set) var summary: HomeSummary = .empty

    // MARK: - Dependencies

    let scenes: [SceneShortcut]
    let activityViewModel: ContentViewModel

    private let service: HomeServicing

    // MARK: - Init

    init(service: HomeServicing, activityViewModel: ContentViewModel) {
        self.service = service
        self.activityViewModel = activityViewModel
        self.scenes = service.sceneShortcuts
        refreshSummary()
    }

    // MARK: - Derived

    /// 首页只展示最近三条动态，完整列表进入「最近动态」页。
    var recentItems: [Item] {
        Array(activityViewModel.items.prefix(3))
    }

    // MARK: - Actions

    func refreshSummary() {
        summary = service.fetchSummary()
    }

    /// 执行场景会写入一条动态并落盘，形成「操作 → 数据 → 重启仍生效」的闭环。
    func executeScene(_ scene: SceneShortcut) {
        activityViewModel.addItem(title: "执行场景 · \(scene.name)", subtitle: scene.detail)
        refreshSummary()
    }
}
