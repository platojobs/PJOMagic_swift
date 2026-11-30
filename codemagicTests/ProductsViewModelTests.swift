import XCTest
@testable import codemagic

final class ProductsViewModelTests: XCTestCase {
    private func makeViewModel(_ products: [ProductModel]) -> ProductsViewModel {
        let snapshot = ProductCatalogSnapshot(
            products: products,
            marketItems: [],
            marketItemsError: nil,
            catalogInfo: nil
        )
        let viewModel = ProductsViewModel(productService: FakeProductServicing(snapshot: snapshot))
        viewModel.loadIfNeeded()
        return viewModel
    }

    private func product(
        id: String,
        vendor: String,
        model: String,
        note: String = "",
        compatibility: [String] = []
    ) throws -> ProductModel {
        let json: [String: Any] = [
            "id": id,
            "mac": "",
            "vendor": vendor,
            "deviceType": model,
            "firmwareVersion": "1.0",
            "gattServices": [],
            "compatibility": compatibility,
            "note": note,
        ]
        let data = try JSONSerialization.data(withJSONObject: json)
        return try JSONDecoder().decode(ProductModel.self, from: data)
    }

    func testSearchMatchesModelVendorNoteAndCompatibilityCaseInsensitively() throws {
        let thermometer = try product(
            id: "p1",
            vendor: "Acme",
            model: "温湿度计",
            note: "室内",
            compatibility: ["HomeKit"]
        )
        let sensor = try product(id: "p2", vendor: "Beta", model: "门磁")
        let viewModel = makeViewModel([thermometer, sensor])

        viewModel.updateSearch("acme")
        XCTAssertEqual(viewModel.products.map(\.id), ["p1"])

        viewModel.updateSearch("温湿")
        XCTAssertEqual(viewModel.products.map(\.id), ["p1"])

        viewModel.updateSearch("  BETA ")
        XCTAssertEqual(viewModel.products.map(\.id), ["p2"], "首尾空白被忽略且不区分大小写")

        viewModel.updateSearch("homekit")
        XCTAssertEqual(viewModel.products.map(\.id), ["p1"], "兼容性字段可搜")

        viewModel.updateSearch("不存在")
        XCTAssertTrue(viewModel.products.isEmpty)
        XCTAssertTrue(viewModel.hasActiveSearch)
    }

    func testSearchCombinesWithCategoryFilterAndResetClearsBoth() throws {
        let thermometer = try product(id: "p1", vendor: "Acme", model: "温湿度计")
        let viewModel = makeViewModel([thermometer])

        viewModel.selectCategory(.category(.environment))
        viewModel.updateSearch("acme")
        XCTAssertTrue(viewModel.hasActiveCategory)
        XCTAssertTrue(viewModel.hasActiveSearch)

        // 任一条件不满足都返回空，说明两个筛选是叠加而不是互相覆盖。
        viewModel.updateSearch("门磁")
        XCTAssertTrue(viewModel.products.isEmpty)

        viewModel.resetFilters()
        XCTAssertFalse(viewModel.hasActiveCategory)
        XCTAssertFalse(viewModel.hasActiveSearch)
        XCTAssertEqual(viewModel.products.count, 1)
    }

    func testWhitespaceOnlyQueryKeepsFullListAndDoesNotNotify() throws {
        let viewModel = makeViewModel([
            try product(id: "p1", vendor: "Acme", model: "温湿度计"),
            try product(id: "p2", vendor: "Beta", model: "门磁"),
        ])
        var notifications = 0
        viewModel.onChange = { notifications += 1 }

        viewModel.updateSearch("   ")
        XCTAssertFalse(viewModel.hasActiveSearch)
        XCTAssertEqual(viewModel.products.count, 2)
        XCTAssertEqual(notifications, 0, "空白查询不产生无意义刷新")

        viewModel.updateSearch("acme")
        XCTAssertEqual(notifications, 1)
        viewModel.updateSearch("  acme  ")
        XCTAssertEqual(notifications, 1, "归一后相同查询不重复刷新")
    }
}

private final class FakeProductServicing: ProductServicing {
    let snapshot: ProductCatalogSnapshot

    init(snapshot: ProductCatalogSnapshot) {
        self.snapshot = snapshot
    }

    func fetchProducts(completion: @escaping (Result<[ProductModel], AppError>) -> Void) {
        completion(.success(snapshot.products))
    }

    func fetchMarketItems(completion: @escaping (Result<[MarketItem], AppError>) -> Void) {
        completion(.success(snapshot.marketItems))
    }

    func fetchDeviceInfo(
        peripheralID: UUID,
        completion: @escaping (Result<ProductModel, AppError>) -> Void
    ) {
        completion(.failure(.network("stub")))
    }

    func fetchCatalogSnapshot(completion: @escaping (Result<ProductCatalogSnapshot, AppError>) -> Void) {
        completion(.success(snapshot))
    }
}
