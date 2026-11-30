import Foundation

/// 本地扫描日志的数据访问层。
final class ScanLogStore {
    private let database: SQLiteDatabase

    init(database: SQLiteDatabase) {
        self.database = database
    }

    /// 按时间倒序返回最近日志。
    func fetchRecent(limit: Int = 100) throws -> [ScanLogEntry] {
        let rows = try database.query(
            """
            SELECT * FROM scan_logs WHERE deleted_at IS NULL
            ORDER BY occurred_at DESC LIMIT ?;
            """,
            [.integer(Int64(limit))]
        )
        return rows.compactMap(Self.makeEntry)
    }

    /// 规则 / 场景告警记录：按时间倒序分页，供告警中心使用。
    /// `level` 为 nil 时返回全部级别；索引与 `countRuleAlerts` 一致，不触碰其他类别。
    func fetchRuleAlerts(
        level: ScanLogLevel? = nil,
        since: Date? = nil,
        limit: Int,
        offset: Int
    ) throws -> [ScanLogEntry] {
        var sql = """
            SELECT * FROM scan_logs
            WHERE deleted_at IS NULL AND category = ?
            """
        var parameters: [SQLValue] = [.text(ScanLogCategory.rule.rawValue)]
        if let level {
            sql += " AND level = ?"
            parameters.append(.text(level.rawValue))
        }
        if let since {
            sql += " AND occurred_at >= ?"
            parameters.append(.double(since.timeIntervalSince1970))
        }
        sql += " ORDER BY occurred_at DESC, id DESC LIMIT ? OFFSET ?;"
        parameters.append(.integer(Int64(limit)))
        parameters.append(.integer(Int64(offset)))
        return try database.query(sql, parameters).compactMap(Self.makeEntry)
    }

    /// 今日真实触发的告警条数（规则 + warning），用于首页汇总行。
    func countRuleAlerts(since startOfDay: Date) throws -> Int {
        try countRuleAlerts(since: startOfDay, level: .warning)
    }

    /// 规则 / 场景告警条数；`level` 为 nil 时统计全部，告警中心用它决定「清空」是否可用。
    func countRuleAlerts(level: ScanLogLevel? = nil) throws -> Int {
        try countRuleAlerts(since: nil, level: level)
    }

    private func countRuleAlerts(since startOfDay: Date?, level: ScanLogLevel?) throws -> Int {
        var sql = """
            SELECT COUNT(*) AS total FROM scan_logs
            WHERE deleted_at IS NULL AND category = ?
            """
        var parameters: [SQLValue] = [.text(ScanLogCategory.rule.rawValue)]
        if let level {
            sql += " AND level = ?"
            parameters.append(.text(level.rawValue))
        }
        if let startOfDay {
            sql += " AND occurred_at >= ?"
            parameters.append(.double(startOfDay.timeIntervalSince1970))
        }
        let rows = try database.query(sql, parameters)
        return Int(rows.first?.integer("total") ?? 0)
    }

    /// 清空告警记录：只软删除规则 / 场景类别，扫描与同步日志保留。
    func softDeleteRuleAlerts(at date: Date = Date()) throws {
        try database.execute(
            """
            UPDATE scan_logs
            SET deleted_at = ?, updated_at = ?, sync_state = ?
            WHERE deleted_at IS NULL AND category = ?;
            """,
            [
                .double(date.timeIntervalSince1970),
                .double(date.timeIntervalSince1970),
                .text(SyncState.pendingDelete.rawValue),
                .text(ScanLogCategory.rule.rawValue),
            ]
        )
    }

    func count() throws -> Int {
        let rows = try database.query(
            "SELECT COUNT(*) AS total FROM scan_logs WHERE deleted_at IS NULL;"
        )
        return Int(rows.first?.integer("total") ?? 0)
    }

    func append(_ entry: ScanLogEntry) throws {
        try database.execute(
            """
            INSERT INTO scan_logs
            (id, occurred_at, category, level, message, updated_at, deleted_at, sync_state)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?);
            """,
            [
                .text(entry.id.uuidString),
                .double(entry.occurredAt.timeIntervalSince1970),
                .text(entry.category.rawValue),
                .text(entry.level.rawValue),
                .text(entry.message),
                .double(entry.updatedAt.timeIntervalSince1970),
                entry.deletedAt.map { .double($0.timeIntervalSince1970) } ?? .null,
                .text(entry.syncState.rawValue),
            ]
        )
    }

    /// 清空日志：软删除全部可见记录，等待同步删除。
    func softDeleteAll(at date: Date = Date()) throws {
        try database.execute(
            """
            UPDATE scan_logs
            SET deleted_at = ?, updated_at = ?, sync_state = ?
            WHERE deleted_at IS NULL;
            """,
            [
                .double(date.timeIntervalSince1970),
                .double(date.timeIntervalSince1970),
                .text(SyncState.pendingDelete.rawValue),
            ]
        )
    }

    private static func makeEntry(from row: SQLRow) -> ScanLogEntry? {
        guard let idText = row.text("id"), let id = UUID(uuidString: idText) else { return nil }
        let occurredAt = Date(timeIntervalSince1970: row.double("occurred_at") ?? 0)
        let updatedAt = Date(timeIntervalSince1970: row.double("updated_at") ?? 0)

        return ScanLogEntry(
            id: id,
            occurredAt: occurredAt,
            category: ScanLogCategory(rawValue: row.text("category") ?? "") ?? .session,
            level: ScanLogLevel(rawValue: row.text("level") ?? "") ?? .info,
            message: row.text("message") ?? "",
            updatedAt: updatedAt,
            deletedAt: row.double("deleted_at").map(Date.init(timeIntervalSince1970:)),
            syncState: SyncState(rawValue: row.text("sync_state") ?? "") ?? .pending
        )
    }
}
