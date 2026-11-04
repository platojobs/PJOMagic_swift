import Foundation

/// 账号信息（只读展示，由 `AccountProviding` 注入）。
struct AccountProfile: Equatable {
    let name: String
    let subtitle: String
}

/// 个人设置：全部为布尔项，便于演示持久化与读写测试。
struct AppSettings: Equatable, Codable {
    var notificationsEnabled: Bool
    var hapticsEnabled: Bool
    var wifiOnlyImages: Bool

    static let `default` = AppSettings(
        notificationsEnabled: true,
        hapticsEnabled: true,
        wifiOnlyImages: false
    )
}
