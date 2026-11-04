import XCTest
@testable import codemagic

final class ProductCatalogViewModelTests: XCTestCase {
    @MainActor
    func testCategoryFilter() {
        let store = InMemoryFavoriteStore()
        let viewModel = ProductCatalogViewModel(service: MockProductCatalogService(), favoriteStore: store)

        viewModel.selectedCategory = .lighting

        XCTAssertEqual(viewModel.visibleProducts.count, 2)
        XCTAssertTrue(viewModel.visibleProducts.allSatisfy { $0.category == .lighting })
    }

    @MainActor
    func testSearchMatchesHighlight() {
        let viewModel = ProductCatalogViewModel(
            service: MockProductCatalogService(),
            favoriteStore: InMemoryFavoriteStore()
        )

        viewModel.searchText = "护眼"

        XCTAssertEqual(viewModel.visibleProducts.map(\.id), ["light-01"])
    }

    @MainActor
    func testSortByPriceAscending() {
        let viewModel = ProductCatalogViewModel(
            service: MockProductCatalogService(),
            favoriteStore: InMemoryFavoriteStore()
        )

        viewModel.sortOrder = .priceAscending

        let prices = viewModel.visibleProducts.map(\.priceCents)
        XCTAssertEqual(prices, prices.sorted())
        XCTAssertEqual(viewModel.visibleProducts.first?.id, "climate-01")
    }

    @MainActor
    func testFavoritePersistsAcrossViewModels() {
        let store = InMemoryFavoriteStore()
        let first = ProductCatalogViewModel(service: MockProductCatalogService(), favoriteStore: store)
        let product = Product.samples[0]

        first.toggleFavorite(product)
        XCTAssertTrue(first.isFavorite(product))

        let second = ProductCatalogViewModel(service: MockProductCatalogService(), favoriteStore: store)
        XCTAssertTrue(second.isFavorite(product))
        XCTAssertTrue(store.identifiers.contains("product:\(product.id)"))
    }

    @MainActor
    func testServiceFailureDegradesWithMessage() {
        let viewModel = ProductCatalogViewModel(
            service: MockProductCatalogService(error: ProductCatalogError.unavailable),
            favoriteStore: InMemoryFavoriteStore()
        )

        XCTAssertTrue(viewModel.products.isEmpty)
        XCTAssertNotNil(viewModel.errorMessage)
    }
}

final class ShopViewModelTests: XCTestCase {
    @MainActor
    func testPromotionFilter() {
        let viewModel = ShopViewModel(service: MockShopService(), favoriteStore: InMemoryFavoriteStore())

        viewModel.onlyPromotions = true

        XCTAssertEqual(viewModel.visibleProducts.count, 4)
        XCTAssertTrue(viewModel.visibleProducts.allSatisfy { $0.promotionLabel != nil })
    }

    @MainActor
    func testSearchMatchesSummaryAndName() {
        let viewModel = ShopViewModel(service: MockShopService(), favoriteStore: InMemoryFavoriteStore())

        viewModel.searchText = "门锁"

        XCTAssertEqual(viewModel.visibleProducts.map(\.id), ["shop-lock"])
    }

    @MainActor
    func testSortByPriceDescending() {
        let viewModel = ShopViewModel(service: MockShopService(), favoriteStore: InMemoryFavoriteStore())

        viewModel.sortOrder = .priceDescending

        let prices = viewModel.visibleProducts.map(\.priceCents)
        XCTAssertEqual(prices, prices.sorted(by: >))
        XCTAssertEqual(viewModel.visibleProducts.first?.id, "shop-cleaner")
    }

    @MainActor
    func testFavoritePersistsAcrossViewModels() {
        let store = InMemoryFavoriteStore()
        let first = ShopViewModel(service: MockShopService(), favoriteStore: store)
        let product = ShopProduct.samples[0]

        first.toggleFavorite(product)

        let second = ShopViewModel(service: MockShopService(), favoriteStore: store)
        XCTAssertTrue(second.isFavorite(product))
        XCTAssertTrue(store.identifiers.contains("shop:\(product.id)"))
    }

    @MainActor
    func testServiceFailureDegradesWithMessage() {
        let viewModel = ShopViewModel(
            service: MockShopService(error: ShopServiceError.unavailable),
            favoriteStore: InMemoryFavoriteStore()
        )

        XCTAssertTrue(viewModel.products.isEmpty)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func testPriceFormatterUsesCents() {
        XCTAssertEqual(PriceFormatter.cny(cents: 12900), "¥129.00")
    }
}
