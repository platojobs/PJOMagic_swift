import Foundation

/// 账号服务协议。接真实 API 时替换实现即可，视图层无需改动。
protocol AccountProviding {
    var profile: AccountProfile { get }
}

/// 本地 Mock 账号。
final class MockAccountProvider: AccountProviding {
    let profile: AccountProfile

    init(profile: AccountProfile = AccountProfile(name: "platojobs", subtitle: "家庭管理员 · 3 个设备分组")) {
        self.profile = profile
    }
}

/// 设置持久化协议。
protocol SettingsStoring {
    func load() throws -> AppSettings
    func save(_ settings: AppSettings) throws
}

/// JSON 文件实现，复用 `JSONFileStore` 的原子写入与损坏备份策略。
final class JSONSettingsStore: SettingsStoring {
    static let fileName = "settings.json"

    private let store: JSONFileStore<AppSettings>

    init(fileURL: URL, fileManager: FileManager = .default) {
        self.store = JSONFileStore(fileURL: fileURL, fileManager: fileManager)
    }

    static func defaultStore(fileManager: FileManager = .default) -> JSONSettingsStore {
        JSONSettingsStore(
            fileURL: AppStorageLocation.fileURL(named: fileName, fileManager: fileManager),
            fileManager: fileManager
        )
    }

    func load() throws -> AppSettings {
        try store.load() ?? .default
    }

    func save(_ settings: AppSettings) throws {
        try store.save(settings)
    }
}

/// 内存实现：测试与预览用。
final class InMemorySettingsStore: SettingsStoring {
    private(set) var settings: AppSettings
    private(set) var saveCount = 0

    init(settings: AppSettings = .default) {
        self.settings = settings
    }

    func load() throws -> AppSettings {
        settings
    }

    func save(_ settings: AppSettings) throws {
        self.settings = settings
        saveCount += 1
    }
}
