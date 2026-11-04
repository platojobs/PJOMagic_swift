import Kingfisher
import UIKit

/// 商品行：远程图片（Kingfisher 内存/磁盘缓存）+ 名称、促销标签、价格与收藏状态。
final class ShopProductCell: UITableViewCell {
    static let reuseIdentifier = "ShopProductCell"

    // MARK: - Subviews

    private let thumbnailView = UIImageView()
    private let nameLabel = AppTheme.makeLabel(style: .headline, color: AppTheme.Palette.primaryText)
    private let summaryLabel = AppTheme.makeLabel(style: .subheadline, color: AppTheme.Palette.secondaryText)
    private let priceLabel = AppTheme.makeLabel(style: .headline, color: AppTheme.Palette.highlight)
    private let originalPriceLabel = AppTheme.makeLabel(style: .caption1, color: AppTheme.Palette.tertiaryText)
    private let promotionImageView = UIImageView()
    private let promotionLabel = AppTheme.makeLabel(style: .caption1, color: AppTheme.Palette.promotion)
    private let favoriteImageView = UIImageView()
    private let imageStatusLabel = AppTheme.makeLabel(style: .caption2, color: AppTheme.Palette.promotion)

    private var currentProductID: String?

    // MARK: - Init

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        accessoryType = .disclosureIndicator
        configureHierarchy()
        prepareThumbnail()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        thumbnailView.kf.cancelDownloadTask()
        imageStatusLabel.isHidden = true
        currentProductID = nil
    }

    // MARK: - Configuration

    func configure(with product: ShopProduct, isFavorite: Bool) {
        currentProductID = product.id
        nameLabel.text = product.name
        summaryLabel.text = product.summary
        priceLabel.text = PriceFormatter.cny(cents: product.priceCents)

        if let originalPriceCents = product.originalPriceCents {
            originalPriceLabel.attributedText = NSAttributedString(
                string: PriceFormatter.cny(cents: originalPriceCents),
                attributes: [.strikethroughStyle: NSUnderlineStyle.single.rawValue]
            )
            originalPriceLabel.isHidden = false
        } else {
            originalPriceLabel.isHidden = true
        }

        let hasPromotion = product.promotionLabel != nil
        promotionImageView.isHidden = !hasPromotion
        promotionLabel.isHidden = !hasPromotion
        promotionLabel.text = product.promotionLabel

        favoriteImageView.image = AppTheme.symbolImage(
            isFavorite ? SymbolName.favoriteFilled : SymbolName.favorite,
            textStyle: .footnote
        )
        favoriteImageView.tintColor = isFavorite ? AppTheme.Palette.favorite : AppTheme.Palette.tertiaryText

        loadImage(for: product)
    }

    // MARK: - Image Loading

    private func prepareThumbnail() {
        thumbnailView.contentMode = .scaleAspectFill
        thumbnailView.clipsToBounds = true
        thumbnailView.layer.cornerRadius = AppTheme.CornerRadius.control
        thumbnailView.backgroundColor = AppTheme.Palette.fill
        thumbnailView.kf.indicatorType = .activity
    }

    private func loadImage(for product: ShopProduct) {
        imageStatusLabel.isHidden = true
        let placeholder = AppTheme.symbolImage(SymbolName.imagePlaceholder, textStyle: .largeTitle)
        thumbnailView.image = placeholder

        guard let url = product.imageURL else {
            imageStatusLabel.isHidden = false
            imageStatusLabel.text = "图片地址无效"
            return
        }

        thumbnailView.kf.setImage(
            with: url,
            placeholder: placeholder,
            options: [.transition(.fade(0.2)), .cacheOriginalImage]
        ) { [weak self] result in
            guard let self, self.currentProductID == product.id else { return }
            if case .failure = result {
                self.thumbnailView.image = placeholder
                self.imageStatusLabel.isHidden = false
                self.imageStatusLabel.text = "图片加载失败"
            }
        }
    }

    // MARK: - Hierarchy

    private func configureHierarchy() {
        thumbnailView.translatesAutoresizingMaskIntoConstraints = false
        thumbnailView.setContentHuggingPriority(.required, for: .horizontal)

        nameLabel.numberOfLines = 1
        summaryLabel.numberOfLines = 2

        promotionImageView.image = AppTheme.symbolImage(SymbolName.promotion, textStyle: .caption1)
        promotionImageView.tintColor = AppTheme.Palette.promotion
        promotionImageView.contentMode = .scaleAspectFit
        promotionImageView.setContentHuggingPriority(.required, for: .horizontal)

        favoriteImageView.contentMode = .scaleAspectFit
        favoriteImageView.setContentHuggingPriority(.required, for: .horizontal)

        let promotionRow = UIStackView(arrangedSubviews: [promotionImageView, promotionLabel])
        promotionRow.axis = .horizontal
        promotionRow.spacing = AppTheme.Spacing.xSmall

        let priceRow = UIStackView(arrangedSubviews: [priceLabel, originalPriceLabel])
        priceRow.axis = .horizontal
        priceRow.alignment = .firstBaseline
        priceRow.spacing = AppTheme.Spacing.small

        let titleRow = UIStackView(arrangedSubviews: [nameLabel, favoriteImageView])
        titleRow.axis = .horizontal
        titleRow.alignment = .center
        titleRow.spacing = AppTheme.Spacing.small

        let detailStack = UIStackView(arrangedSubviews: [titleRow, summaryLabel, promotionRow, priceRow, imageStatusLabel])
        detailStack.axis = .vertical
        detailStack.spacing = AppTheme.Spacing.xSmall

        let stack = UIStackView(arrangedSubviews: [thumbnailView, detailStack])
        stack.axis = .horizontal
        stack.alignment = .top
        stack.spacing = AppTheme.Spacing.medium
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            thumbnailView.widthAnchor.constraint(equalToConstant: AppTheme.Metrics.thumbnailSize),
            thumbnailView.heightAnchor.constraint(equalToConstant: AppTheme.Metrics.thumbnailSize),

            stack.topAnchor.constraint(equalTo: contentView.layoutMarginsGuide.topAnchor, constant: AppTheme.Spacing.small),
            stack.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: contentView.layoutMarginsGuide.bottomAnchor, constant: -AppTheme.Spacing.small),
        ])
    }
}
