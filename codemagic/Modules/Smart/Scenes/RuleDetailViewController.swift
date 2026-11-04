import Combine
import UIKit

/// 规则详情：展示条件、动作与启停状态，可切换启用并在本页删除规则。
final class RuleDetailViewController: UIViewController {
    // MARK: - Properties

    private let viewModel: SmartViewModel
    private let ruleID: UUID
    private var cancellables = Set<AnyCancellable>()

    private let nameLabel = AppTheme.makeLabel(style: .title2, color: AppTheme.Palette.primaryText)
    private let summaryLabel = AppTheme.makeLabel(style: .body, color: AppTheme.Palette.secondaryText)
    private let createdLabel = AppTheme.makeLabel(style: .footnote, color: AppTheme.Palette.tertiaryText)
    private let toggleSwitch = UISwitch()
    private let deleteButton = UIButton(type: .system)

    // MARK: - Init

    init(viewModel: SmartViewModel, ruleID: UUID) {
        self.viewModel = viewModel
        self.ruleID = ruleID
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "规则详情"
        view.backgroundColor = AppTheme.Palette.background
        configureHierarchy()
        bindViewModel()
    }

    // MARK: - Configuration

    private func configureHierarchy() {
        let cardView = AppCardView()
        cardView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cardView)

        let toggleRowLabel = AppTheme.makeLabel(style: .body, color: AppTheme.Palette.primaryText)
        toggleRowLabel.text = "启用此规则"
        toggleSwitch.accessibilityLabel = "启用此规则"
        toggleSwitch.addTarget(self, action: #selector(toggleChanged), for: .valueChanged)

        let toggleRow = UIStackView(arrangedSubviews: [toggleRowLabel, toggleSwitch])
        toggleRow.axis = .horizontal
        toggleRow.alignment = .center

        let stack = UIStackView(arrangedSubviews: [nameLabel, summaryLabel, createdLabel, toggleRow])
        stack.axis = .vertical
        stack.spacing = AppTheme.Spacing.medium
        stack.setCustomSpacing(AppTheme.Spacing.xLarge, after: createdLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        cardView.contentView.addSubview(stack)

        deleteButton.setTitle("删除此规则", for: .normal)
        deleteButton.titleLabel?.font = AppTheme.Typography.font(.headline)
        deleteButton.setTitleColor(AppTheme.Palette.promotion, for: .normal)
        deleteButton.accessibilityLabel = "删除此规则"
        deleteButton.addAction(UIAction { [weak self] _ in
            self?.confirmDelete()
        }, for: .touchUpInside)
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(deleteButton)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: AppTheme.Spacing.large),
            cardView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: AppTheme.Spacing.large),
            cardView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -AppTheme.Spacing.large),

            stack.topAnchor.constraint(equalTo: cardView.contentView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: cardView.contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: cardView.contentView.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: cardView.contentView.bottomAnchor),

            deleteButton.topAnchor.constraint(equalTo: cardView.bottomAnchor, constant: AppTheme.Spacing.xLarge),
            deleteButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
        ])
    }

    private func bindViewModel() {
        viewModel.$rules
            .receive(on: RunLoop.main)
            .sink { [weak self] rules in
                guard let self else { return }
                guard let rule = rules.first(where: { $0.id == self.ruleID }) else {
                    self.navigationController?.popViewController(animated: true)
                    return
                }
                self.apply(rule)
            }
            .store(in: &cancellables)
    }

    private func apply(_ rule: AutomationRule) {
        nameLabel.text = rule.name
        summaryLabel.text = rule.summary
        createdLabel.text = "创建于 \(rule.createdAt.formatted(date: .abbreviated, time: .shortened))"
        toggleSwitch.setOn(rule.isEnabled, animated: false)
    }

    // MARK: - Actions

    @objc private func toggleChanged() {
        viewModel.setEnabled(toggleSwitch.isOn, forRuleID: ruleID)
    }

    private func confirmDelete() {
        let alert = UIAlertController(
            title: "删除规则",
            message: "删除后无法恢复，确定继续吗？",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.viewModel.removeRule(withID: self.ruleID)
        })
        present(alert, animated: true)
    }
}
