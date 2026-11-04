import Combine
import UIKit

/// 商城列表：搜索、促销筛选、排序与商品详情入口。
final class ShopListViewController: UIViewController {
    // MARK: - Properties

    private let viewModel: ShopViewModel
    private var cancellables = Set<AnyCancellable>()

    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = AppTheme.Metrics.estimatedRowHeight + AppTheme.Metrics.thumbnailSize / 2
        tableView.register(ShopProductCell.self, forCellReuseIdentifier: ShopProductCell.reuseIdentifier)
        return tableView
    }()

    private let emptyStateView = EmptyStateView()

    private lazy var searchController: UISearchController = {
        let searchController = UISearchController(searchResultsController: nil)
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchResultsUpdater = self
        searchController.searchBar.placeholder = "搜索商品或促销"
        searchController.searchBar.searchTextField.accessibilityLabel = "搜索商品"
        return searchController
    }()

    private lazy var sortButton = UIBarButtonItem(
        image: AppTheme.symbolImage(SymbolName.sort),
        menu: nil
    )

    private lazy var filterButton = UIBarButtonItem(
        image: AppTheme.symbolImage(SymbolName.filter),
        menu: nil
    )

    // MARK: - Init

    init(viewModel: ShopViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "商城"
        view.backgroundColor = AppTheme.Palette.background
        configureNavigationBar()
        configureHierarchy()
        bindViewModel()
        updateMenus()
        updateEmptyState()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        viewModel.reloadFavorites()
    }

    // MARK: - Configuration

    private func configureNavigationBar() {
        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
        filterButton.accessibilityLabel = "筛选商品"
        sortButton.accessibilityLabel = "更改商品排序"
        navigationItem.rightBarButtonItems = [sortButton, filterButton]
    }

    private func configureHierarchy() {
        tableView.translatesAutoresizingMaskIntoConstraints = false
        emptyStateView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        view.addSubview(emptyStateView)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyStateView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: AppTheme.Spacing.xLarge),
            emptyStateView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -AppTheme.Spacing.xLarge),
            emptyStateView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            emptyStateView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
    }

    private func bindViewModel() {
        Publishers.CombineLatest(viewModel.$products, viewModel.$favoriteIDs)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.tableView.reloadData()
                self?.updateEmptyState()
            }
            .store(in: &cancellables)
    }

    private func updateMenus() {
        let sortActions = ShopSortOrder.allCases.map { order in
            UIAction(
                title: order.title,
                state: viewModel.sortOrder == order ? .on : .off
            ) { [weak self] _ in
                self?.viewModel.sortOrder = order
                self?.updateMenus()
                self?.tableView.reloadData()
            }
        }
        sortButton.menu = UIMenu(title: "排序方式", children: sortActions)

        let promotionAction = UIAction(
            title: "只看促销",
            state: viewModel.onlyPromotions ? .on : .off
        ) { [weak self] _ in
            guard let self else { return }
            self.viewModel.onlyPromotions.toggle()
            self.updateMenus()
            self.tableView.reloadData()
            self.updateEmptyState()
        }
        filterButton.menu = UIMenu(title: "筛选", children: [promotionAction])
    }

    private func updateEmptyState() {
        let hasProducts = !viewModel.visibleProducts.isEmpty
        tableView.isHidden = !hasProducts
        emptyStateView.isHidden = hasProducts
        guard !hasProducts else { return }

        if let errorMessage = viewModel.errorMessage {
            emptyStateView.configure(
                symbolName: SymbolName.emptyList,
                title: "加载失败",
                message: errorMessage,
                actionTitle: "重新加载"
            ) { [weak self] in
                self?.viewModel.loadProducts()
            }
        } else if viewModel.isFiltering {
            emptyStateView.configure(
                symbolName: SymbolName.searchEmpty,
                title: "没有匹配的商品",
                message: "换个关键词，或关闭「只看促销」再试试。",
                actionTitle: "清除筛选"
            ) { [weak self] in
                self?.clearFilters()
            }
        } else {
            emptyStateView.configure(
                symbolName: SymbolName.emptyList,
                title: "暂无商品",
                message: "商城正在补货，稍后再来看看。",
                actionTitle: "重新加载"
            ) { [weak self] in
                self?.viewModel.loadProducts()
            }
        }
    }

    private func clearFilters() {
        viewModel.onlyPromotions = false
        viewModel.searchText = ""
        searchController.searchBar.text = nil
        updateMenus()
        tableView.reloadData()
        updateEmptyState()
    }
}

// MARK: - UITableViewDataSource

extension ShopListViewController: UITableViewDataSource {
    func numberOfSections(in tableView: UITableView) -> Int {
        1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.visibleProducts.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: ShopProductCell.reuseIdentifier,
            for: indexPath
        ) as? ShopProductCell else {
            return UITableViewCell()
        }
        let product = viewModel.visibleProducts[indexPath.row]
        cell.configure(with: product, isFavorite: viewModel.isFavorite(product))
        return cell
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "在售商品（\(viewModel.visibleProducts.count)）"
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "图片来自远程占位源，失败时会回落到本地 SF Symbol 占位图；收藏状态保存在本地。"
    }
}

// MARK: - UITableViewDelegate

extension ShopListViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let product = viewModel.visibleProducts[indexPath.row]
        let detail = ShopDetailViewController(product: product, viewModel: viewModel)
        navigationController?.pushViewController(detail, animated: true)
    }
}

// MARK: - UISearchResultsUpdating

extension ShopListViewController: UISearchResultsUpdating {
    func updateSearchResults(for searchController: UISearchController) {
        viewModel.searchText = searchController.searchBar.text ?? ""
        tableView.reloadData()
        updateEmptyState()
    }
}
