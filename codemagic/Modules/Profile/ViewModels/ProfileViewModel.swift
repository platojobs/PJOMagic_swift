import Combine
import Foundation

/// 我的模块视图模型：账号信息 + 设置读写，变更立即持久化。
@MainActor
final class ProfileViewModel: ObservableObject {
    // MARK: - Published State

    @Published private(set) var settings: AppSettings

    // MARK: - Dependencies

    let profile: AccountProfile
    private let settingsStore: SettingsStoring

    // MARK: - Init

    init(settingsStore: SettingsStoring, accountProvider: AccountProviding) {
        self.settingsStore = settingsStore
        self.profile = accountProvider.profile
        // 读取失败（文件损坏）时降级为默认设置；损坏文件已由存储层备份。
        self.settings = (try? settingsStore.load()) ?? .default
    }

    // MARK: - Mutations

    func setNotificationsEnabled(_ isEnabled: Bool) {
        settings.notificationsEnabled = isEnabled
        persist()
    }

    func setHapticsEnabled(_ isEnabled: Bool) {
        settings.hapticsEnabled = isEnabled
        persist()
    }

    func setWifiOnlyImages(_ isEnabled: Bool) {
        settings.wifiOnlyImages = isEnabled
        persist()
    }

    // MARK: - Private

    private func persist() {
        try? settingsStore.save(settings)
    }
}
