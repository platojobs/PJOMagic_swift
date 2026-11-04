import Foundation

/// 首页汇总快照：由装配层读取各模块服务后生成，首页本身不直接依赖其它模块。
struct HomeSummary: Equatable {
    let deviceCount: Int
    let onlineDeviceCount: Int
    let enabledRuleCount: Int
    let promotionCount: Int
    let activityCount: Int
    let notificationsEnabled: Bool

    static let empty = HomeSummary(
        deviceCount: 0,
        onlineDeviceCount: 0,
        enabledRuleCount: 0,
        promotionCount: 0,
        activityCount: 0,
        notificationsEnabled: false
    )
}

/// 场景快捷入口（纯展示数据，不含业务行为）。
struct SceneShortcut: Equatable {
    let id: String
    let name: String
    let detail: String
    let symbolName: String
    let affectedDeviceCount: Int

    static let samples: [SceneShortcut] = [
        SceneShortcut(id: "home", name: "回家", detail: "开灯并调节空调", symbolName: "house", affectedDeviceCount: 5),
        SceneShortcut(id: "sleep", name: "晚安", detail: "关闭灯光并布防", symbolName: "moon", affectedDeviceCount: 6),
        SceneShortcut(id: "away", name: "离家", detail: "关闭电器并启动安防", symbolName: "lock", affectedDeviceCount: 8),
        SceneShortcut(id: "morning", name: "晨起", detail: "拉开窗帘并播放音乐", symbolName: "sun.max", affectedDeviceCount: 4),
    ]
}
