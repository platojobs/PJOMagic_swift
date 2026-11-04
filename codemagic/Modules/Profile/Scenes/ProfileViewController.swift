import Combine
import UIKit

/// 我的：账号信息、持久化设置项与关于页入口。
final class ProfileViewController: UIViewController {
    // MARK: - Properties

    private let viewModel: ProfileViewModel
    private var cancellables = Set<AnyCancellable>()

    private enum Section: Int, CaseIterable {
        case account
        case settings
        case about
    }

    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = AppTheme.Metrics.estimatedRowHeight
        tableView.register(ProfileHeaderCell.self, forCellReuseIdentifier: ProfileHeaderCell.reuseIdentifier)
        tableView.register(SettingsSwitchCell.self, forCellReuseIdentifier: SettingsSwitchCell.reuseIdentifier)
        return tableView
    }()

    // MARK: - Init

    init(viewModel: ProfileViewModel) {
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
        title = "我的"
        view.backgroundColor = AppTheme.Palette.background
        configureHierarchy()
        bindViewModel()
    }

    // MARK: - Configuration

    private func configureHierarchy() {
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func bindViewModel() {
        viewModel.$settings
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.tableView.reloadData()
            }
            .store(in: &cancellables)
    }
}

// MARK: - UITableViewDataSource

extension ProfileViewController: UITableViewDataSource {
    func numberOfSections(in tableView: UITableView) -> Int {
        Section.allCases.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guard let section = Section(rawValue: section) else { return 0 }
        switch section {
        case .account: return 1
        case .settings: return 3
        case .about: return 1
        }
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        guard let section = Section(rawValue: section) else { return nil }
        switch section {
        case .account: return nil
        case .settings: return "设置"
        case .about: return "关于"
        }
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        guard let section = Section(rawValue: section), section == .settings else { return nil }
        return "设置项保存在本地 JSON 文件，重启应用后仍然生效。"
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let section = Section(rawValue: indexPath.section) else { return UITableViewCell() }

        switch section {
        case .account:
            guard let cell = tableView.dequeueReusableCell(
                withIdentifier: ProfileHeaderCell.reuseIdentifier,
                for: indexPath
            ) as? ProfileHeaderCell else {
                return UITableViewCell()
            }
            cell.configure(with: viewModel.profile)
            return cell

        case .settings:
            guard let cell = tableView.dequeueReusableCell(
                withIdentifier: SettingsSwitchCell.reuseIdentifier,
                for: indexPath
            ) as? SettingsSwitchCell else {
                return UITableViewCell()
            }
            let settings = viewModel.settings
            switch indexPath.row {
            case 0:
                cell.configure(
                    symbolName: SymbolName.notifications,
                    title: "通知提醒",
                    subtitle: "设备告警与自动化执行结果",
                    isOn: settings.notificationsEnabled
                ) { [weak self] isOn in
                    self?.viewModel.setNotificationsEnabled(isOn)
                }
            case 1:
                cell.configure(
                    symbolName: SymbolName.haptics,
                    title: "触感反馈",
                    subtitle: "操作开关与场景时轻触反馈",
                    isOn: settings.hapticsEnabled
                ) { [weak self] isOn in
                    self?.viewModel.setHapticsEnabled(isOn)
                }
            default:
                cell.configure(
                    symbolName: SymbolName.network,
                    title: "仅 Wi-Fi 加载图片",
                    subtitle: "商城图片在移动网络下使用占位图",
                    isOn: settings.wifiOnlyImages
                ) { [weak self] isOn in
                    self?.viewModel.setWifiOnlyImages(isOn)
                }
            }
            return cell

        case .about:
            let cell = tableView.dequeueReusableCell(withIdentifier: "AboutCell")
                ?? UITableViewCell(style: .default, reuseIdentifier: "AboutCell")
            cell.textLabel?.text = "关于 CodeMagic"
            cell.textLabel?.font = AppTheme.Typography.font(.body)
            cell.imageView?.image = AppTheme.symbolImage(SymbolName.about)
            cell.imageView?.tintColor = AppTheme.Palette.accent
            cell.accessoryType = .disclosureIndicator
            return cell
        }
    }
}

// MARK: - UITableViewDelegate

extension ProfileViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard Section(rawValue: indexPath.section) == .about else { return }
        navigationController?.pushViewController(AboutViewController(), animated: true)
    }
}
