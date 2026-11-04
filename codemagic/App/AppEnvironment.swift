import Foundation

/// 组合根：集中创建各模块的存储与服务实现，并注入到对应的视图模型。
///
/// 模块视图只依赖各自协议；首页需要的跨模块状态由这里的闭包汇总，
/// 因此不存在模块之间直接引用视图控制器的情况。
struct AppEnvironment {
    let itemStore: ItemStoring
    let automationRuleStore: AutomationRuleStoring
    let settingsStore: SettingsStoring
    let favoriteStore: FavoriteStoring
    let productService: ProductCatalogServicing
    let shopService: ShopServicing
    let accountProvider: AccountProviding
    let homeService: HomeServicing

    init(
        itemStore: ItemStoring,
        automationRuleStore: AutomationRuleStoring,
        settingsStore: SettingsStoring,
        favoriteStore: FavoriteStoring,
        productService: ProductCatalogServicing,
        shopService: ShopServicing,
        accountProvider: AccountProviding,
        homeService: HomeServicing? = nil
    ) {
        self.itemStore = itemStore
        self.automationRuleStore = automationRuleStore
        self.settingsStore = settingsStore
        self.favoriteStore = favoriteStore
        self.productService = productService
        self.shopService = shopService
        self.accountProvider = accountProvider

        if let homeService {
            self.homeService = homeService
        } else {
            let ruleStore = automationRuleStore
            let activityStore = itemStore
            let profileStore = settingsStore
            let shop = shopService
            self.homeService = MockHomeService(summaryProvider: {
                let rules = (try? ruleStore.load()) ?? []
                let items = (try? activityStore.load()) ?? []
                let settings = (try? profileStore.load()) ?? .default
                return HomeSummary(
                    deviceCount: 12,
                    onlineDeviceCount: 8,
                    enabledRuleCount: rules.filter(\.isEnabled).count,
                    promotionCount: shop.promotionCount,
                    activityCount: items.count,
                    notificationsEnabled: settings.notificationsEnabled
                )
            })
        }
    }

    /// 生产环境实现：JSON 文件存储 + 本地 Mock 服务。
    static func live() -> AppEnvironment {
        AppEnvironment(
            itemStore: JSONItemStore.defaultStore(),
            automationRuleStore: JSONAutomationRuleStore.defaultStore(),
            settingsStore: JSONSettingsStore.defaultStore(),
            favoriteStore: JSONFavoriteStore.defaultStore(),
            productService: MockProductCatalogService(),
            shopService: MockShopService(),
            accountProvider: MockAccountProvider()
        )
    }
}
