import Foundation

/// 界面用到的 SF Symbols 名称集中定义。
///
/// 可用性依据：系统 `CoreGlyphs.bundle/name_availability.plist` 中
/// 以下符号均为 2019 年（iOS 13.0，SF Symbols 2）发布，
/// 满足 iOS 15.0 最低版本要求。不引入任何图片资源；
/// AppIcon 属系统要求资源，单独留在 Assets 中。
enum SymbolName {
    // MARK: - Tab

    static let homeTab = "house"
    static let homeTabSelected = "house.fill"
    static let smartTab = "bolt"
    static let productTab = "square.grid.2x2"
    static let shopTab = "cart"
    static let shopTabSelected = "cart.fill"
    static let profileTab = "person.crop.circle"

    // MARK: - Actions

    static let add = "plus"
    static let delete = "trash"
    static let sort = "arrow.up.arrow.down"
    static let filter = "line.3.horizontal.decrease.circle"
    static let disclosure = "chevron.right"
    static let close = "xmark.circle.fill"
    static let refresh = "arrow.clockwise"
    static let emptyList = "tray"
    static let searchEmpty = "magnifyingglass"

    // MARK: - Home

    static let sceneHome = "house"
    static let sceneSleep = "moon"
    static let sceneAway = "lock"
    static let sceneSun = "sun.max"
    static let deviceOnline = "wifi"
    static let activity = "clock"
    static let play = "play.fill"

    // MARK: - Smart

    static let ruleTrigger = "bolt.fill"
    static let ruleAction = "play.fill"
    static let ruleEnabled = "checkmark.circle.fill"
    static let ruleDisabled = "checkmark.circle"

    // MARK: - Product

    static let checkmark = "checkmark.circle"
    static let checkmarkFilled = "checkmark.circle.fill"
    static let favorite = "heart"
    static let favoriteFilled = "heart.fill"

    // MARK: - Shop

    static let imagePlaceholder = "photo"
    static let promotion = "tag"
    static let cart = "cart"
    static let cartFilled = "cart.fill"

    // MARK: - Profile

    static let person = "person.crop.circle.fill"
    static let notifications = "bell"
    static let settings = "slider.horizontal.3"
    static let haptics = "hand.tap"
    static let network = "wifi"
    static let about = "info.circle"
    static let version = "app.badge"
    static let privacy = "lock"
}
