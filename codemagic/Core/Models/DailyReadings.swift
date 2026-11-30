import Foundation

/// 每日读数汇总的统计口径。`account` 只统计本人设备，`household` 统计家庭内所有成员设备；
/// 两者互斥，由服务端回显的 `scope` 字段确认。
enum DailyReadingsScope: String, Codable, Equatable {
    case account
    case household
}

/// `GET /api/v1/my/readings/daily` 的单项：同一 `(canonical metric, unit)` 一天内的跨设备聚合。
struct DailyMetricSummary: Decodable, Equatable {
    let metric: String
    let unit: String
    let count: Int
    let deviceCount: Int
    let minValue: Double?
    let maxValue: Double?
    let avg: Double?
    let last: Double?
    let lastAt: Date?

    /// 指标展示名：canonical 走本地化文案，未知指标原样展示。
    var metricTitle: String { MetricCatalog.displayName(for: metric) }

    /// 服务端单位到界面单位（`celsius` → `℃`），与云端最近读数使用同一套映射。
    var displayUnit: String { ReadingMetricPresentation.unit(rawUnit: unit) }

    var averageValueText: String? {
        avg.map { DailyReadingsValue.text($0, unit: displayUnit) }
    }

    var latestValueText: String? {
        last.map { DailyReadingsValue.text($0, unit: displayUnit) }
    }

    private enum CodingKeys: String, CodingKey {
        case metric
        case unit
        case count
        case deviceCount
        case min
        case max
        case avg
        case last
        case lastAt
    }

    init(
        metric: String,
        unit: String,
        count: Int,
        deviceCount: Int,
        minValue: Double?,
        maxValue: Double?,
        avg: Double?,
        last: Double?,
        lastAt: Date? = nil
    ) {
        self.metric = metric
        self.unit = unit
        self.count = count
        self.deviceCount = deviceCount
        self.minValue = minValue
        self.maxValue = maxValue
        self.avg = avg
        self.last = last
        self.lastAt = lastAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        metric = (try? container.decodeIfPresent(String.self, forKey: .metric)) ?? ""
        unit = (try? container.decodeIfPresent(String.self, forKey: .unit)) ?? ""
        count = (try? container.decodeIfPresent(Int.self, forKey: .count)) ?? 0
        deviceCount = (try? container.decodeIfPresent(Int.self, forKey: .deviceCount)) ?? 0
        minValue = try? container.decodeIfPresent(Double.self, forKey: .min)
        maxValue = try? container.decodeIfPresent(Double.self, forKey: .max)
        avg = try? container.decodeIfPresent(Double.self, forKey: .avg)
        last = try? container.decodeIfPresent(Double.self, forKey: .last)
        lastAt = SyncDateCodec.parse(
            (try? container.decodeIfPresent(String.self, forKey: .lastAt)) ?? ""
        )
    }
}

/// 账号 / 家庭级每日读数汇总。`items` 为空表示当天没有可统计的读数，不展示假 0。
struct DailyReadingsSummary: Decodable, Equatable {
    let scope: DailyReadingsScope?
    let householdID: String?
    let date: String
    let timezone: String
    let windowStart: Date?
    let windowEnd: Date?
    let items: [DailyMetricSummary]

    private enum CodingKeys: String, CodingKey {
        case scope
        case householdID = "householdId"
        case date
        case timezone
        case windowStart
        case windowEnd
        case items
    }

    init(
        scope: DailyReadingsScope?,
        householdID: String?,
        date: String,
        timezone: String,
        windowStart: Date?,
        windowEnd: Date?,
        items: [DailyMetricSummary]
    ) {
        self.scope = scope
        self.householdID = householdID
        self.date = date
        self.timezone = timezone
        self.windowStart = windowStart
        self.windowEnd = windowEnd
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let scopeText = (try? container.decodeIfPresent(String.self, forKey: .scope)) ?? ""
        scope = DailyReadingsScope(rawValue: scopeText)
        householdID = try? container.decodeIfPresent(String.self, forKey: .householdID)
        date = (try? container.decodeIfPresent(String.self, forKey: .date)) ?? ""
        timezone = (try? container.decodeIfPresent(String.self, forKey: .timezone)) ?? ""
        windowStart = SyncDateCodec.parse(
            (try? container.decodeIfPresent(String.self, forKey: .windowStart)) ?? ""
        )
        windowEnd = SyncDateCodec.parse(
            (try? container.decodeIfPresent(String.self, forKey: .windowEnd)) ?? ""
        )
        items = (try? container.decodeIfPresent([DailyMetricSummary].self, forKey: .items)) ?? []
    }
}

/// 每日接口的 `date` 参数：按指定时区解释的本地自然日，固定 `yyyy-MM-dd`。
enum DailyReadingsDay {
    static func string(for date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

/// 读数数值展示：整数不带小数，其余保留 1 位；单位非空时用空格绑定。
enum DailyReadingsValue {
    static func text(_ value: Double, unit: String) -> String {
        let rounded = (value * 10).rounded() / 10
        let valueText: String
        if rounded == rounded.rounded(), abs(rounded) < 1_000_000 {
            valueText = String(Int(rounded))
        } else {
            valueText = String(format: "%.1f", locale: Locale.current, rounded)
        }
        return unit.isEmpty ? valueText : "\(valueText) \(unit)"
    }
}
