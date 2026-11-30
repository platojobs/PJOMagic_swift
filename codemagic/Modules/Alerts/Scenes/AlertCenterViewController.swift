import UIKit

/// 告警记录列表：规则 / 场景告警按天分组，可筛选、加载更多与清空。
final class AlertCenterViewController: UIViewController {
    private let viewModel: AlertCenterViewModel
    private let onOpenRules: (() -> Void)?

    private let filterControl: UISegmentedControl
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyStateView = EmptyStateView()
    private let refreshControl = UIRefreshControl()
    private let loadMoreButton = AppButton(style: .secondary, title: L10n.t("alerts.loadMore"))
    private let footerView = UIView()
    private var shownErrorMessage: String?

    init(viewModel: AlertCenterViewModel, onOpenRules: (() -> Void)? = nil) {
        self.viewModel = viewModel
        self.onOpenRules = onOpenRules
        filterControl = UISegmentedControl(items: AlertCenterViewModel.Filter.allCases.map(\.title))
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L10n.t("alerts.title")
        view.backgroundColor = Palette.canvas
        configureNavigation()
        configureFilter()
        configureTableView()
        configureFooter()
        viewModel.onChange = { [weak self] in self?.applyState() }
        viewModel.onCleared = { [weak self] in
            guard let self else { return }
            ToastView.show(L10n.t("alerts.clearDone"), kind: .success, in: self)
        }
        viewModel.reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        viewModel.reload()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard tableView.tableFooterView === footerView,
              footerView.bounds.width != tableView.bounds.width else { return }
        footerView.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: 72)
        tableView.tableFooterView = footerView
    }

    private func configureNavigation() {
        let clear = UIBarButtonItem(
            title: L10n.t("alerts.clear"),
            style: .plain,
            target: self,
            action: #selector(confirmClear)
        )
        clear.accessibilityLabel = L10n.t("alerts.clear")
        navigationItem.rightBarButtonItem = clear
    }

    private func configureFilter() {
        filterControl.selectedSegmentIndex = viewModel.filter.rawValue
        filterControl.addTarget(self, action: #selector(handleFilterChange), for: .valueChanged)
        filterControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(filterControl)
        NSLayoutConstraint.activate([
            filterControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: Layout.space8),
            filterControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Layout.pageMargin),
            filterControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Layout.pageMargin),
        ])
    }

    private func configureTableView() {
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = Palette.canvas
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "AlertCell")
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 64
        tableView.separatorInset = UIEdgeInsets(
            top: 0,
            left: Layout.pageMargin,
            bottom: 0,
            right: Layout.pageMargin
        )
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        tableView.refreshControl = refreshControl
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: filterControl.bottomAnchor, constant: Layout.space8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func configureFooter() {
        footerView.frame = CGRect(x: 0, y: 0, width: 0, height: 72)
        footerView.autoresizingMask = [.flexibleWidth]
        loadMoreButton.translatesAutoresizingMaskIntoConstraints = false
        loadMoreButton.addTarget(self, action: #selector(handleLoadMore), for: .touchUpInside)
        footerView.addSubview(loadMoreButton)
        NSLayoutConstraint.activate([
            loadMoreButton.topAnchor.constraint(equalTo: footerView.topAnchor, constant: Layout.space8),
            loadMoreButton.bottomAnchor.constraint(equalTo: footerView.bottomAnchor, constant: -Layout.space8),
            loadMoreButton.centerXAnchor.constraint(equalTo: footerView.centerXAnchor),
            loadMoreButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 160),
        ])
    }

    private func applyState() {
        if viewModel.isEmpty {
            configureEmptyState()
            tableView.backgroundView = emptyStateView
            tableView.separatorStyle = .none
        } else {
            tableView.backgroundView = nil
            tableView.separatorStyle = .singleLine
        }
        tableView.tableFooterView = viewModel.hasMore ? footerView : nil
        navigationItem.rightBarButtonItem?.isEnabled = viewModel.canClear
        tableView.reloadData()
        refreshControl.endRefreshing()
        if let message = viewModel.lastErrorMessage {
            if message != shownErrorMessage {
                shownErrorMessage = message
                ToastView.show(message, kind: .failure, in: self)
            }
        } else {
            shownErrorMessage = nil
        }
    }

    private func configureEmptyState() {
        if let message = viewModel.lastErrorMessage {
            emptyStateView.configure(
                symbolName: SymbolName.warning,
                title: L10n.t("alerts.loadFailedTitle"),
                message: message,
                actionTitle: L10n.t("common.retry")
            ) { [weak self] in
                self?.viewModel.reload()
            }
        } else if viewModel.isFilteredEmpty {
            emptyStateView.configure(
                symbolName: SymbolName.alert,
                title: L10n.t("alerts.filterEmptyTitle"),
                message: L10n.t("alerts.filterEmptyMessage"),
                actionTitle: L10n.t("alerts.showAll")
            ) { [weak self] in
                guard let self else { return }
                self.filterControl.selectedSegmentIndex = AlertCenterViewModel.Filter.all.rawValue
                self.viewModel.updateFilter(.all)
            }
        } else {
            emptyStateView.configure(
                symbolName: SymbolName.alert,
                title: L10n.t("alerts.emptyTitle"),
                message: L10n.t("alerts.emptyMessage"),
                actionTitle: L10n.t("alerts.openRules")
            ) { [weak self] in
                self?.onOpenRules?()
            }
        }
    }

    @objc private func handleFilterChange() {
        guard let filter = AlertCenterViewModel.Filter(rawValue: filterControl.selectedSegmentIndex) else {
            return
        }
        viewModel.updateFilter(filter)
        tableView.setContentOffset(.zero, animated: false)
    }

    @objc private func handleRefresh() {
        viewModel.reload()
    }

    @objc private func handleLoadMore() {
        viewModel.loadMore()
    }

    @objc private func confirmClear() {
        let alert = UIAlertController(
            title: L10n.t("alerts.clearConfirmTitle"),
            message: L10n.t("alerts.clearConfirmMessage"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: L10n.t("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: L10n.t("alerts.clear"), style: .destructive) { [weak self] _ in
            self?.viewModel.clearAll()
        })
        present(alert, animated: true)
    }
}

extension AlertCenterViewController: UITableViewDataSource {
    func numberOfSections(in tableView: UITableView) -> Int {
        viewModel.sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.sections[section].entries.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        viewModel.sections[section].title
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "AlertCell", for: indexPath)
        let entry = viewModel.sections[indexPath.section].entries[indexPath.row]
        let time = DateFormatter.localizedString(
            from: entry.occurredAt,
            dateStyle: .none,
            timeStyle: .short
        )
        var configuration = cell.defaultContentConfiguration()
        configuration.text = entry.message
        configuration.textProperties.numberOfLines = 0
        configuration.textProperties.color = entry.level == .warning
            ? Palette.textPrimary
            : Palette.textSecondary
        configuration.secondaryText = "\(entry.level.title) · \(time)"
        configuration.secondaryTextProperties.color = entry.level == .warning
            ? Palette.warning
            : Palette.textTertiary
        cell.contentConfiguration = configuration
        cell.selectionStyle = .none
        cell.accessibilityLabel = "\(entry.level.title), \(time), \(entry.message)"
        return cell
    }
}

extension AlertCenterViewController: UITableViewDelegate {}
