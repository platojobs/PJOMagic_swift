import Combine
import UIKit

/// 智能模块：自动化规则列表，支持启停、新建与进入详情。
final class SmartViewController: UIViewController {
    // MARK: - Properties

    private let viewModel: SmartViewModel
    private var cancellables = Set<AnyCancellable>()

    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = AppTheme.Metrics.estimatedRowHeight
        tableView.register(RuleCell.self, forCellReuseIdentifier: RuleCell.reuseIdentifier)
        return tableView
    }()

    private let emptyStateView = EmptyStateView()
    private weak var pendingAddAction: UIAlertAction?

    // MARK: - Init

    init(viewModel: SmartViewModel) {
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
        title = "智能"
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
            action: #selector(addRuleButtonTapped)
        )
        addButton.accessibilityLabel = "新建自动化规则"
        navigationItem.rightBarButtonItem = addButton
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
        viewModel.$rules
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.tableView.reloadData()
                self?.updateEmptyState()
            }
            .store(in: &cancellables)
    }

    private func updateEmptyState() {
        let isEmpty = viewModel.rules.isEmpty
        tableView.isHidden = isEmpty
        emptyStateView.isHidden = !isEmpty
        guard isEmpty else { return }

        emptyStateView.configure(
            symbolName: SymbolName.ruleTrigger,
            title: "还没有自动化规则",
            message: "创建一条「当…则…」规则，让设备在合适的时候自动执行。",
            actionTitle: "新建规则"
        ) { [weak self] in
            self?.presentAddRuleAlert()
        }
    }

    // MARK: - Actions

    @objc private func addRuleButtonTapped() {
        presentAddRuleAlert()
    }

    private func presentAddRuleAlert() {
        let alert = UIAlertController(
            title: "新建自动化规则",
            message: "填写规则名称与触发条件，动作默认执行回家场景。",
            preferredStyle: .alert
        )

        alert.addTextField { field in
            field.placeholder = "规则名称"
            field.accessibilityLabel = "规则名称"
            field.addTarget(self, action: #selector(self.ruleNameDidChange(_:)), for: .editingChanged)
        }
        alert.addTextField { field in
            field.placeholder = "触发条件，例如 每天 22:00"
            field.accessibilityLabel = "触发条件"
        }

        let cancelAction = UIAlertAction(title: "取消", style: .cancel) { [weak self] _ in
            self?.pendingAddAction = nil
        }
        let addAction = UIAlertAction(title: "创建", style: .default) { [weak self, weak alert] _ in
            guard let self,
                  let name = alert?.textFields?.first?.text,
                  let trigger = alert?.textFields?.last?.text
            else { return }
            self.viewModel.addRule(
                name: name,
                triggerDescription: trigger,
                actionDescription: "执行回家场景"
            )
            self.pendingAddAction = nil
        }
        addAction.isEnabled = false
        pendingAddAction = addAction

        alert.addAction(cancelAction)
        alert.addAction(addAction)
        present(alert, animated: true)
    }

    @objc private func ruleNameDidChange(_ field: UITextField) {
        let trimmed = field.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        pendingAddAction?.isEnabled = !trimmed.isEmpty
    }
}

// MARK: - UITableViewDataSource

extension SmartViewController: UITableViewDataSource {
    func numberOfSections(in tableView: UITableView) -> Int {
        1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.rules.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: RuleCell.reuseIdentifier,
            for: indexPath
        ) as? RuleCell else {
            return UITableViewCell()
        }
        let rule = viewModel.rules[indexPath.row]
        cell.configure(with: rule) { [weak self] isEnabled in
            self?.viewModel.setEnabled(isEnabled, forRuleID: rule.id)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "自动化规则（\(viewModel.enabledCount)/\(viewModel.rules.count) 启用）"
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "规则保存在本地 JSON 文件，重启应用后仍然生效。"
    }
}

// MARK: - UITableViewDelegate

extension SmartViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let rule = viewModel.rules[indexPath.row]
        let detail = RuleDetailViewController(viewModel: viewModel, ruleID: rule.id)
        navigationController?.pushViewController(detail, animated: true)
    }
}
