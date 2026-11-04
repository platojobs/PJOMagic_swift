import Foundation

/// 金额格式化：以「分」为整数存储，避免浮点误差。
///
/// 产品与商城模块共用，保证价格展示口径一致。
enum PriceFormatter {
    private static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "CNY"
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    /// 将分值格式化为人民币字符串，例如 12900 → "¥129.00"。
    static func cny(cents: Int) -> String {
        let amount = NSDecimalNumber(value: cents).dividing(by: 100)
        return formatter.string(from: amount) ?? "¥\(cents / 100)"
    }
}
