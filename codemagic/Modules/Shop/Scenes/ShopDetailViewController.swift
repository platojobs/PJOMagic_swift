import Combine
import Kingfisher
import UIKit

/// 商品详情：远程大图、价格、促销、描述与收藏操作。
final class ShopDetailViewController: UIViewController {
    // MARK: - Properties

    private let product: ShopProduct
    private let viewModel: ShopViewModel
    private var cancellables = Set<AnyCancellable>()

    private let heroImageView = UIImageView()
    private let imageStatusLabel = AppTheme.makeLabel(style: .footnote, color: AppTheme.Palette.promotion)

    private lazy var favoriteButton = UIBarButtonItem(
        image: AppTheme.symbolImage(SymbolName.favorite),
        style: .plain,
        target: self,
        action: #selector(toggleFavorite)
    )

    // MARK: - Init

    init(product: ShopProduct, viewModel: ShopViewModel) {
        self.product = product
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = product.name
        view.backgroundColor = AppTheme.Palette.background
        navigationItem.rightBarButtonItem = favoriteButton
        configureHierarchy()
        loadHeroImage()
        bindViewModel()
    }

    // MARK: - Configuration

    private func configureHierarchy() {
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        let contentStack = UIStackView()
        contentStack.axis = .vertical
        contentStack.spacing = AppTheme.Spacing.large
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        contentStack.addArrangedSubview(makeHeroCard())
        contentStack.addArrangedSubview(makeDetailCard())

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: AppTheme.Spacing.large),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -AppTheme.Spacing.xLarge),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: AppTheme.Spacing.large),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -AppTheme.Spacing.large),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -AppTheme.Spacing.large * 2),
        ])
    }

    private func makeHeroCard() -> UIView {
        let card = AppCardView()
        heroImageView.translatesAutoresizingMaskIntoConstraints = false
        heroImageView.contentMode = .scaleAspectFill
        heroImageView.clipsToBounds = true
        heroImageView.layer.cornerRadius = AppTheme.CornerRadius.control
        heroImageView.backgroundColor = AppTheme.Palette.fill
        heroImageView.kf.indicatorType = .activity

        imageStatusLabel.isHidden = true
        imageStatusLabel.text = "图片加载失败，已显示占位图。"

        let stack = UIStackView(arrangedSubviews: [heroImageView, imageStatusLabel])
        stack.axis = .vertical
        stack.spacing = AppTheme.Spacing.small
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            heroImageView.heightAnchor.constraint(equalToConstant: AppTheme.Metrics.detailImageHeight),

            stack.topAnchor.constraint(equalTo: card.contentView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: card.contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: card.contentView.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: card.contentView.bottomAnchor),
        ])
        return card
    }

    private func makeDetailCard() -> UIView {
        let card = AppCardView()

        let nameLabel = AppTheme.makeLabel(style: .title2, color: AppTheme.Palette.primaryText)
        nameLabel.text = product.name

        let summaryLabel = AppTheme.makeLabel(style: .body, color: AppTheme.Palette.secondaryText)
        summaryLabel.text = product.summary

        let priceLabel = AppTheme.makeLabel(style: .title3, color: AppTheme.Palette.highlight)
        priceLabel.text = PriceFormatter.cny(cents: product.priceCents)

        let priceRow = UIStackView(arrangedSubviews: [priceLabel])
        priceRow.axis = .horizontal
        priceRow.alignment = .firstBaseline
        priceRow.spacing = AppTheme.Spacing.small
        if let originalPriceCents = product.originalPriceCents {
            let originalLabel = AppTheme.makeLabel(style: .footnote, color: AppTheme.Palette.tertiaryText)
            originalLabel.attributedText = NSAttributedString(
                string: PriceFormatter.cny(cents: originalPriceCents),
                attributes: [.strikethroughStyle: NSUnderlineStyle.single.rawValue]
            )
            priceRow.addArrangedSubview(originalLabel)
        }

        let stack = UIStackView(arrangedSubviews: [nameLabel, summaryLabel])
        stack.axis = .vertical
        stack.spacing = AppTheme.Spacing.small

        if let promotionLabelText = product.promotionLabel {
            let promotionImage = UIImageView(image: AppTheme.symbolImage(SymbolName.promotion, textStyle: .caption1))
            promotionImage.tintColor = AppTheme.Palette.promotion
            promotionImage.contentMode = .scaleAspectFit
            let promotionLabel = AppTheme.makeLabel(style: .caption1, color: AppTheme.Palette.promotion)
            promotionLabel.text = promotionLabelText
            let promotionRow = UIStackView(arrangedSubviews: [promotionImage, promotionLabel])
            promotionRow.axis = .horizontal
            promotionRow.spacing = AppTheme.Spacing.xSmall
            stack.addArrangedSubview(promotionRow)
        }

        stack.addArrangedSubview(priceRow)

        let descriptionTitle = AppTheme.makeLabel(style: .headline, color: AppTheme.Palette.primaryText)
        descriptionTitle.text = "商品介绍"
        let descriptionLabel = AppTheme.makeLabel(style: .body, color: AppTheme.Palette.secondaryText)
        descriptionLabel.text = product.description
        stack.addArrangedSubview(descriptionTitle)
        stack.addArrangedSubview(descriptionLabel)

        stack.translatesAutoresizingMaskIntoConstraints = false
        card.contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.contentView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: card.contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: card.contentView.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: card.contentView.bottomAnchor),
        ])
        return card
    }

    private func loadHeroImage() {
        let placeholder = AppTheme.symbolImage(SymbolName.imagePlaceholder, textStyle: .largeTitle)
        heroImageView.image = placeholder

        guard let url = product.imageURL else {
            imageStatusLabel.isHidden = false
            return
        }

        heroImageView.kf.setImage(
            with: url,
            placeholder: placeholder,
            options: [.transition(.fade(0.2)), .cacheOriginalImage]
        ) { [weak self] result in
            guard let self else { return }
            if case .failure = result {
                self.heroImageView.image = placeholder
                self.imageStatusLabel.isHidden = false
            }
        }
    }

    private func bindViewModel() {
        viewModel.$favoriteIDs
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateFavoriteButton()
            }
            .store(in: &cancellables)
        updateFavoriteButton()
    }

    private func updateFavoriteButton() {
        let isFavorite = viewModel.isFavorite(product)
        favoriteButton.image = AppTheme.symbolImage(isFavorite ? SymbolName.favoriteFilled : SymbolName.favorite)
        favoriteButton.accessibilityLabel = isFavorite ? "取消收藏商品" : "收藏商品"
        favoriteButton.tintColor = isFavorite ? AppTheme.Palette.favorite : nil
    }

    // MARK: - Actions

    @objc private func toggleFavorite() {
        viewModel.toggleFavorite(product)
    }
}
