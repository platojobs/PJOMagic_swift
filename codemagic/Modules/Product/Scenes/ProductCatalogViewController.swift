import Combine
import UIKit

/// 产品模块：分类浏览、搜索与排序，点击进入详情查看卖点与参数。
final class ProductCatalogViewController: UIViewController {
    // MARK: - Properties

    private let viewModel: ProductCatalogViewModel
    private var cancellables = Set<AnyCancellable>()

    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = AppTheme.Metrics.estimatedRowHeight
        tableView.register(ProductRowCell.self, forCellReuseIdentifier: ProductRowCell.reuseIdentifier)
        return tableView
    }()

    private lazy var categoryControl: UISegmentedControl = {
        let titles = ["全部"] + viewModel.categories.map(\.displayName)
        let control = UISegmentedControl(items: titles)
        control.translatesAutoresizingMaskIntoConstraints = false
        control.selectedSegmentIndex = 0
        control.addTarget(self, action: #selector(categoryChanged), for: .valueChanged)
        return control
    }()

    private let emptyStateView = EmptyStateView()

    private lazy var searchController: UISearchController = {
        let searchController = UISearchController(searchResultsController: nil)
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchResultsUpdater = self
        searchController.searchBar.placeholder = "搜索产品、卖点"
        searchController.searchBar.searchTextField.accessibilityLabel = "搜索产品"
        return searchController
    }()

    private lazy var sortButton = UIBarButtonItem(
        image: AppTheme.symbolImage(SymbolName.sort),
        menu: nil
    )

    // MARK: - Init

    init(viewModel: ProductCatalogViewModel) {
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
        title = "产品"
        view.backgroundColor = AppTheme.Palette.background
        configureNavigationBar()
        configureHierarchy()
        bindViewModel()
        updateSortMenu()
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
        sortButton.accessibilityLabel = "更改产品排序"
        navigationItem.rightBarButtonItem = sortButton
    }

    private func configureHierarchy() {
        tableView.translatesAutoresizingMaskIntoConstraints = false
        emptyStateView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(categoryControl)
        view.addSubview(tableView)
        view.addSubview(emptyStateView)

        NSLayoutConstraint.activate([
            categoryControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: AppTheme.Spacing.small),
            categoryControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: AppTheme.Spacing.large),
            categoryControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -AppTheme.Spacing.large),

            tableView.topAnchor.constraint(equalTo: categoryControl.bottomAnchor, constant: AppTheme.Spacing.small),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyStateView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: AppTheme.Spacing.xLarge),
            emptyStateView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -AppTheme.Spacing.xLarge),
            emptyStateView.topAnchor.constraint(equalTo: tableView.topAnchor),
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

    private func updateSortMenu() {
        let actions = ProductSortOrder.allCases.map { order in
            UIAction(
                title: order.title,
                state: viewModel.sortOrder == order ? .on : .off
            ) { [weak self] _ in
                self?.viewModel.sortOrder = order
                self?.updateSortMenu()
                self?.tableView.reloadData()
            }
        }
        sortButton.menu = UIMenu(title: "排序方式", children: actions)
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
                self?.viewModel.loadCatalog()
            }
        } else if viewModel.isFiltering {
            emptyStateView.configure(
                symbolName: SymbolName.searchEmpty,
                title: "没有匹配的产品",
                message: "换个关键词或切换分类再试试。",
                actionTitle: "清除筛选"
            ) { [weak self] in
                self?.clearFilters()
            }
        } else {
            emptyStateView.configure(
                symbolName: SymbolName.emptyList,
                title: "暂无产品",
                message: "产品目录为空，稍后再试。",
                actionTitle: "重新加载"
            ) { [weak self] in
                self?.viewModel.loadCatalog()
            }
        }
    }

    private func clearFilters() {
        viewModel.selectedCategory = nil
        viewModel.searchText = ""
        searchController.searchBar.text = nil
        categoryControl.selectedSegmentIndex = 0
        tableView.reloadData()
        updateEmptyState()
    }

    // MARK: - Actions

    @objc private func categoryChanged() {
        let index = categoryControl.selectedSegmentIndex
        viewModel.selectedCategory = index <= 0 ? nil : viewModel.categories[index - 1]
        tableView.reloadData()
        updateEmptyState()
    }
}

// MARK: - UITableViewDataSource

extension ProductCatalogViewController: UITableViewDataSource {
    func numberOfSections(in tableView: UITableView) -> Int {
        1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.visibleProducts.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: ProductRowCell.reuseIdentifier,
            for: indexPath
        ) as? ProductRowCell else {
            return UITableViewCell()
        }
        let product = viewModel.visibleProducts[indexPath.row]
        cell.configure(with: product, isFavorite: viewModel.isFavorite(product))
        return cell
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "产品目录（\(viewModel.visibleProducts.count)）"
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "点击产品查看详细参数与卖点；收藏状态保存在本地。"
    }
}

// MARK: - UITableViewDelegate

extension ProductCatalogViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let product = viewModel.visibleProducts[indexPath.row]
        let detail = ProductDetailViewController(product: product, viewModel: viewModel)
        navigationController?.pushViewController(detail, animated: true)
    }
}

// MARK: - UISearchResultsUpdating

extension ProductCatalogViewController: UISearchResultsUpdating {
    func updateSearchResults(for searchController: UISearchController) {
        viewModel.searchText = searchController.searchBar.text ?? ""
        tableView.reloadData()
        updateEmptyState()
    }
}
