import Foundation

/// 首页数据服务协议。真实实现可以聚合设备接口、场景接口与缓存状态，
/// 但首页只通过该协议取数，不引用其它模块的视图控制器。
protocol HomeServicing {
    var sceneShortcuts: [SceneShortcut] { get }
    func fetchSummary() -> HomeSummary
}

/// 本地实现：场景为内置样本，汇总由注入的闭包提供（装配层读取各模块服务）。
final class MockHomeService: HomeServicing {
    let sceneShortcuts: [SceneShortcut]

    private let summaryProvider: () -> HomeSummary

    init(
        sceneShortcuts: [SceneShortcut] = SceneShortcut.samples,
        summaryProvider: @escaping () -> HomeSummary = { .empty }
    ) {
        self.sceneShortcuts = sceneShortcuts
        self.summaryProvider = summaryProvider
    }

    func fetchSummary() -> HomeSummary {
        summaryProvider()
    }
}
