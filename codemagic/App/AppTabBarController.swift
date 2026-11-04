import UIKit

/// Tab 装配层：五个模块各包一层 UINavigationController，
/// Tab 图标全部使用 iOS 15 可用的 SF Symbols。
@MainActor
final class AppTabBarController: UITabBarController {
    // MARK: - Init

    init(environment: AppEnvironment) {
        super.init(nibName: nil, bundle: nil)
        configure(with: environment)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Assembly

    private func configure(with environment: AppEnvironment) {
        let homeViewModel = HomeViewModel(
            service: environment.homeService,
            activityViewModel: ContentViewModel(store: environment.itemStore)
        )
        let homeViewController = HomeViewController(viewModel: homeViewModel) { [weak self] in
            // 跨模块跳转通过装配层闭包完成，首页不引用智能模块的视图控制器。
            self?.selectedIndex = 1
        }

        let smartViewController = SmartViewController(
            viewModel: SmartViewModel(store: environment.automationRuleStore)
        )
        let productViewController = ProductCatalogViewController(
            viewModel: ProductCatalogViewModel(
                service: environment.productService,
                favoriteStore: environment.favoriteStore
            )
        )
        let shopViewController = ShopListViewController(
            viewModel: ShopViewModel(
                service: environment.shopService,
                favoriteStore: environment.favoriteStore
            )
        )
        let profileViewController = ProfileViewController(
            viewModel: ProfileViewModel(
                settingsStore: environment.settingsStore,
                accountProvider: environment.accountProvider
            )
        )

        viewControllers = [
            makeNavigationController(
                root: homeViewController,
                title: "首页",
                image: SymbolName.homeTab,
                selectedImage: SymbolName.homeTabSelected
            ),
            makeNavigationController(
                root: smartViewController,
                title: "智能",
                image: SymbolName.smartTab
            ),
            makeNavigationController(
                root: productViewController,
                title: "产品",
                image: SymbolName.productTab
            ),
            makeNavigationController(
                root: shopViewController,
                title: "商城",
                image: SymbolName.shopTab,
                selectedImage: SymbolName.shopTabSelected
            ),
            makeNavigationController(
                root: profileViewController,
                title: "我的",
                image: SymbolName.profileTab
            ),
        ]

        tabBar.tintColor = AppTheme.Palette.accent
        selectedIndex = 0
    }

    private func makeNavigationController(
        root: UIViewController,
        title: String,
        image: String,
        selectedImage: String? = nil
    ) -> UINavigationController {
        let navigationController = UINavigationController(rootViewController: root)
        navigationController.navigationBar.prefersLargeTitles = true

        let tabImage = AppTheme.symbolImage(image)
        let selectedTabImage = AppTheme.symbolImage(selectedImage ?? image)
        let item = UITabBarItem(title: title, image: tabImage, selectedImage: selectedTabImage)
        item.accessibilityLabel = title
        navigationController.tabBarItem = item
        return navigationController
    }
}
