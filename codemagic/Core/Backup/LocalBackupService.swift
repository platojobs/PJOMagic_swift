import Foundation

/// 本机备份：规则与仅本机手动场景都不上云，重装 / 换机前可导出为一个 JSON 文件。
///
/// 恢复采用「按 id 合并、备份优先」：备份里出现的条目覆盖同名本机条目，
/// 备份里没有的本机条目保留；不会删除任何本机数据，也不触碰设备 / 读数 / 服务端场景。
/// 规则里的设备绑定原样保留：设备 id 在本机不存在时仍按原绑定导入，
/// 由规则列表既有的「目标设备已删除」提示兜底，不静默改成「全部设备」。
struct LocalBackupFile: Codable, Equatable {
    static let formatIdentifier = "codemagic.local-backup"
    static let currentSchemaVersion = 1

    var format: String
    var schemaVersion: Int
    var exportedAt: Date
    var appVersion: String
    var rules: [RuleEntry]
    var scenarios: [ScenarioEntry]

    struct RuleEntry: Codable, Equatable {
        var id: UUID
        var name: String
        var trigger: String
        var threshold: Int
        var metric: String?
        var comparison: String
        var readingThreshold: Double
        var consecutive: Int
        var deviceID: UUID?
        var isEnabled: Bool
        var createdAt: Date
        var updatedAt: Date
    }

    struct ScenarioEntry: Codable, Equatable {
        var id: UUID
        var name: String
        var actions: [ScenarioAction]
        var createdAt: Date
        var updatedAt: Date
    }

    var isEmpty: Bool { rules.isEmpty && scenarios.isEmpty }

    /// 单条规则解析失败（未知触发方式 / 比较符）时跳过，不影响整个文件。
    func makeRules() -> (rules: [DeviceRule], skipped: Int) {
        var parsed: [DeviceRule] = []
        var skipped = 0
        for item in rules {
            guard let trigger = RuleTrigger(rawValue: item.trigger),
                  let comparison = RuleComparison(rawValue: item.comparison) else {
                skipped += 1
                continue
            }
            parsed.append(DeviceRule(
                id: item.id,
                name: item.name,
                trigger: trigger,
                threshold: item.threshold,
                metric: item.metric.map(ReadingMetric.normalized),
                comparison: comparison,
                readingThreshold: item.readingThreshold,
                consecutive: item.consecutive,
                deviceID: item.deviceID,
                isEnabled: item.isEnabled,
                createdAt: item.createdAt,
                updatedAt: item.updatedAt,
                deletedAt: nil,
                // 规则不参与云端推送，pending 与新建规则的默认值一致。
                syncState: .pending
            ))
        }
        return (parsed, skipped)
    }

    func makeScenarios() -> [Scenario] {
        scenarios.map {
            Scenario(
                id: $0.id,
                name: $0.name,
                actions: $0.actions,
                createdAt: $0.createdAt,
                updatedAt: $0.updatedAt
            )
        }
    }
}

final class LocalBackupService {
    enum BackupError: LocalizedError, Equatable {
        case nothingToBackUp
        case notABackup
        case unsupportedVersion(Int)
        case unreadable

        var errorDescription: String? {
            switch self {
            case .nothingToBackUp:
                return L10n.t("backup.error.empty")
            case .notABackup:
                return L10n.t("backup.error.notABackup")
            case .unsupportedVersion:
                return L10n.t("backup.error.unsupportedVersion")
            case .unreadable:
                return L10n.t("backup.error.unreadable")
            }
        }
    }

    struct ImportResult: Equatable {
        var importedRules: Int
        var importedScenarios: Int
        var skippedRules: Int
    }

    private let ruleStore: DeviceRuleStore
    private let scenarioStore: ScenarioStore
    private let now: () -> Date
    private let appVersion: String

    init(
        ruleStore: DeviceRuleStore,
        scenarioStore: ScenarioStore,
        appVersion: String = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "",
        now: @escaping () -> Date = Date.init
    ) {
        self.ruleStore = ruleStore
        self.scenarioStore = scenarioStore
        self.appVersion = appVersion
        self.now = now
    }

    // MARK: - Export

    func makeBackup() throws -> LocalBackupFile {
        let rules = try ruleStore.fetchAll().map {
            LocalBackupFile.RuleEntry(
                id: $0.id,
                name: $0.name,
                trigger: $0.trigger.rawValue,
                threshold: $0.threshold,
                metric: $0.metric?.rawValue,
                comparison: $0.comparison.rawValue,
                readingThreshold: $0.readingThreshold,
                consecutive: $0.consecutive,
                deviceID: $0.deviceID,
                isEnabled: $0.isEnabled,
                createdAt: $0.createdAt,
                updatedAt: $0.updatedAt
            )
        }
        let scenarios = try scenarioStore.fetchAll().map {
            LocalBackupFile.ScenarioEntry(
                id: $0.id,
                name: $0.name,
                actions: $0.actions,
                createdAt: $0.createdAt,
                updatedAt: $0.updatedAt
            )
        }
        return LocalBackupFile(
            format: LocalBackupFile.formatIdentifier,
            schemaVersion: LocalBackupFile.currentSchemaVersion,
            exportedAt: now(),
            appVersion: appVersion,
            rules: rules,
            scenarios: scenarios
        )
    }

    /// 编码为 JSON；日期用与同步一致的微秒精度格式，保证往返不丢精度。
    func encode(_ backup: LocalBackupFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(SyncDateCodec.string(from: date))
        }
        return try encoder.encode(backup)
    }

    func decode(_ data: Data) throws -> LocalBackupFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            guard let date = SyncDateCodec.parse(text) else {
                throw DecodingError.dataCorrupted(.init(
                    codingPath: decoder.codingPath,
                    debugDescription: "invalid date"
                ))
            }
            return date
        }
        do {
            return try decoder.decode(LocalBackupFile.self, from: data)
        } catch {
            throw BackupError.notABackup
        }
    }

    /// 生成临时文件；文件名带时间戳，方便用户在多份备份间区分。
    func writeTemporaryFile() throws -> URL {
        let backup = try makeBackup()
        guard !backup.isEmpty else { throw BackupError.nothingToBackUp }
        let data = try encode(backup)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(Self.fileName(at: backup.exportedAt))
        try data.write(to: url, options: .atomic)
        return url
    }

    static func fileName(at date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return "codemagic-backup-\(formatter.string(from: date)).json"
    }

    // MARK: - Import

    /// 先解码并校验，供 UI 二次确认；真正写库调用 `apply(_:)`。
    func decodeForImport(data: Data) throws -> LocalBackupFile {
        let backup = try decode(data)
        guard backup.format == LocalBackupFile.formatIdentifier else {
            throw BackupError.notABackup
        }
        guard backup.schemaVersion == LocalBackupFile.currentSchemaVersion else {
            throw BackupError.unsupportedVersion(backup.schemaVersion)
        }
        return backup
    }

    func apply(_ backup: LocalBackupFile) throws -> ImportResult {
        let parsedRules = backup.makeRules()
        for rule in parsedRules.rules {
            try ruleStore.upsert(rule)
        }
        let scenarios = backup.makeScenarios()
        for scenario in scenarios {
            try scenarioStore.upsert(scenario)
        }
        return ImportResult(
            importedRules: parsedRules.rules.count,
            importedScenarios: scenarios.count,
            skippedRules: parsedRules.skipped
        )
    }

    func importBackup(data: Data) throws -> ImportResult {
        try apply(try decodeForImport(data: data))
    }
}
