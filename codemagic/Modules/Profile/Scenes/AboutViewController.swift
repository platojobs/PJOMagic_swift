import UIKit

/// 关于页：版本信息与模块简介。
final class AboutViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "关于"
        view.backgroundColor = AppTheme.Palette.background
        configureHierarchy()
    }

    private func configureHierarchy() {
        let cardView = AppCardView()
        cardView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cardView)

        let iconView = UIImageView(image: AppTheme.symbolImage(SymbolName.version, textStyle: .largeTitle))
        iconView.tintColor = AppTheme.Palette.accent
        iconView.contentMode = .scaleAspectFit
        iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .largeTitle)

        let nameLabel = AppTheme.makeLabel(style: .title2, color: AppTheme.Palette.primaryText)
        nameLabel.text = "CodeMagic"

        let versionLabel = AppTheme.makeLabel(style: .subheadline, color: AppTheme.Palette.secondaryText)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "-"
        versionLabel.text = "版本 \(version)（Build \(build)）"

        let descriptionLabel = AppTheme.makeLabel(style: .body, color: AppTheme.Palette.secondaryText)
        descriptionLabel.text = "包含首页、智能、产品、商城、我的五个模块的演示应用：UIKit 承担导航与列表，SwiftUI 仅用于叶子行视图，所有业务数据存放于本地 JSON。"

        let stack = UIStackView(arrangedSubviews: [iconView, nameLabel, versionLabel, descriptionLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = AppTheme.Spacing.small
        stack.setCustomSpacing(AppTheme.Spacing.large, after: versionLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        cardView.contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: AppTheme.Spacing.large),
            cardView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: AppTheme.Spacing.large),
            cardView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -AppTheme.Spacing.large),

            stack.topAnchor.constraint(equalTo: cardView.contentView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: cardView.contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: cardView.contentView.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: cardView.contentView.bottomAnchor),
        ])
    }
}
