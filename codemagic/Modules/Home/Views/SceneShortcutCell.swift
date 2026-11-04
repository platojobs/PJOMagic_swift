import UIKit

/// 场景快捷入口行：图标 + 名称 + 说明，点击整行执行场景。
final class SceneShortcutCell: UITableViewCell {
    static let reuseIdentifier = "SceneShortcutCell"

    // MARK: - Subviews

    private let sceneImageView = UIImageView()
    private let nameLabel = AppTheme.makeLabel(style: .headline, color: AppTheme.Palette.primaryText)
    private let detailLabel = AppTheme.makeLabel(style: .subheadline, color: AppTheme.Palette.secondaryText)
    private let playImageView = UIImageView()

    // MARK: - Init

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        accessoryType = .disclosureIndicator
        configureHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Configuration

    func configure(with scene: SceneShortcut) {
        sceneImageView.image = AppTheme.symbolImage(scene.symbolName, textStyle: .body)
        sceneImageView.tintColor = AppTheme.Palette.accent
        nameLabel.text = scene.name
        detailLabel.text = scene.detail
        playImageView.image = AppTheme.symbolImage(SymbolName.play, textStyle: .caption1)
        playImageView.tintColor = AppTheme.Palette.tertiaryText

        accessibilityLabel = "执行场景 \(scene.name)，\(scene.detail)"
        isAccessibilityElement = true
    }

    // MARK: - Hierarchy

    private func configureHierarchy() {
        sceneImageView.contentMode = .scaleAspectFit
        sceneImageView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .headline)
        sceneImageView.setContentHuggingPriority(.required, for: .horizontal)

        playImageView.contentMode = .scaleAspectFit
        playImageView.setContentHuggingPriority(.required, for: .horizontal)

        let textStack = UIStackView(arrangedSubviews: [nameLabel, detailLabel])
        textStack.axis = .vertical
        textStack.spacing = AppTheme.Spacing.xSmall

        let stack = UIStackView(arrangedSubviews: [sceneImageView, textStack, playImageView])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = AppTheme.Spacing.medium
        stack.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.layoutMarginsGuide.topAnchor, constant: AppTheme.Spacing.xSmall),
            stack.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: contentView.layoutMarginsGuide.bottomAnchor, constant: -AppTheme.Spacing.xSmall),
        ])
    }
}
