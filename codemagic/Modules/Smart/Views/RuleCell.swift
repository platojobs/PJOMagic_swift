import UIKit

/// 自动化规则行：名称、条件与动作摘要、启停开关。
final class RuleCell: UITableViewCell {
    static let reuseIdentifier = "RuleCell"

    // MARK: - Subviews

    private let nameLabel = AppTheme.makeLabel(style: .headline, color: AppTheme.Palette.primaryText)
    private let summaryLabel = AppTheme.makeLabel(style: .subheadline, color: AppTheme.Palette.secondaryText)
    private let stateImageView = UIImageView()
    private let toggleSwitch = UISwitch()

    private var onToggle: ((Bool) -> Void)?

    // MARK: - Init

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        configureHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Configuration

    func configure(with rule: AutomationRule, onToggle: @escaping (Bool) -> Void) {
        nameLabel.text = rule.name
        summaryLabel.text = rule.summary
        self.onToggle = onToggle
        toggleSwitch.setOn(rule.isEnabled, animated: false)
        toggleSwitch.accessibilityLabel = "启用规则 \(rule.name)"

        stateImageView.image = AppTheme.symbolImage(
            rule.isEnabled ? SymbolName.ruleEnabled : SymbolName.ruleDisabled,
            textStyle: .caption1
        )
        stateImageView.tintColor = rule.isEnabled ? AppTheme.Palette.success : AppTheme.Palette.tertiaryText
    }

    // MARK: - Hierarchy

    private func configureHierarchy() {
        stateImageView.contentMode = .scaleAspectFit
        stateImageView.setContentHuggingPriority(.required, for: .horizontal)

        let textStack = UIStackView(arrangedSubviews: [nameLabel, summaryLabel])
        textStack.axis = .vertical
        textStack.spacing = AppTheme.Spacing.xSmall

        let stack = UIStackView(arrangedSubviews: [stateImageView, textStack, toggleSwitch])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = AppTheme.Spacing.medium
        stack.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(stack)
        toggleSwitch.addTarget(self, action: #selector(toggleChanged), for: .valueChanged)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.layoutMarginsGuide.topAnchor, constant: AppTheme.Spacing.small),
            stack.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: contentView.layoutMarginsGuide.bottomAnchor, constant: -AppTheme.Spacing.small),
        ])
    }

    @objc private func toggleChanged() {
        onToggle?(toggleSwitch.isOn)
    }
}
