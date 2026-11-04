# codemagic

iOS 15+ 演示工程：UIKit 主干 + SwiftUI 叶子视图，纯代码无 Storyboard/XIB，五大模块（首页 / 智能 / 产品 / 商城 / 我的）。

## 环境

- Xcode 27.x（iOS 27.2 SDK）
- 最低部署版本：iOS 15.0
- 第三方依赖：Kingfisher 8.15.0（Xcode 原生 SPM，已锁定在 `Package.resolved`）

## 构建

```bash
xcodebuild -project codemagic.xcodeproj -scheme codemagic \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

## 测试

```bash
xcodebuild test -project codemagic.xcodeproj -scheme codemagic \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath .build/DerivedData \
  -resultBundlePath .build/TestResults.xcresult CODE_SIGNING_ALLOWED=NO
```

当前 34 个单元测试。

## 运行

```bash
xcrun simctl boot "iPhone 17"
xcrun simctl install booted .build/DerivedData/Build/Products/Debug-iphonesimulator/codemagic.app
xcrun simctl launch booted com.platojobs.codemagic
```

或直接用 Xcode 打开 `codemagic.xcodeproj`，选择 `codemagic` scheme 与任意 iPhone 模拟器运行。

## 结构

```
codemagic/
├── App/           # 生命周期、Tab 装配、组合根 AppEnvironment
├── Core/          # 模型、通用 JSON 存储、格式化
├── DesignSystem/  # AppTheme、卡片、空状态、SF Symbols 名称
├── Modules/       # Home / Smart / Product / Shop / Profile
└── Resources/
codemagicTests/    # 34 个单元测试
```

模块职责、依赖规则、SPM 说明、新增模块与 Mock → 真实 API 的替换方式见 [docs/architecture.md](docs/architecture.md)。
