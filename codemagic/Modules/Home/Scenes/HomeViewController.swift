import Combine
import UIKit

/// 首页：概览卡片 + 场景快捷入口 + 最近动态。
///
/// 只展示其它模块的关键状态快照，跨模块跳转通过装配层注入的闭包完成，
/// 不直接引用智能模块的视图控制器。
final class HomeViewController: UIViewController {
    // MARK: - Sections

    private enum Section: Int, CaseIterable {
        case summary
        case scenes
        case recent
    }

    // MARK: - Properties

    private let viewModel: HomeViewModel
    private let onOpenAutomation: (() -> Void)?
    private var cancellables = Set<AnyCancellable>()

    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.estimatedRowHeight = AppTheme.Metrics.estimatedRowHeight
        tableView.register(HomeSummaryCell.self, forCellReuseIdentifier: HomeSummaryCell.reuseIdentifier)
        tableView.register(SceneShortcutCell.self, forCellReuseIdentifier: SceneShortcutCell.reuseIdentifier)
        tableView.register(ItemRowCell.self, forCellReuseIdentifier: ItemRowCell.reuseIdentifier)
        return tableView
    }()

    // MARK: - Init

    init(viewModel: HomeViewModel, onOpenAutomation: (() -> Void)? = nil) {
        self.viewModel = viewModel
        self.onOpenAutomation = onOpenAutomation
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "首页"
        view.backgroundColor = AppTheme.Palette.background
        configureHierarchy()
        bindViewModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 每次回到首页都重新读取其它模块的状态快照。
        viewModel.refreshSummary()
    }

    // MARK: - Configuration

    private func configureHierarchy() {
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func bindViewModel() {
        Publishers.CombineLatest(viewModel.$summary, viewModel.activityViewModel.$items)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.tableView.reloadData()
            }
            .store(in: &cancellables)
    }

    // MARK: - Actions

    private func executeScene(_ scene: SceneShortcut) {
        viewModel.executeScene(scene)
        let alert = UIAlertController(
            title: "已执行「\(scene.name)」",
            message: "\(scene.detail)，已写入最近动态并保存到本地。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }

    private func openRecentActivityList() {
        let viewController = RecentActivityListViewController(viewModel: viewModel.activityViewModel)
        navigationController?.pushViewController(viewController, animated: true)
    }
}

// MARK: - UITableViewDataSource

extension HomeViewController: UITableViewDataSource {
    func numberOfSections(in tableView: UITableView) -> Int {
        Section.allCases.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guard let section = Section(rawValue: section) else { return 0 }
        switch section {
        case .summary:
            return 1
        case .scenes:
            return viewModel.scenes.count
        case .recent:
            let visibleCount = viewModel.recentItems.isEmpty ? 1 : viewModel.recentItems.count
            return visibleCount + 1
        }
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        guard let section = Section(rawValue: section) else { return nil }
        switch section {
        case .summary:
            return nil
        case .scenes:
            return "场景快捷入口"
        case .recent:
            return "最近动态"
        }
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        guard let section = Section(rawValue: section), section == .recent else { return nil }
        return "执行场景会自动记录一条动态，数据保存在本地。"
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let section = Section(rawValue: indexPath.section) else { return UITableViewCell() }

        switch section {
        case .summary:
            guard let cell = tableView.dequeueReusableCell(
                withIdentifier: HomeSummaryCell.reuseIdentifier,
                for: indexPath
            ) as? HomeSummaryCell else {
                return UITableViewCell()
            }
            cell.configure(summary: viewModel.summary) { [weak self] in
                self?.onOpenAutomation?()
            }
            return cell

        case .scenes:
            guard let cell = tableView.dequeueReusableCell(
                withIdentifier: SceneShortcutCell.reuseIdentifier,
                for: indexPath
            ) as? SceneShortcutCell else {
                return UITableViewCell()
            }
            cell.configure(with: viewModel.scenes[indexPath.row])
            return cell

        case .recent:
            let items = viewModel.recentItems
            if items.isEmpty {
                let cell = tableView.dequeueReusableCell(withIdentifier: "EmptyRecentCell")
                    ?? UITableViewCell(style: .default, reuseIdentifier: "EmptyRecentCell")
                cell.textLabel?.text = "还没有动态，执行场景后会显示在这里。"
                cell.textLabel?.font = AppTheme.Typography.font(.subheadline)
                cell.textLabel?.textColor = AppTheme.Palette.secondaryText
                cell.selectionStyle = .none
                return cell
            }
            if indexPath.row < items.count {
                guard let cell = tableView.dequeueReusableCell(
                    withIdentifier: ItemRowCell.reuseIdentifier,
                    for: indexPath
                ) as? ItemRowCell else {
                    return UITableViewCell()
                }
                cell.configure(with: items[indexPath.row])
                return cell
            }
            let cell = tableView.dequeueReusableCell(withIdentifier: "ViewAllCell")
                ?? UITableViewCell(style: .default, reuseIdentifier: "ViewAllCell")
            cell.textLabel?.text = "查看全部动态"
            cell.textLabel?.font = AppTheme.Typography.font(.subheadline)
            cell.textLabel?.textColor = AppTheme.Palette.accent
            cell.accessoryType = .disclosureIndicator
            return cell
        }
    }
}

// MARK: - UITableViewDelegate

extension HomeViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let section = Section(rawValue: indexPath.section) else { return }

        switch section {
        case .summary:
            break
        case .scenes:
            executeScene(viewModel.scenes[indexPath.row])
        case .recent:
            let items = viewModel.recentItems
            if items.isEmpty {
                openRecentActivityList()
            } else if indexPath.row < items.count {
                let detail = ActivityDetailViewController(item: items[indexPath.row])
                navigationController?.pushViewController(detail, animated: true)
            } else {
                openRecentActivityList()
            }
        }
    }
}
