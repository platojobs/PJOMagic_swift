import SwiftUI
import UIKit

/// 用 UIHostingController 承载 SwiftUI 行视图的 UIKit 单元格。
/// 这里用 SwiftUI 是因为行布局简单、纯展示，能减少样板代码；
/// 列表、导航与交互仍由 UIKit 负责。
final class ItemRowCell: UITableViewCell {
    static let reuseIdentifier = "ItemRowCell"

    private lazy var hostingController = UIHostingController(
        rootView: ItemRowView(item: Item(title: "", subtitle: ""))
    )

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        configureHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: Item) {
        hostingController.rootView = ItemRowView(item: item)
        accessibilityLabel = "\(item.title)，\(item.subtitle)"
    }

    private func configureHierarchy() {
        selectionStyle = .none
        let hostingView = hostingController.view!
        hostingView.backgroundColor = .clear
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(hostingView)

        let margins = contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            hostingView.topAnchor.constraint(equalTo: margins.topAnchor, constant: AppTheme.Spacing.small),
            hostingView.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            hostingView.bottomAnchor.constraint(equalTo: margins.bottomAnchor, constant: -AppTheme.Spacing.small),
        ])
    }
}
