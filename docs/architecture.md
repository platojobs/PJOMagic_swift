# CodeMagic iOS 工程说明

五大模块的可交付工程基线。本文说明模块划分、依赖规则、持久化、SPM 依赖、扩展方式与 iOS 15 兼容边界。

- 最低部署版本：**iOS 15.0**
- 架构：**UIKit 为主干，SwiftUI 仅作叶子视图**
- 布局：**纯代码，无 Storyboard / XIB**
- 图标：**全部 SF Symbols，不引入图片资源**
- 第三方依赖：**Kingfisher 8.15.0（精确锁定）**

## 1. 目录结构

```
codemagic/
├── App/
│   ├── AppDelegate.swift          # UIKit 应用入口
│   ├── SceneDelegate.swift        # 创建 UIWindow 与根 Tab
│   ├── AppEnvironment.swift       # 组合根：装配 Store / Service / 账号
│   └── AppTabBarController.swift  # Tab 装配层：5 个 UINavigationController
├── Core/
│   ├── Models/Item.swift          # 首页动态模型
│   ├── Formatting/PriceFormatter.swift
│   └── Storage/
│       ├── AppStorageLocation.swift
│       ├── JSONFileStore.swift    # 通用 JSON 文件存储（原子写 + 损坏备份）
│       ├── ItemStoring.swift / JSONItemStore.swift
│       ├── FavoriteStoring.swift
│       └── InMemoryItemStore.swift
├── DesignSystem/
│   ├── AppTheme.swift             # 语义色 / 间距 / 字号 / 圆角 / 按钮 / 卡片
│   ├── AppCardView.swift
│   ├── EmptyStateView.swift
│   └── SymbolName.swift           # 全部 SF Symbols 名称集中定义
├── Modules/
│   ├── Home/    { Models, Scenes, Services, ViewModels, Views }
│   ├── Smart/   { Models, Scenes, Services, ViewModels, Views }
│   ├── Product/ { Models, Scenes, Services, ViewModels, Views }
│   ├── Shop/    { Models, Scenes, Services, ViewModels, Views }
│   └── Profile/ { Models, Scenes, Services, ViewModels, Views }
└── Resources/                     # Assets.xcassets / Info.plist
codemagicTests/                    # 单元测试 target（34 个测试）
```

每个模块内部固定四层：

| 目录 | 职责 |
| --- | --- |
| `Models` | 纯数据模型（`Codable` / `Equatable`），不依赖 UIKit |
| `Services` | 协议 + Mock 实现；数据来源（JSON、内存、未来网络）都在这里替换 |
| `ViewModels` | 状态与业务逻辑，`@Published` 发布变更，依赖协议注入 |
| `Views` | 纯展示组件（Cell / SwiftUI 叶子视图），不持有业务状态 |
| `Scenes` | 页面级 `UIViewController`，负责导航、列表骨架、搜索、弹窗 |

## 2. 模块职责

| 模块 | 页面 | 职责与闭环 |
| --- | --- | --- |
| 首页 Home | `HomeViewController`、`RecentActivityListViewController`、`ActivityDetailViewController` | 设备/规则/促销/动态汇总卡片、场景快捷入口、最近动态；执行场景写入动态并落盘；可进入完整动态列表并新增/删除。 |
| 智能 Smart | `SmartViewController`、`RuleDetailViewController` | “当…则…”规则列表，启停、新建、删除、详情；规则写入 `rules.json`，重启后保留。 |
| 产品 Product | `ProductCatalogViewController`、`ProductDetailViewController` | 品类分段浏览、搜索、价格/名称排序、收藏；详情展示卖点与参数，收藏写入 `favorites.json`。 |
| 商城 Shop | `ShopListViewController`、`ShopDetailViewController` | 商品列表与详情、价格/原价/促销标签、促销筛选、搜索、排序、收藏；远程图走 Kingfisher，失败显示占位与提示。 |
| 我的 Profile | `ProfileViewController`、`AboutViewController` | 账号信息、通知/触感/仅 Wi‑Fi 加载图片开关、关于页；设置写入 `settings.json` 并在下次启动恢复。 |

