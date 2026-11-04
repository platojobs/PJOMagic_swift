import Combine
import UIKit

/// 最近动态完整列表：支持搜索、新增与左滑删除，所有变更立即写入本地 JSON。
final class RecentActivityListViewController: UIViewController {
    // MARK: - Properties

    private let viewModel: ContentViewModel
    private var cancellables = Set<AnyCancellable>()

    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = AppTheme.Metrics.estimatedRowHeight
        tableView.register(ItemRowCell.self, forCellReuseIdentifier: ItemRowCell.reuseIdentifier)
        return tableView
    }()

    private let emptyStateView = EmptyStateView()

    private lazy var searchController: UISearchController = {
        let searchController = UISearchController(searchResultsController: nil)
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchResultsUpdater = self
        searchController.searchBar.placeholder = "搜索标题或描述"
        searchController.searchBar.autocapitalizationType = .none
        searchController.searchBar.searchTextField.accessibilityLabel = "搜索动态"
        return searchController
    }()

    private weak var pendingAddAction: UIAlertAction?

    // MARK: - Init

    init(viewModel: ContentViewModel) {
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
        title = "最近动态"
        view.backgroundColor = AppTheme.Palette.background
        configureNavigationBar()
        configureHierarchy()
        bindViewModel()
        updateEmptyState()
    }

    // MARK: - Configuration

    private func configureNavigationBar() {
        let addButton = UIBarButtonItem(
            image: AppTheme.symbolImage(SymbolName.add),
            style: .plain,
            target: self,
            action: #selector(addItemButtonTapped)
        )
        addButton.accessibilityLabel = "新增动态"
        navigationItem.rightBarButtonItem = addButton

        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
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

            emptyStateView.leadingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.leadingAnchor,
                constant: AppTheme.Spacing.xLarge
            ),
            emptyStateView.trailingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.trailingAnchor,
                constant: -AppTheme.Spacing.xLarge
            ),
            emptyStateView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            emptyStateView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
    }

    private func bindViewModel() {
        Publishers.CombineLatest(viewModel.$items, viewModel.$searchText)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshContent()
            }
            .store(in: &cancellables)
    }

    // MARK: - Content Updates

    private func refreshContent() {
        tableView.reloadData()
        updateEmptyState()
    }

    private func updateEmptyState() {
        let hasVisibleItems = !viewModel.visibleItems.isEmpty
        tableView.isHidden = !hasVisibleItems
        emptyStateView.isHidden = hasVisibleItems

        guard !hasVisibleItems else { return }

        let query = viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        if viewModel.items.isEmpty {
            emptyStateView.configure(
                symbolName: SymbolName.emptyList,
                title: "还没有动态",
                message: "点击右上角的加号，或回到首页执行一个场景，添加第一条记录。",
                actionTitle: "添加第一条记录"
            ) { [weak self] in
                self?.presentAddItemAlert()
            }
        } else {
            emptyStateView.configure(
                symbolName: SymbolName.searchEmpty,
                title: "没有找到匹配项",
                message: "没有与「\(query)」匹配的动态，换个关键词试试。",
                actionTitle: "清空搜索"
            ) { [weak self] in
                self?.clearSearch()
            }
        }
    }

    // MARK: - Actions

    @objc private func addItemButtonTapped() {
        presentAddItemAlert()
    }

    private func presentAddItemAlert() {
        let alert = UIAlertController(
            title: "新建动态",
            message: "输入标题与描述，保存后会写入本地 JSON 存储。",
            preferredStyle: .alert
        )

        alert.addTextField { field in
            field.placeholder = "标题"
            field.accessibilityLabel = "标题"
            field.autocapitalizationType = .sentences
            field.returnKeyType = .next
            field.addTarget(self, action: #selector(self.titleFieldDidChange(_:)), for: .editingChanged)
        }
        alert.addTextField { field in
            field.placeholder = "描述（可选）"
            field.accessibilityLabel = "描述"
            field.clearButtonMode = .whileEditing
        }

        let cancelAction = UIAlertAction(title: "取消", style: .cancel) { [weak self] _ in
            self?.pendingAddAction = nil
        }

        let addAction = UIAlertAction(title: "添加", style: .default) { [weak self, weak alert] _ in
            guard let self, let title = alert?.textFields?.first?.text else { return }
            let subtitle = alert?.textFields?.last?.text ?? ""
            self.viewModel.addItem(title: title, subtitle: subtitle)
            self.pendingAddAction = nil
        }
        addAction.isEnabled = false
        pendingAddAction = addAction

        alert.addAction(cancelAction)
        alert.addAction(addAction)
        present(alert, animated: true)
    }

    private func clearSearch() {
        searchController.searchBar.text = nil
        viewModel.searchText = ""
        searchController.isActive = false
    }

    @objc private func titleFieldDidChange(_ field: UITextField) {
        let trimmedTitle = field.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        pendingAddAction?.isEnabled = !trimmedTitle.isEmpty
    }
}

// MARK: - UITableViewDataSource

extension RecentActivityListViewController: UITableViewDataSource {
    func numberOfSections(in tableView: UITableView) -> Int {
        1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.visibleItems.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: ItemRowCell.reuseIdentifier,
            for: indexPath
        ) as? ItemRowCell else {
            return UITableViewCell()
        }
        cell.configure(with: viewModel.visibleItems[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "动态记录"
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "点击右上角「+」新增记录，左滑可删除。"
    }
}

// MARK: - UITableViewDelegate

extension RecentActivityListViewController: UITableViewDelegate {
    func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        let item = viewModel.visibleItems[indexPath.row]

        let deleteAction = UIContextualAction(style: .destructive, title: "删除") { [weak self] _, _, completion in
            guard let self,
                  let index = self.viewModel.items.firstIndex(where: { $0.id == item.id })
            else {
                completion(false)
                return
            }
            self.viewModel.removeItem(at: IndexSet(integer: index))
            completion(true)
        }
        deleteAction.image = AppTheme.symbolImage(SymbolName.delete)

        return UISwipeActionsConfiguration(actions: [deleteAction])
    }
}

// MARK: - UISearchResultsUpdating

extension RecentActivityListViewController: UISearchResultsUpdating {
    func updateSearchResults(for searchController: UISearchController) {
        viewModel.searchText = searchController.searchBar.text ?? ""
    }
}
