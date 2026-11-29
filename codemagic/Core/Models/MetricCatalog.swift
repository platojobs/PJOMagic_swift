import Foundation

/// 一个 canonical 指标及其别名。
///
/// 唯一真值表来自后端 `internal/metrics/metrics.go`，并同步在契约 0.24.0 的
/// `x-metric-catalog` 扩展里。iOS 只维护这一份，不再另建私有别名表。
struct MetricDefinition: Equatable {
    let id: String
    /// 展示单位；与契约里的单位名（如 `celsius`）换算后一致。
    let unit: String
    let deviceTypes: [String]
    let aliases: [String]
}

/// 指标 id 归一与展示目录。
enum MetricCatalog {
    /// 顺序与契约 `x-metric-catalog` 一致。
    static let definitions: [MetricDefinition] = [
        MetricDefinition(
            id: "temperature_celsius",
            unit: "℃",
            deviceTypes: ["environmental_sensor"],
            aliases: ["temperature", "temp", "temp_c", "temperature_c"]
        ),
        MetricDefinition(
            id: "relative_humidity",
            unit: "%",
            deviceTypes: ["environmental_sensor"],
            aliases: ["humidity", "hum", "rh"]
        ),
        MetricDefinition(
            id: "pressure_hpa",
            unit: "hPa",
            deviceTypes: ["environmental_sensor"],
            aliases: ["pressure", "press"]
        ),
        MetricDefinition(
            id: "cadence_rpm",
            unit: "rpm",
            deviceTypes: ["cycling_speed_cadence"],
            aliases: ["cadence", "rpm", "cadence_per_min"]
        ),
        MetricDefinition(
            id: "wheel_speed_kmh",
            unit: "km/h",
            deviceTypes: ["cycling_speed_cadence"],
            aliases: ["wheel_speed", "speed_kmh", "speed"]
        ),
        MetricDefinition(
            id: "heart_rate",
            unit: "bpm",
            deviceTypes: ["heart_rate_monitor"],
            aliases: ["heart_rate_bpm", "heartrate", "hr", "bpm"]
        ),
        MetricDefinition(
            id: "weight_kg",
            unit: "kg",
            deviceTypes: ["smart_scale"],
            aliases: ["weight", "weight_kilograms"]
        ),
        MetricDefinition(
            id: "body_fat_percent",
            unit: "%",
            deviceTypes: ["smart_scale"],
            aliases: ["body_fat", "body_fat_rate", "fat_percent"]
        ),
        MetricDefinition(
            id: "bmi",
            unit: "kg/m²",
            deviceTypes: ["smart_scale"],
            aliases: ["body_mass_index"]
        ),
    ]

    /// 契约里的 canonical 指标（不含本机 BLE 私有指标）。
    static let knownMetrics: [ReadingMetric] = definitions.map { ReadingMetric(rawValue: $0.id) }

    /// 界面指标选择顺序：本机可解析的 canonical 指标 + BLE 私有指标。
    /// 私有指标不参与别名归一，按原样保存与匹配。
    static let whitelist: [ReadingMetric] = [
        ReadingMetric(rawValue: "temperature_celsius"),
        ReadingMetric(rawValue: "relative_humidity"),
        ReadingMetric(rawValue: "pressure_hpa"),
        ReadingMetric(rawValue: "heart_rate"),
        ReadingMetric(rawValue: "battery"),
        ReadingMetric(rawValue: "co2"),
    ]

    private static let canonicalByKey: [String: String] = {
        var map: [String: String] = [:]
        for definition in definitions {
            map[normalizeKey(definition.id)] = definition.id
            for alias in definition.aliases {
                map[normalizeKey(alias)] = definition.id
            }
        }
        return map
    }()

    private static let variantsById: [String: [String]] = {
        var map: [String: [String]] = [:]
        for definition in definitions {
            map[definition.id] = [definition.id] + definition.aliases
        }
        return map
    }()

    /// 归一规则：trim、转小写，`-` 与空格视为 `_`，连续 `_` 折叠，首尾 `_` 忽略。
    static func normalizeKey(_ raw: String) -> String {
        let lowered = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lowered.isEmpty else { return "" }
        var result = ""
        var previousUnderscore = false
        for character in lowered {
            switch character {
            case "-", " ", "_":
                if !previousUnderscore {
                    result.append("_")
                    previousUnderscore = true
                }
            default:
                result.append(character)
                previousUnderscore = false
            }
        }
        return result.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }

    /// 命中别名返回 canonical；未知指标返回 trim + 小写 snake_case 的原样键，绝不折叠成 `other`。
    /// 空字符串返回空串，由调用方决定兜底。
    static func canonicalOrPreserved(_ raw: String) -> String {
        let key = normalizeKey(raw)
        guard !key.isEmpty else { return "" }
        return canonicalByKey[key] ?? key
    }

    /// 是否为契约里的 canonical 指标。
    static func canonicalID(for raw: String) -> String? {
        canonicalByKey[normalizeKey(raw)]
    }

    /// 归一下的 reading metric；空指标记为 `other`（没有可保留的名字）。
    static func readingMetric(for raw: String) -> ReadingMetric {
        let merged = canonicalOrPreserved(raw)
        return ReadingMetric(rawValue: merged.isEmpty ? "other" : merged)
    }

    /// canonical 指标的历史别名集合，用于兼容旧本地 / 服务端数据。
    /// 未知指标只返回自身，不凭空造别名。
    static func variants(for raw: String) -> [String] {
        let merged = canonicalOrPreserved(raw)
        guard !merged.isEmpty else { return [raw] }
        return variantsById[merged] ?? [merged]
    }

    /// 指标展示名：canonical / 本机已知指标走本地化文案；未知指标原样展示。
    static func displayName(for raw: String) -> String {
        let merged = canonicalOrPreserved(raw)
        switch merged {
        case "temperature_celsius": return L10n.t("metric.temperature")
        case "relative_humidity": return L10n.t("metric.humidity")
        case "pressure_hpa": return L10n.t("metric.pressure")
        case "cadence_rpm": return L10n.t("metric.cadence")
        case "wheel_speed_kmh": return L10n.t("metric.speed")
        case "heart_rate": return L10n.t("metric.heartRate")
        case "weight_kg": return L10n.t("metric.weight")
        case "body_fat_percent": return L10n.t("metric.bodyFat")
        case "bmi": return "BMI"
        case "battery": return L10n.t("metric.battery")
        case "co2": return "CO₂"
        case "other": return L10n.t("metric.other")
        case "": return L10n.t("metric.other")
        default: return merged
        }
    }

    /// 指标默认单位：canonical / 本机已知指标有值；未知指标留空，不编造。
    static func unit(for raw: String) -> String {
        let merged = canonicalOrPreserved(raw)
        if let definition = definitions.first(where: { $0.id == merged }) {
            return definition.unit
        }
        switch merged {
        case "battery": return "%"
        case "co2": return "ppm"
        default: return ""
        }
    }
}
