import UIKit

/// 单条动态详情：展示标题、描述与时间，属于纯读取页面。
final class ActivityDetailViewController: UIViewController {
    private let item: Item

    init(item: Item) {
        self.item = item
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "动态详情"
        view.backgroundColor = AppTheme.Palette.background
        configureHierarchy()
    }

    private func configureHierarchy() {
        let cardView = AppCardView()
        cardView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cardView)

        let titleLabel = AppTheme.makeLabel(style: .title2, color: AppTheme.Palette.primaryText)
        titleLabel.text = item.title

        let subtitleLabel = AppTheme.makeLabel(style: .body, color: AppTheme.Palette.secondaryText)
        subtitleLabel.text = item.subtitle

        let timeLabel = AppTheme.makeLabel(style: .footnote, color: AppTheme.Palette.tertiaryText)
        timeLabel.text = item.timestamp.formatted(date: .abbreviated, time: .standard)

        let stack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel, timeLabel])
        stack.axis = .vertical
        stack.spacing = AppTheme.Spacing.medium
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
