import UIKit

/// 首页概览卡片：设备数、在线数、启用规则数、促销数，并可跳转到智能模块。
final class HomeSummaryCell: UITableViewCell {
    static let reuseIdentifier = "HomeSummaryCell"

    // MARK: - Subviews

    private let cardView = AppCardView()
    private let titleLabel = AppTheme.makeLabel(style: .headline, color: AppTheme.Palette.primaryText)
    private let metricsStack = UIStackView()
    private let rulesButton = AppTheme.makePillButton(title: "查看智能规则", symbolName: SymbolName.ruleTrigger)

    private var onOpenRules: (() -> Void)?

    // MARK: - Init

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        configureHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Configuration

    func configure(summary: HomeSummary, onOpenRules: @escaping () -> Void) {
        titleLabel.text = "家庭概览"
        self.onOpenRules = onOpenRules

        metricsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        metricsStack.addArrangedSubview(makeMetric(value: "\(summary.deviceCount)", title: "设备"))
        metricsStack.addArrangedSubview(makeMetric(value: "\(summary.onlineDeviceCount)", title: "在线"))
        metricsStack.addArrangedSubview(makeMetric(value: "\(summary.enabledRuleCount)", title: "启用规则"))
        metricsStack.addArrangedSubview(makeMetric(value: "\(summary.promotionCount)", title: "在售促销"))

        let status = summary.notificationsEnabled ? "通知已开启" : "通知未开启"
        rulesButton.setTitle("\(status) · 查看智能规则", for: .normal)
    }

    // MARK: - Hierarchy

    private func configureHierarchy() {
        cardView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(cardView)

        metricsStack.axis = .horizontal
        metricsStack.distribution = .fillEqually
        metricsStack.spacing = AppTheme.Spacing.small

        let stack = UIStackView(arrangedSubviews: [titleLabel, metricsStack, rulesButton])
        stack.axis = .vertical
        stack.spacing = AppTheme.Spacing.medium
        stack.translatesAutoresizingMaskIntoConstraints = false
        cardView.contentView.addSubview(stack)

        rulesButton.addAction(UIAction { [weak self] _ in
            self?.onOpenRules?()
        }, for: .touchUpInside)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: AppTheme.Spacing.xSmall),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: AppTheme.Spacing.large),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -AppTheme.Spacing.large),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -AppTheme.Spacing.xSmall),

            stack.topAnchor.constraint(equalTo: cardView.contentView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: cardView.contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: cardView.contentView.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: cardView.contentView.bottomAnchor),
        ])
    }

    private func makeMetric(value: String, title: String) -> UIView {
        let valueLabel = AppTheme.makeLabel(style: .title3, color: AppTheme.Palette.primaryText)
        valueLabel.text = value
        valueLabel.font = UIFontMetrics(forTextStyle: .title3)
            .scaledFont(for: .systemFont(ofSize: 22, weight: .semibold))

        let titleLabel = AppTheme.makeLabel(style: .caption1, color: AppTheme.Palette.secondaryText)
        titleLabel.text = title

        let stack = UIStackView(arrangedSubviews: [valueLabel, titleLabel])
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = AppTheme.Spacing.xSmall
        return stack
    }
}
