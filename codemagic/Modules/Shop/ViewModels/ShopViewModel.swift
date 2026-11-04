import Combine
import Foundation

/// 商城排序方式。
enum ShopSortOrder: String, CaseIterable {
    case recommended
    case priceAscending
    case priceDescending

    var title: String {
        switch self {
        case .recommended: return "推荐排序"
        case .priceAscending: return "价格从低到高"
        case .priceDescending: return "价格从高到低"
        }
    }
}

/// 商城视图模型：搜索、促销筛选、排序与收藏。
@MainActor
final class ShopViewModel: ObservableObject {
    // MARK: - Published State

    @Published private(set) var products: [ShopProduct] = []
    @Published private(set) var favoriteIDs: Set<String> = []
    @Published private(set) var errorMessage: String?
    @Published var searchText: String = ""
    @Published var onlyPromotions: Bool = false
    @Published var sortOrder: ShopSortOrder = .recommended

    // MARK: - Dependencies

    private let service: ShopServicing
    private let favoriteStore: FavoriteStoring

    // MARK: - Init

    init(service: ShopServicing, favoriteStore: FavoriteStoring) {
        self.service = service
        self.favoriteStore = favoriteStore
        favoriteIDs = (try? favoriteStore.load()) ?? []
        loadProducts()
    }

    // MARK: - Derived

    var visibleProducts: [ShopProduct] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var filtered = products

        if onlyPromotions {
            filtered = filtered.filter { $0.promotionLabel != nil }
        }

        if !query.isEmpty {
            filtered = filtered.filter {
                $0.name.localizedCaseInsensitiveContains(query)
                    || $0.summary.localizedCaseInsensitiveContains(query)
                    || ($0.promotionLabel?.localizedCaseInsensitiveContains(query) ?? false)
            }
        }

        switch sortOrder {
        case .recommended:
            return filtered
        case .priceAscending:
            return filtered.sorted { $0.priceCents < $1.priceCents }
        case .priceDescending:
            return filtered.sorted { $0.priceCents > $1.priceCents }
        }
    }

    var isFiltering: Bool {
        onlyPromotions || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Loading

    func loadProducts() {
        service.fetchProducts { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let products):
                self.products = products
                self.errorMessage = nil
            case .failure:
                self.products = []
                self.errorMessage = "商品加载失败，请检查网络后重试。"
            }
        }
    }

    func reloadFavorites() {
        favoriteIDs = (try? favoriteStore.load()) ?? []
    }

    // MARK: - Favorites

    func isFavorite(_ product: ShopProduct) -> Bool {
        favoriteIDs.contains(favoriteKey(for: product))
    }

    func toggleFavorite(_ product: ShopProduct) {
        let key = favoriteKey(for: product)
        if favoriteIDs.contains(key) {
            favoriteIDs.remove(key)
        } else {
            favoriteIDs.insert(key)
        }
        try? favoriteStore.save(favoriteIDs)
    }

    // MARK: - Private

    private func favoriteKey(for product: ShopProduct) -> String {
        "shop:\(product.id)"
    }
}
