import Combine
import UIKit

/// 产品详情：卖点、参数与收藏操作。收藏会立即写入本地存储。
final class ProductDetailViewController: UIViewController {
    // MARK: - Properties

    private let product: Product
    private let viewModel: ProductCatalogViewModel
    private var cancellables = Set<AnyCancellable>()

    private lazy var favoriteButton = UIBarButtonItem(
        image: AppTheme.symbolImage(SymbolName.favorite),
        style: .plain,
        target: self,
        action: #selector(toggleFavorite)
    )

    // MARK: - Init

    init(product: Product, viewModel: ProductCatalogViewModel) {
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

        contentStack.addArrangedSubview(makeHeaderCard())
        contentStack.addArrangedSubview(makeHighlightsCard())
        contentStack.addArrangedSubview(makeSpecsCard())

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

    private func makeHeaderCard() -> UIView {
        let card = AppCardView()
        let categoryLabel = AppTheme.makeLabel(style: .caption1, color: AppTheme.Palette.secondaryText)
        categoryLabel.text = product.category.displayName

        let nameLabel = AppTheme.makeLabel(style: .title2, color: AppTheme.Palette.primaryText)
        nameLabel.text = product.name

        let taglineLabel = AppTheme.makeLabel(style: .body, color: AppTheme.Palette.secondaryText)
        taglineLabel.text = product.tagline

        let priceLabel = AppTheme.makeLabel(style: .title3, color: AppTheme.Palette.highlight)
        priceLabel.text = PriceFormatter.cny(cents: product.priceCents)

        let stack = UIStackView(arrangedSubviews: [categoryLabel, nameLabel, taglineLabel, priceLabel])
        stack.axis = .vertical
        stack.spacing = AppTheme.Spacing.small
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

    private func makeHighlightsCard() -> UIView {
        let card = AppCardView()
        let titleLabel = AppTheme.makeLabel(style: .headline, color: AppTheme.Palette.primaryText)
        titleLabel.text = "核心卖点"

        let stack = UIStackView(arrangedSubviews: [titleLabel])
        stack.axis = .vertical
        stack.spacing = AppTheme.Spacing.small
        product.highlights.forEach { highlight in
            stack.addArrangedSubview(makeBulletRow(text: highlight))
        }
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

    private func makeSpecsCard() -> UIView {
        let card = AppCardView()
        let titleLabel = AppTheme.makeLabel(style: .headline, color: AppTheme.Palette.primaryText)
        titleLabel.text = "参数"

        let stack = UIStackView(arrangedSubviews: [titleLabel])
        stack.axis = .vertical
        stack.spacing = AppTheme.Spacing.small
        product.specs.forEach { spec in
            let keyLabel = AppTheme.makeLabel(style: .subheadline, color: AppTheme.Palette.secondaryText)
            keyLabel.text = spec.key
            let valueLabel = AppTheme.makeLabel(style: .subheadline, color: AppTheme.Palette.primaryText)
            valueLabel.text = spec.value
            valueLabel.textAlignment = .right

            let row = UIStackView(arrangedSubviews: [keyLabel, valueLabel])
            row.axis = .horizontal
            row.distribution = .fill
            row.spacing = AppTheme.Spacing.medium
            stack.addArrangedSubview(row)
        }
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

    private func makeBulletRow(text: String) -> UIView {
        let imageView = UIImageView(image: AppTheme.symbolImage(SymbolName.checkmarkFilled, textStyle: .subheadline))
        imageView.tintColor = AppTheme.Palette.success
        imageView.contentMode = .scaleAspectFit
        imageView.setContentHuggingPriority(.required, for: .horizontal)

        let label = AppTheme.makeLabel(style: .subheadline, color: AppTheme.Palette.primaryText)
        label.text = text

        let row = UIStackView(arrangedSubviews: [imageView, label])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = AppTheme.Spacing.small
        return row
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
        favoriteButton.accessibilityLabel = isFavorite ? "取消收藏" : "收藏产品"
        favoriteButton.tintColor = isFavorite ? AppTheme.Palette.favorite : nil
    }

    // MARK: - Actions

    @objc private func toggleFavorite() {
        viewModel.toggleFavorite(product)
    }
}
