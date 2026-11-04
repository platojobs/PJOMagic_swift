import Foundation

/// 商城服务协议。`promotionCount` 供首页汇总使用，真实实现可返回缓存快照。
protocol ShopServicing {
    var promotionCount: Int { get }
    func fetchProducts(completion: @escaping (Result<[ShopProduct], Error>) -> Void)
}

/// 本地 Mock：内存构造商品数据，可注入失败用于测试错误降级。
final class MockShopService: ShopServicing {
    private let result: Result<[ShopProduct], Error>

    var promotionCount: Int {
        switch result {
        case .success(let products):
            return products.filter { $0.promotionLabel != nil }.count
        case .failure:
            return 0
        }
    }

    init(products: [ShopProduct] = ShopProduct.samples) {
        self.result = .success(products)
    }

    init(error: Error) {
        self.result = .failure(error)
    }

    func fetchProducts(completion: @escaping (Result<[ShopProduct], Error>) -> Void) {
        completion(result)
    }
}

enum ShopServiceError: Error, Equatable {
    case unavailable
}
