import UIKit

/// 产品列表行：名称、卖点、品类、价格与收藏状态。
final class ProductRowCell: UITableViewCell {
    static let reuseIdentifier = "ProductRowCell"

    // MARK: - Subviews

    private let nameLabel = AppTheme.makeLabel(style: .headline, color: AppTheme.Palette.primaryText)
    private let taglineLabel = AppTheme.makeLabel(style: .subheadline, color: AppTheme.Palette.secondaryText)
    private let categoryLabel = AppTheme.makeLabel(style: .caption1, color: AppTheme.Palette.tertiaryText)
    private let priceLabel = AppTheme.makeLabel(style: .headline, color: AppTheme.Palette.highlight)
    private let favoriteImageView = UIImageView()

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

    func configure(with product: Product, isFavorite: Bool) {
        nameLabel.text = product.name
        taglineLabel.text = product.tagline
        categoryLabel.text = product.category.displayName
        priceLabel.text = PriceFormatter.cny(cents: product.priceCents)

        favoriteImageView.image = AppTheme.symbolImage(
            isFavorite ? SymbolName.favoriteFilled : SymbolName.favorite,
            textStyle: .footnote
        )
        favoriteImageView.tintColor = isFavorite ? AppTheme.Palette.favorite : AppTheme.Palette.tertiaryText
        favoriteImageView.isHidden = !isFavorite

        accessibilityLabel = "\(product.name)，\(product.category.displayName)，\(priceLabel.text ?? "")"
    }

    // MARK: - Hierarchy

    private func configureHierarchy() {
        favoriteImageView.contentMode = .scaleAspectFit
        favoriteImageView.setContentHuggingPriority(.required, for: .horizontal)
        priceLabel.setContentHuggingPriority(.required, for: .horizontal)
        priceLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let detailStack = UIStackView(arrangedSubviews: [nameLabel, taglineLabel, categoryLabel])
        detailStack.axis = .vertical
        detailStack.spacing = AppTheme.Spacing.xSmall

        let trailingStack = UIStackView(arrangedSubviews: [favoriteImageView, priceLabel])
        trailingStack.axis = .vertical
        trailingStack.alignment = .trailing
        trailingStack.spacing = AppTheme.Spacing.xSmall

        let stack = UIStackView(arrangedSubviews: [detailStack, trailingStack])
        stack.axis = .horizontal
        stack.alignment = .top
        stack.spacing = AppTheme.Spacing.medium
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.layoutMarginsGuide.topAnchor, constant: AppTheme.Spacing.small),
            stack.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: contentView.layoutMarginsGuide.bottomAnchor, constant: -AppTheme.Spacing.small),
        ])
    }
}