共享层：`Core`（模型、存储、格式化）、`DesignSystem`（主题、卡片、空状态、符号名）、`App`（生命周期与组合根）。

## 3. 依赖规则

1. 模块只能依赖 `Core`、`DesignSystem`，**禁止跨模块 import 或直接引用对方 ViewController**。
2. 跨模块状态通过共享存储/协议在 `AppEnvironment` 汇总。例如首页的“启用规则数 / 促销数 / 通知开关”由 `MockHomeService` 注入的闭包读取 `AutomationRuleStoring`、`SettingsStoring`、`ShopServicing`，而不是访问 Smart/Shop 的页面对象。
3. `AppTabBarController` 是唯一允许同时持有五个模块入口的地方，属于装配层，不是业务层。
4. 页面之间（模块内）通过 push 传具体 VC；跨模块跳转（如首页“查看智能规则”）通过注入闭包修改 `selectedIndex`，由装配层执行。

## 4. 导航与装配

- `SceneDelegate` 纯代码创建 `UIWindow`，根控制器为 `AppTabBarController(environment: AppEnvironment.live())`。
- 五个 Tab 均为 `UINavigationController`，标题与图标在 `AppTabBarController` 中集中配置：

| Tab | 标题 | SF Symbol |
| --- | --- | --- |
| 0 | 首页 | `house` / `house.fill` |
| 1 | 智能 | `bolt` |
| 2 | 产品 | `square.grid.2x2` |
| 3 | 商城 | `cart` / `cart.fill` |
| 4 | 我的 | `person.crop.circle` |

- `prefersLargeTitles = true`，`tabBar.tintColor = AppTheme.Palette.accent`。

## 5. 设计系统

`AppTheme` 集中管理，业务代码不出现魔法数字与硬编码颜色：

- `Palette`：`background` / `cardBackground` / `primaryText` / `secondaryText` / `tertiaryText` / `accent` / `separator` / `success` / `highlight` / `promotion` / `favorite` / `fill`，全部为语义色，自动适配深色模式。
- `Spacing`：`xSmall 4` / `small 8` / `medium 12` / `large 16` / `xLarge 24`。
- `Metrics`：行高、头像、缩略图、详情图高度、角标高度、内容边距。
- `CornerRadius`：卡片 16 / 控件 10 / 角标 11。
- `Typography`：标题/正文/辅助文字均基于 `UIFont.TextStyle`，配合 `adjustsFontForContentSizeCategory` 支持 Dynamic Type。
- 统一组件：`makePrimaryButton`、`makePillButton`、`makeBadgeLabel`、`styleAsCard`、`symbolImage`。
- 图标名统一放 `SymbolName`，页面不写裸字符串。

## 6. 数据层与持久化

### 协议

| 协议 | 用途 | Mock / 本地实现 |
| --- | --- | --- |
| `ItemStoring` | 首页动态 | `JSONItemStore`（`items.json`）、`InMemoryItemStore` |
| `AutomationRuleStoring` | 智能规则 | `JSONAutomationRuleStore`（`rules.json`）、`InMemoryAutomationRuleStore` |
| `SettingsStoring` | 设置项 | `JSONSettingsStore`（`settings.json`）、`InMemorySettingsStore` |
| `FavoriteStoring` | 产品/商品收藏 | `JSONFavoriteStore`（`favorites.json`） |
| `ProductCatalogServicing` | 产品目录 | `MockProductCatalogService` |
| `ShopServicing` | 商品列表 | `MockShopService`（含促销数） |
| `AccountProviding` | 账号信息 | `MockAccountProvider` |
| `HomeServicing` | 首页汇总 | `MockHomeService` |

### 通用存储

`JSONFileStore<Value: Codable>` 是唯一文件读写实现，`ItemStoring` 等门面复用同一套策略：

