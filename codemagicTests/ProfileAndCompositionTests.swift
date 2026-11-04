import XCTest
@testable import codemagic

final class ProfileViewModelTests: XCTestCase {
    @MainActor
    func testDefaultsWhenNoSettingsFileExists() throws {
        let directory = try TestTemporaryDirectory()
        defer { directory.remove() }
        let store = JSONSettingsStore(fileURL: directory.fileURL(named: "settings.json"))

        let viewModel = ProfileViewModel(settingsStore: store, accountProvider: MockAccountProvider())

        XCTAssertEqual(viewModel.settings, .default)
        XCTAssertEqual(viewModel.profile.name, "platojobs")
    }

    @MainActor
    func testSettingPersistsAcrossViewModels() throws {
        let directory = try TestTemporaryDirectory()
        defer { directory.remove() }
        let store = JSONSettingsStore(fileURL: directory.fileURL(named: "settings.json"))

        let first = ProfileViewModel(settingsStore: store, accountProvider: MockAccountProvider())
        first.setNotificationsEnabled(false)
        first.setWifiOnlyImages(true)

        let second = ProfileViewModel(settingsStore: store, accountProvider: MockAccountProvider())
        XCTAssertFalse(second.settings.notificationsEnabled)
        XCTAssertTrue(second.settings.wifiOnlyImages)
        XCTAssertTrue(second.settings.hapticsEnabled)
    }

    @MainActor
    func testCorruptedSettingsDegradeToDefaults() throws {
        let directory = try TestTemporaryDirectory()
        defer { directory.remove() }
        let fileURL = directory.fileURL(named: "settings.json")
        try Data("not json".utf8).write(to: fileURL)

        let viewModel = ProfileViewModel(
            settingsStore: JSONSettingsStore(fileURL: fileURL),
            accountProvider: MockAccountProvider()
        )

        XCTAssertEqual(viewModel.settings, .default)
        let backup = try XCTUnwrap(
            FileManager.default.contentsOfDirectory(atPath: directory.url.path)
                .first { $0.contains("settings-corrupt-") }
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.fileURL(named: backup).path))
    }
}

final class AppCompositionTests: XCTestCase {
    private func makeEnvironment() -> AppEnvironment {
        AppEnvironment(
            itemStore: InMemoryItemStore(),
            automationRuleStore: InMemoryAutomationRuleStore(),
            settingsStore: InMemorySettingsStore(),
            favoriteStore: InMemoryFavoriteStore(),
            productService: MockProductCatalogService(),
            shopService: MockShopService(),
            accountProvider: MockAccountProvider()
        )
    }

    @MainActor
    func testTabBarAssemblesFiveNavigationModules() {
        let tabBarController = AppTabBarController(environment: makeEnvironment())
        tabBarController.loadViewIfNeeded()

        XCTAssertEqual(tabBarController.viewControllers?.count, 5)
        XCTAssertEqual(
            tabBarController.viewControllers?.compactMap { $0.tabBarItem.title },
            ["首页", "智能", "产品", "商城", "我的"]
        )
        XCTAssertTrue(tabBarController.viewControllers?.allSatisfy { $0 is UINavigationController } == true)
        XCTAssertTrue(tabBarController.viewControllers?.allSatisfy { $0.tabBarItem.image != nil } == true)

        // 五个 Tab 的根视图必须是各模块的真实场景，而非占位页。
        let roots = tabBarController.viewControllers?
            .compactMap { ($0 as? UINavigationController)?.topViewController }
        XCTAssertEqual(roots?.count, 5)
        let expectedRootTypes: [AnyClass] = [
            HomeViewController.self,
            SmartViewController.self,
            ProductCatalogViewController.self,
            ShopListViewController.self,
            ProfileViewController.self
        ]
        for (root, expectedType) in zip(roots ?? [], expectedRootTypes) {
            XCTAssertTrue(type(of: root) == expectedType)
        }
    }

    @MainActor
    func testSelectingEachTabUpdatesIndex() {
        let tabBarController = AppTabBarController(environment: makeEnvironment())
        tabBarController.loadViewIfNeeded()

        for index in 0..<5 {
            tabBarController.selectedIndex = index
            XCTAssertEqual(tabBarController.selectedIndex, index)
            XCTAssertNotNil(tabBarController.selectedViewController)
        }
    }
}
