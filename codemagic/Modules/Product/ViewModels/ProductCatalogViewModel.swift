import Combine
import Foundation

/// 产品排序方式。
enum ProductSortOrder: String, CaseIterable {
    case recommended
    case priceAscending
    case name

    var title: String {
        switch self {
        case .recommended: return "推荐排序"
        case .priceAscending: return "价格从低到高"
        case .name: return "名称排序"
        }
    }
}

/// 产品目录视图模型：分类筛选、搜索、排序与收藏（收藏落盘形成数据闭环）。
@MainActor
final class ProductCatalogViewModel: ObservableObject {
    // MARK: - Published State

    @Published private(set) var products: [Product] = []
    @Published private(set) var favoriteIDs: Set<String> = []
    @Published private(set) var errorMessage: String?
    @Published var selectedCategory: ProductCategory?
    @Published var searchText: String = ""
    @Published var sortOrder: ProductSortOrder = .recommended

    // MARK: - Dependencies

    private let service: ProductCatalogServicing
    private let favoriteStore: FavoriteStoring

    // MARK: - Init

    init(service: ProductCatalogServicing, favoriteStore: FavoriteStoring) {
        self.service = service
        self.favoriteStore = favoriteStore
        favoriteIDs = (try? favoriteStore.load()) ?? []
        loadCatalog()
    }

    // MARK: - Derived

    var categories: [ProductCategory] {
        ProductCategory.allCases
    }

    var visibleProducts: [Product] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var filtered = products

        if let selectedCategory {
            filtered = filtered.filter { $0.category == selectedCategory }
        }

        if !query.isEmpty {
            filtered = filtered.filter {
                $0.name.localizedCaseInsensitiveContains(query)
                    || $0.tagline.localizedCaseInsensitiveContains(query)
                    || $0.highlights.contains { $0.localizedCaseInsensitiveContains(query) }
            }
        }

        switch sortOrder {
        case .recommended:
            return filtered
        case .priceAscending:
            return filtered.sorted { $0.priceCents < $1.priceCents }
        case .name:
            return filtered.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        }
    }

    var isFiltering: Bool {
        selectedCategory != nil || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Loading

    func loadCatalog() {
        service.fetchCatalog { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let products):
                self.products = products
                self.errorMessage = nil
            case .failure:
                self.products = []
                self.errorMessage = "产品目录加载失败，请稍后重试。"
            }
        }
    }

    func reloadFavorites() {
        favoriteIDs = (try? favoriteStore.load()) ?? []
    }

    // MARK: - Favorites

    func isFavorite(_ product: Product) -> Bool {
        favoriteIDs.contains(favoriteKey(for: product))
    }

    func toggleFavorite(_ product: Product) {
        let key = favoriteKey(for: product)
        if favoriteIDs.contains(key) {
            favoriteIDs.remove(key)
        } else {
            favoriteIDs.insert(key)
        }
        try? favoriteStore.save(favoriteIDs)
    }

    // MARK: - Private

    private func favoriteKey(for product: Product) -> String {
        "product:\(product.id)"
    }
}
