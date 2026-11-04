import UIKit

/// 账号信息头部：头像占位（SF Symbol）+ 名称 + 副标题。
final class ProfileHeaderCell: UITableViewCell {
    static let reuseIdentifier = "ProfileHeaderCell"

    private let avatarImageView = UIImageView()
    private let nameLabel = AppTheme.makeLabel(style: .title3, color: AppTheme.Palette.primaryText)
    private let subtitleLabel = AppTheme.makeLabel(style: .subheadline, color: AppTheme.Palette.secondaryText)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        configureHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with profile: AccountProfile) {
        nameLabel.text = profile.name
        subtitleLabel.text = profile.subtitle
        accessibilityLabel = "\(profile.name)，\(profile.subtitle)"
    }

    private func configureHierarchy() {
        avatarImageView.image = AppTheme.symbolImage(SymbolName.person, textStyle: .largeTitle)
        avatarImageView.tintColor = AppTheme.Palette.accent
        avatarImageView.contentMode = .scaleAspectFit
        avatarImageView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .largeTitle)
        avatarImageView.setContentHuggingPriority(.required, for: .horizontal)

        let textStack = UIStackView(arrangedSubviews: [nameLabel, subtitleLabel])
        textStack.axis = .vertical
        textStack.spacing = AppTheme.Spacing.xSmall

        let stack = UIStackView(arrangedSubviews: [avatarImageView, textStack])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = AppTheme.Spacing.large
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            avatarImageView.widthAnchor.constraint(equalToConstant: AppTheme.Metrics.avatarSize),
            avatarImageView.heightAnchor.constraint(equalToConstant: AppTheme.Metrics.avatarSize),

            stack.topAnchor.constraint(equalTo: contentView.layoutMarginsGuide.topAnchor, constant: AppTheme.Spacing.medium),
            stack.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: contentView.layoutMarginsGuide.bottomAnchor, constant: -AppTheme.Spacing.medium),
        ])
    }
}

/// 设置开关行：图标 + 标题 + 说明 + UISwitch。
final class SettingsSwitchCell: UITableViewCell {
    static let reuseIdentifier = "SettingsSwitchCell"

    private let iconImageView = UIImageView()
    private let titleLabel = AppTheme.makeLabel(style: .body, color: AppTheme.Palette.primaryText)
    private let subtitleLabel = AppTheme.makeLabel(style: .caption1, color: AppTheme.Palette.secondaryText)
    private let toggleSwitch = UISwitch()

    private var onToggle: ((Bool) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        configureHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        symbolName: String,
        title: String,
        subtitle: String,
        isOn: Bool,
        onToggle: @escaping (Bool) -> Void
    ) {
        iconImageView.image = AppTheme.symbolImage(symbolName, textStyle: .body)
        titleLabel.text = title
        subtitleLabel.text = subtitle
        toggleSwitch.setOn(isOn, animated: false)
        toggleSwitch.accessibilityLabel = title
        self.onToggle = onToggle
    }

    private func configureHierarchy() {
        iconImageView.tintColor = AppTheme.Palette.accent
        iconImageView.contentMode = .scaleAspectFit
        iconImageView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .body)
        iconImageView.setContentHuggingPriority(.required, for: .horizontal)

        let textStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        textStack.axis = .vertical
        textStack.spacing = AppTheme.Spacing.xSmall

        let stack = UIStackView(arrangedSubviews: [iconImageView, textStack, toggleSwitch])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = AppTheme.Spacing.medium
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        toggleSwitch.addTarget(self, action: #selector(toggleChanged), for: .valueChanged)

        NSLayoutConstraint.activate([
            iconImageView.widthAnchor.constraint(equalToConstant: AppTheme.Spacing.xLarge),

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
