# BLE 设备数据面板（codemagic · iOS）

纯 **Swift + UIKit（纯代码，无 Storyboard / XIB / SwiftUI）** 实现的蓝牙设备数据面板，与 Android 端 [`PKotlinApp`](https://github.com/platojobs/PKotlinApp) 共用五模块命名、数据结构与 RSSI 口径。无第三方 UI 库、无假数据、无交易 / 广告 / 支付。

- 行为口径：[docs/consistency.md](docs/consistency.md)
- 结构与分层：[docs/architecture.md](docs/architecture.md)
- 真机验收：[docs/acceptance.md](docs/acceptance.md)
- 故障排查：[docs/troubleshooting.md](docs/troubleshooting.md)
- 版本记录：[docs/releasenotes.md](docs/releasenotes.md)
- 真实 Postgres 联调：[docs/e2e-postgres.md](docs/e2e-postgres.md)

## 当前状态

| 项 | 结果 |
| --- | --- |
| 版本 | **v0.31.47**（`MARKETING_VERSION 0.31.47`，`CURRENT_PROJECT_VERSION 88`；本地已实现，未推送 / 打 tag） |
| 本版主题 | 首页支持下拉刷新：本地数据立即重读，今日读数强制绕过节流重新请求，远端返回后结束指示器 |
| 五模块 | 首页 / 智能 / 产品 / 市场 / 我的；设备管理并入首页，规则与场景集中在「智能」 |
| 核心能力 | BLE 扫描 / 连接 / 多特征读数采集、实况 GATT 服务发现、可读特征读取、可写特征十六进制写入与读写超时复位、服务端类型目录、1h–30d 图表、设备详情最近记录云端回填、首页今日读数（账号 / 家庭口径，可展开全部指标，可见时自动刷新并显示更新时间，支持下拉刷新）、家庭与房间、跨家庭设备迁移、解散家庭、设备基线同步、读数落库即时同步、前台 15 分钟周期同步、本机规则 / 场景备份与合并恢复、服务端场景动作（通知 / 日志 / 标记）、ownerUserId 归属与共享只读、真实解绑与同步、推送注册、标准 GATT 指标（湿度 / 气压 / 体重 / 体脂 / BMI）、设备详情最近记录分页与待同步标注、服务端场景最近执行时间、本地规则最近触发时间、同步待上传分解（设备 / 场景 / 读数）、告警中心未读、未读筛选与一键已读、首页未读提示、告警静音剩余时间与取消、中英双语与动态字体 |
| 单元测试 | **679 个用例，0 失败**（Xcode 27.2 / iPhone 18 Pro 模拟器，`** TEST SUCCEEDED **`；新增下拉刷新绕过节流与无接口结束用例） |
| e2e | **493 通过 / 0 跳过 / 0 失败**（沿用 v0.31.27 结果；本版只改首页刷新交互，未改网络契约与写路径，本地无 PJGoIoT / Postgres 故未重跑；上一轮为本地与 CI `PJGoIoT` v0.30.0，fixture；覆盖旧成员定向归属快照、新家庭归属、`updatedAt` / `serverSeq` 推进与 seq 严格单调，即前台周期拉取所走的同一条增量入口） |
| 模拟器构建 | `** BUILD SUCCEEDED **` |
| CI | 本版尚未推送，运行链接待推送后回填 |
| 真机 / 签名 | **未验证**：无真机、无 Apple 开发者账号；BLE、后台任务、APNs 需真机自测 |
| 上架 | **未上架**：材料已备，无 App Store Connect 上传与审核记录 |

> **CI 后端版本**：唯一 pin 在 [`scripts/pjgoiot-version`](scripts/pjgoiot-version)（当前 `v0.30.0`）。`.github/workflows/ios.yml` 里仍写 `ref: v0.25.0`，只作 bootstrap 检出——当前推送凭证缺 `workflow` scope，无法直接改 workflow；`scripts/e2e-contract.sh` 在 CI 读取版本文件，版本不一致时 `git fetch` + `checkout` 到 pin，仍不一致直接失败。`presence` / `lastSeenAt` 已是硬断言，响应缺字段会失败而不是 `[SKIP]`。本地后端与 pin 不一致只告警、不自动切换，避免破坏开发工作区。

## 界面截图

模拟器 + 本机后端 + seed 数据；同名文件在 `docs/screenshots/`，iPad 在 `docs/screenshots/ipad-13/`。

| 页面 | iPhone | 大字号 / 特殊态 |
| --- | --- | --- |
| 首页 | [home.png](docs/screenshots/home.png) · [今日读数](docs/screenshots/home-daily.png) · [全部指标](docs/screenshots/home-daily-expand.png) · [更新时间](docs/screenshots/home-daily-updated.png) · [下拉刷新](docs/screenshots/home-pull-refresh.png) · [未读告警](docs/screenshots/home-alerts-unread.png) · [底部](docs/screenshots/home-bottom.png) · [200%](docs/screenshots/home-200.png) | [AX](docs/screenshots/home-ax.png) · [AX 底部](docs/screenshots/home-ax-bottom.png) · [详情 · 最近记录分页](docs/screenshots/device-detail-recent-more.png) · [待同步标注](docs/screenshots/device-detail-recent-pending.png) · [详情 · 实况 GATT](docs/screenshots/device-detail-gatt.png) · [写入确认](docs/screenshots/device-detail-gatt-write.png) · [待解绑](docs/screenshots/device-unbind-pending.png) · [移入家庭](docs/screenshots/move-household.png) · [共享只读](docs/screenshots/shared-readonly.png) |
| 告警 | [未读与全部已读](docs/screenshots/alerts-unread.png) · [未读筛选](docs/screenshots/alerts-unread-filter.png) | — |
| 产品 | [products.png](docs/screenshots/products.png) · [标准 GATT 指标](docs/screenshots/products-standard-metrics.png)（离线缓存） | [详情](docs/screenshots/product-detail.png) |
| 市场 | [market.png](docs/screenshots/market.png) | — |
| 我的 | [profile.png](docs/screenshots/profile.png) | [待上传分解](docs/screenshots/profile-sync-pending-breakdown.png) · [告警静音](docs/screenshots/profile-alerts-muted.png) · [账号与数据](docs/screenshots/account-data.png) · [会话](docs/screenshots/sessions.png) |
| 智能 | [scenes.png](docs/screenshots/scenes.png) · [场景最近执行](docs/screenshots/smart-scene-last-run.png) · [规则最近触发](docs/screenshots/smart-rule-last-triggered.png) | [AX](docs/screenshots/scenes-ax.png) · [场景详情](docs/screenshots/scene-detail.png) · [场景编辑](docs/screenshots/scene-editor.png) · [规则编辑](docs/screenshots/rule-editor.png) |
| 房间 | [rooms.png](docs/screenshots/rooms.png) | [详情](docs/screenshots/room-detail.png) · [AX5](docs/screenshots/room-detail-ax5.png) · [iPad](docs/screenshots/room-detail-ipad.png) |
| 家庭 | [households.png](docs/screenshots/households.png) | [成员只读](docs/screenshots/households-list.png) · [解散家庭](docs/screenshots/dissolve-household.png) |
| 反馈 | [列表](docs/screenshots/feedback-list.png) | [详情](docs/screenshots/feedback-detail.png) |
| 布局回归 | [空态](docs/screenshots/ui-polish-home-empty-after.png) | [AX 前](docs/screenshots/ui-polish-home-ax-before.png) / [后](docs/screenshots/ui-polish-home-ax-after.png) |

截图由 `scripts/seed-demo-data.sh` 生成同源数据后拍摄；验证细节以单测 / e2e 为准，不再逐图说明。

## 五模块能力

### 首页

- `CBCentralManager` 真实扫描，展示名称 / 标识符 / RSSI；扫描会话写本地日志。
- 已保存设备卡片：备注名、连接状态、最近读数、信号条、最后出现时间；按房间分段，房间标题可展开 / 收起，「未分配」固定最后。
- 搜索别名 / 广播名 / 型号 / 标识符；排序最近出现 / 名称 / 信号 / 添加时间，默认最近出现并持久化。
- 今日读数：当前家庭 / 账号当天所有设备按 `(metric, unit)` 聚合，展示总条数、指标数与默认 3 项（条数降序）的均值 / 最新值；超过 3 项可在卡片内展开全部，不新增页面入口；空态或失败隐藏，成功后 60s / 失败 20s 节流，换家庭 / 跨天先清空旧汇总。首页可见时每 60s 自动刷新一次，回前台立即补刷；卡片底部显示「更新于 刚刚 / 相对时间」，失败保留同上下文上次成功时间。
- 卡片长按「详情 / 移入房间 / 移入家庭 / 编辑 / 删除」；点卡片进详情。删除走真实 `DELETE /my/devices/{platform}/{externalId}`：服务端 204 / 404 后才隐藏；离线或失败保留卡片并标「待解绑」，同步前自动重试，长按可手动重试。
- 设备基线：进入 / 切换家庭全量拉取 `GET /my/devices`；本地已存在的行保留 pending / 待解绑 / 待迁移归属，本地没有的远端设备按共享只读落地，服务端不再返回的共享占位本地清理。
- 共享只读：非本人设备禁止改别名 / 分组 / 房间 / 家庭归属 / 标记，界面标注「共享 · 只读」，本地拒绝且不产生 push，不会凭空造出个人记录。
- 家庭归属：在共享家庭内扫描保存会立即归入当前家庭；「移入家庭」可把设备迁移到其他家庭，目标家庭房间需重新分配。离线先落本机并进归属队列，403 / 404 等终态失败回滚本机归属并提示，不会静默消失。
- 今日告警摘要取当天真实触发条数；进入告警记录后，上次标记已读之后新增的告警显示圆点与「N 条未读」，可一键全部已读并持久化。下方快捷场景横向卡，点击执行并提示结果。
- 空态真实：无房间、房间内无设备、搜索无结果分别给主行动。

### 智能

- 本地规则：断开、RSSI 低于阈值、指标阈值；可绑定单台设备或全部设备，新增 / 编辑 / 启停 / 删除均持久化。编辑沿用原规则 id、创建时间与启停状态，目标设备已删除时保留原绑定而不是静默改成全部设备。
- 指标阈值：指标 + 比较符 + 阈值 + 连续 N 条（1–5，默认 1），判定接在读数落库之后；恢复只在确实发过通知后补一条。
- 推荐规则只按设备真实出现过的指标生成，不列出没有的指标。
- 阈值告警通知：首次命中请求授权，1 / 5 / 30 分钟节流（默认 5），点击通知进详情。
- 场景：服务端场景（离线 / RSSI / 指标 / 定时 + 通知 / 日志 / 标记，五字段 LWW）+ 仅本机手动场景（连接 / 断开 / 采集 / 静音 / 同步）。服务端场景卡片显示真实「最近执行」相对时间，从未执行不展示占位。
- 「标记设备」动作真实生效：本人设备写入 `markedAt` 并进入待同步，下一次 `POST /sync/push` 按字段级 LWW 上报；共享只读设备不写入、只记一条警告，标记内容同时保留在触发日志里。

### 产品 / 市场

- 型号库：厂商、型号、固件、GATT 服务与特征；数据来自 `GET /catalog/device-types` + `GET /device-types/{type}/catalog`。
- 目录有缓存先渲染再异步刷新；单个 catalog 失败降级为型号信息，全部失败给错误空状态 + 重试。
- 市场按真实厂商与兼容性筛选，可叠加、可一键清除；页脚明确不提供下单 / 订单 / 支付。

### 设备详情

- 云端记录优先展示 `deviceType` / `vendor` / `firmwareVersion` / `compatibility`，`null` 显示「型号未知 / —」，绝不出 `"null"`。
- 信号行：dBm、4 格档位、读数时间。本机连接后每 2 秒 `readRSSI` 刷新（与 Android 一致），断开 / 退出页面 / 进后台停表；未连接显示最近一次扫描值并标注来源；刷新失败保留上次值并标记；非法值（非负 / 读取失败且无历史值）走未知态，不显示 dBm 与满格。
- 数据区：1h / 24h / 7d / 30d 图表、桶点选、汇总、最近记录、离线标注；最近记录先展示 20 条，可加载更早（本地 7 天；本地为空时云端回填并沿游标续拉，只展示不写库）；CSV 导出 7 天内本地、更长走服务端分页。
- 房间归属先落本机再 `PATCH`，失败保留 pending；跨平台设备标注「来自 Android，本机不可连接」。

### 我的

- 蓝牙 / 通知权限自检与跳转系统设置；本地扫描日志。
- 同步状态、待同步条数、立即同步、匿名账号；401 显示「登录已失效」，确认后重登。
- 家庭管理：创建家庭、8 位一次性邀请码、成员移除 / 退出、房间排序；按角色裁剪入口。
- 账号与数据：迁移 / 接管、异步导出、两步删除令牌。
- 本机备份：规则与仅本机场景导出为 JSON（系统分享 / 存到文件），恢复按 id 合并、备份优先，保留本机独有条目；不触碰设备、读数与服务端场景，空数据时明确提示暂无可备份内容。
- 阈值告警设置、外观三态、版本与 `BASE_URL`。

## 构建与运行

要求 macOS + Xcode 16.4 或更新（本地验证 Xcode 27.2），iOS 15+。

```bash
# 模拟器构建
xcodebuild -project codemagic.xcodeproj \
  -scheme codemagic \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build/DerivedData \
  CODE_SIGNING_ALLOWED=NO build

# 单元测试（选择本机可用模拟器）
xcodebuild -project codemagic.xcodeproj \
  -scheme codemagic \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -derivedDataPath .build/DerivedData \
  CODE_SIGNING_ALLOWED=NO test

# 端到端契约联调（自动拉起本地 PJGoIoT，用完关闭）
./scripts/e2e-contract.sh
```

`BASE_URL` 由 xcconfig 注入 `Info.plist`，源码不写地址：Debug 指向 `http://127.0.0.1:8080`，Release 指向联调 mock（预计 2026-12-04 到期）。正式域名确定后只改 `Config/Release.xcconfig`。

e2e 默认端口 8080，被占用回退 18080，也可 `E2E_PORT=18080`；后端目录默认 `../PJGoIoT`，可用 `PJGOIOT_DIR` 覆盖。真实 Postgres 联调见 [docs/e2e-postgres.md](docs/e2e-postgres.md)。

## 权限

- `Info.plist` 声明 `NSBluetoothAlwaysUsageDescription` / `NSBluetoothPeripheralUsageDescription`；首次真实使用 `CBCentralManager` 时触发系统授权，不额外弹自定义框。
- 「我的」展示授权 / 开关状态与系统设置入口；拒绝 / 受限时给明确文案。
- 模拟器蓝牙为 `unsupported`，真实授权与扫描需真机。

## 已知限制与真机验收

- 真机 BLE：授权三态、扫描、12s 连接超时、断开规则、九类特征 notify / read 帧格式、后台 / 锁屏回调。
- 真机后台：`BGAppRefreshTask` 调度、通知权限与点击跳转、APNs 注册与真实推送。
- 真机 + 真实后端：Keychain token、断网补传、410 全量重同步、503 退避、家庭 / 场景多人协作。
- Release 签名与 App Store 上架未验证（无开发者账号 / 证书）。
- 已实现 GATT 服务发现、九类特征订阅（心率 / 电量 / 温度 / 湿度 / 气压 / 体重 / 体脂 / BMI / Nordic UART）、实况 GATT 拓扑浏览、可读特征读取与可写特征十六进制写入（含 8 秒超时复位）；**未实现 OTA 固件升级**。

完整手工清单见 [docs/acceptance.md](docs/acceptance.md)。

## 术语

| 概念 | 统一用词 | 不使用 |
| --- | --- | --- |
| 被扫描 / 连接的硬件 | 设备 | 装置、机器、仪器 |
| 双向数据一致 | 同步 | 上传、下发 |
| 规则越界事件 | 告警 | 提示、警告、报警 |
| 系统通知渠道 | 通知 | — |
| 发现附近 BLE | 扫描 | 搜索 |
| 过滤已保存设备 | 搜索 | — |
| 设备上报的值 | 读数 | 数值、参数、数据点 |
| 用户对设备的分类 | 分组 | 分类（市场 / 产品筛选用「分类」） |
| 设备的空间归属 | 房间 | 分组、标签、家庭 |
| 自动化条件 | 规则 | 策略、场景 |
| 本地动作组合 | 场景 | 快捷指令 |
| 8 位一次性跨设备迁移码 | 接管码 | 配对码（「配对」仅指系统蓝牙配对） |

英文：Device / Reading / Sync / Scan / Group / Alert / Transfer Code。

## 上架材料

| 文件 | 内容 |
| --- | --- |
| [docs/store-listing.md](docs/store-listing.md) | 中英文短描述、长描述、关键词、4+ 分级、审核备注；不含交易 / 广告 / 账号密码登录 / 位置权限 / 分析 SDK |
| [docs/privacy-policy.md](docs/privacy-policy.md) | 收集清单、用途、服务端 90 天 / 本机 7 天保留、注销即删 |
| [docs/app-privacy.md](docs/app-privacy.md) | `PrivacyInfo.xcprivacy` 与代码位置逐项对照，含必需理由 API |
| [codemagic/Resources/PrivacyInfo.xcprivacy](codemagic/Resources/PrivacyInfo.xcprivacy) | 实际打包进 App 的隐私清单 |

当前版本 `v0.31.47`（build 88），未上传 App Store Connect、无审核记录。