- 目录：`Application Support/com.platojobs.codemagic/`，路径可注入，测试使用临时目录。
- 写入：`JSONEncoder`（prettyPrinted + sortedKeys）+ `Data.write(options: .atomic)`。
- 文件不存在：视为首次启动，返回 `nil`（门面降级为空数组/默认设置）。
- 损坏文件：重命名为 `<name>-corrupt-<时间戳>.json` 并抛 `ItemStoreError.corrupted`；调用方降级，数据可人工恢复。

## 7. 第三方依赖（SPM）

| 库 | 版本 | 用途 | 为什么必须 |
| --- | --- | --- | --- |
| Kingfisher | **8.15.0（exactVersion）** | 商城远程商品图的下载、内存/磁盘缓存、取消与占位 | 列表滚动需要缓存与请求取消；自研等价能力成本远高于引入成熟库。`Package.swift` 声明 `platforms: [.iOS(.v15)]`。 |

- 接入方式：Xcode 原生 SPM，`project.pbxproj` 中 `XCRemoteSwiftPackageReference`（exactVersion 8.15.0）与 `XCSwiftPackageProductDependency` 链接到 App target。
- 解析结果：`codemagic.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`，revision `80e7d020ea0a76b65431ebba839046cea2e7ea8e`，version `8.15.0`，该文件已纳入版本管理。
- 未引入 SnapKit：纯代码 Auto Layout（`translatesAutoresizingMaskIntoConstraints = false` + `NSLayoutConstraint.activate`）已足够，避免为“用了 SPM”增加依赖。
- 未引入 SDWebImage：Kingfisher 为纯 Swift、与工程语言一致，API 更贴合 `UIImageView` 场景。

## 8. 如何新增一个模块

1. 新建 `Modules/<Name>/{Models,Services,ViewModels,Views,Scenes}`。
2. 在 `Models` 定义领域模型；在 `Services` 定义协议与 Mock（返回 `Result` 或直接数据，按是否需要错误分支决定）。
3. 在 `ViewModels` 通过构造函数注入协议，使用 `@Published` 暴露状态；不要直接依赖 `FileManager` 或网络单例。
4. 在 `Scenes` 实现页面：布局只用 `AppTheme`，图标只用 `SymbolName`，列表使用 `UITableView(.insetGrouped)`，SwiftUI 仅用于行视图。
5. 新图标先查系统 `CoreGlyphs.bundle/Contents/Resources/name_availability.plist`，年份不晚于 2021（iOS 15）才写入 `SymbolName`。
6. 在 `AppEnvironment` 增加依赖字段与默认 Mock；在 `AppTabBarController` 增加第 N 个 `UINavigationController`（标题 + 图标）。
7. 在 `codemagicTests` 补关键业务测试（持久化、筛选/排序、错误降级），运行下方测试命令。
8. 更新本文档的目录、模块职责与测试清单。

## 9. 把 Mock 替换成真实 API

保持协议不变，替换实现并在组合根改一行注入即可：

1. 在 `Core/Networking` 新建 `URLSession` 客户端（session 可注入，配置 `timeoutIntervalForRequest`），DTO 与领域模型分离，在 Service 内做映射。
2. 产品：实现新的 `ProductCatalogServicing`（如 `RemoteProductCatalogService`），`fetchProducts(completion:)` 返回 `Result<[Product], Error>`；页面与 ViewModel 无需改动。
3. 商城同理替换 `ShopServicing`；图片 URL 已经是远程地址，缓存继续由 Kingfisher 负责，无需改 UI。
4. 账号：替换 `AccountProviding`；首页：替换 `HomeServicing`，可把闭包汇总换成真实接口返回的汇总 DTO。
5. 在 `AppEnvironment.live()` 里把 `MockProductCatalogService()` 等换成真实实现；测试仍注入 Mock/内存实现，不访问网络与真实沙盒。
6. 网络错误在 Service 层转换为可展示文案；ViewModel 已有 `errorMessage` / 空列表降级路径。

## 10. iOS 15 兼容注意事项

