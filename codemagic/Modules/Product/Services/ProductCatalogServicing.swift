import Foundation

/// 产品目录服务协议。接真实 API 时新增一个基于 URLSession 的实现并在此处替换，
/// 视图模型与视图层无需改动。
protocol ProductCatalogServicing {
    func fetchCatalog(completion: @escaping (Result<[Product], Error>) -> Void)
}

/// 本地 Mock：内存构造数据，可注入失败用于测试错误降级。
final class MockProductCatalogService: ProductCatalogServicing {
    private let result: Result<[Product], Error>

    init(products: [Product] = Product.samples) {
        self.result = .success(products)
    }

    init(error: Error) {
        self.result = .failure(error)
    }

    func fetchCatalog(completion: @escaping (Result<[Product], Error>) -> Void) {
        completion(result)
    }
}

enum ProductCatalogError: Error, Equatable {
    case unavailable
}