- 禁用：`NavigationStack`、`NavigationSplitView`、`#Preview`、`ContentUnavailableView`、`UIHostingConfiguration`、`ToolbarItemPlacement.topBarTrailing/topBarLeading`、`.searchable`、`.presentationDetents`、`symbolEffect`。
- 替代：导航用 `UINavigationController`；预览用 `PreviewProvider`；空状态用 `EmptyStateView`；搜索用 `UISearchController`；新增用 `UIAlertController`；菜单用 `UIMenu` + `UIBarButtonItem(image:menu:)`。
- 启动屏：`Info.plist` 的 `UILaunchScreen` 空字典，无 LaunchScreen storyboard。
- `CLANG_WARN_UNGUARDED_AVAILABILITY = YES_AGGRESSIVE`：误用高版本 API 会在构建阶段暴露。
- 图标可用性证据（`name_availability.plist` 实际查询结果）：

| 符号 | 年份 | 符号 | 年份 |
| --- | --- | --- | --- |
| `house` / `house.fill` | 2019 | `bolt` / `bolt.fill` | 2019 |
| `square.grid.2x2` | 2019 | `cart` / `cart.fill` | 2019 |
| `person.crop.circle` | 2019 | `plus` / `trash` | 2019 |
| `tray` / `magnifyingglass` | 2019 | `chevron.right` | 2019 |
| `xmark.circle.fill` | 2019 | `arrow.clockwise` | 2019 |
| `arrow.up.arrow.down` | 2019 | `line.3.horizontal.decrease.circle` | **2021（iOS 15）** |
| `moon` / `lock` / `sun.max` | 2019 | `wifi` / `clock` | 2019 |
| `play.fill` | 2019 | `checkmark.circle(.fill)` | 2019 |
| `heart` / `heart.fill` | 2019 | `photo` / `tag` | 2019 |
| `bell` / `slider.horizontal.3` | 2019 | `hand.tap` | **2020（iOS 14）** |
| `info.circle` | 2019 | `app.badge` | 2019 |
| `person.crop.circle.fill` | 2019 | | |

- 全部符号年份 ≤ 2021，无 iOS 16+ 新符号。

## 11. 测试

共 **34 个** 单元测试，全部真实执行：

| 测试文件 | 数量 | 覆盖 |
| --- | --- | --- |
| `codemagicTests.swift` | 10 | 动态列表增删改、重复标题顺序、存储往返、空目录、损坏备份与降级、删除后持久化 |
| `HomeAndSmartTests.swift` | 8 | 场景执行落盘、最近 3 条、汇总刷新；规则首启种子、启停持久化、新增跨 VM 保留、损坏备份、删除持久化 |
| `CatalogAndShopTests.swift` | 11 | 产品分类/搜索/价格排序/收藏持久化/服务失败降级；商城促销筛选/搜索/价格降序/收藏/错误降级/金额格式化 |
| `ProfileAndCompositionTests.swift` | 5 | 设置默认值、跨 VM 持久化、损坏降级；5 个 Tab 装配、根视图真实类型、逐个 `selectedIndex` 切换 |

测试不依赖真实沙盒与网络：文件测试用临时目录，服务测试用 Mock/内存实现。

## 12. 构建、测试、运行

```bash
# 构建
xcodebuild -project codemagic.xcodeproj -scheme codemagic \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=NO build

# 测试
xcodebuild test -project codemagic.xcodeproj -scheme codemagic \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath .build/DerivedData \
  -resultBundlePath .build/TestResults.xcresult CODE_SIGNING_ALLOWED=NO

# 安装并启动
xcrun simctl boot "iPhone 17"
xcrun simctl install booted .build/DerivedData/Build/Products/Debug-iphonesimulator/codemagic.app
xcrun simctl launch booted com.platojobs.codemagic
```

## 13. 已知限制

- 本机仅安装 iOS 27.2 模拟器 runtime，无法启动 iOS 15 模拟器做低版本回归；部署目标已锁定 15.0，构建期 availability 检查通过。
- 未配置签名 Team，未做真机验证。
- `AppIcon.appiconset` 只有占位条目，未提供正式图片。
- 真实 API、账号登录与推送尚未接入，仍使用 Mock 服务。
- 未推送远端、未打 tag（等待单独确认）。
