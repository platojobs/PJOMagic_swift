# 跨端一致性（现行口径）

> 只记录 iOS / Android 必须一致的行为。历史对账与逐版本审计已删除；验证以单测、e2e 与截图为准。

## 1. 底部导航

| 序号 | 名称 | iOS | Android |
| --- | --- | --- | --- |
| 1 | 首页 | `Modules/Home`（设备卡片 + 快捷场景 + 告警摘要 + 今日读数） | `ui/home/HomeFragment` |
| 2 | 智能 | `Modules/Smart`（自动化 + 场景） | 尚未跟进 |
| 3 | 产品 | `Modules/Products` | `ui/products/ProductsFragment` |
| 4 | 市场 | `Modules/Market` | `ui/market/MarketFragment` |
| 5 | 我的 | `Modules/Profile` | `ui/profile/ProfileFragment` |

原「设备」Tab 已取消，设备管理并入首页，规则与场景集中在「智能」；设备详情独立于底部导航。

## 2. 每模块数据来源

- **首页**：CoreBluetooth / BLE 扫描 + `saved_devices` / `recent_devices` / `readings` / `scenarios`。
- **首页今日读数**：`GET /my/readings/daily`；有当前家庭用 `scope=household` 且必须带 `householdId`，否则 `scope=account` 且禁止带 `householdId`。`date` 按 `tz` 的本地自然日（`yyyy-MM-dd`，缺省 `TimeZone.current`）；成功后 60s / 失败 20s 内同上下文不重复请求。空 `items` 或查询失败隐藏区块，不展示假 0；失败保留同上下文上次成功数据，换家庭 / 跨天 / 换时区先清空旧汇总并丢弃迟到回调。默认展示条数最多的 3 项，超过 3 项可在原卡片内展开 / 收起全部，不新增页面入口；换上下文自动收起。首页可见时每 60s 自动刷新一次，回前台立即补刷，离开 / 退后台停止；卡片显示「更新于 刚刚 / 相对时间」（1 分钟内固定为「刚刚」，不出现 0 秒后），失败保留上次成功时间与数据，换上下文清空。
- **首页下拉刷新**：本地设备、房间、场景与告警计数立即重读，今日读数强制绕过 60s / 20s 节流重新请求；未配置读数接口或家庭远端 id 缺失时立即结束刷新指示器，不空转、不伪造数据。
- **智能**：本地 `rules` / `scan_logs` + 服务端场景。
- **产品 / 市场**：`GET /catalog/device-types`（类型 / GATT / 指标 / 限制 / 兼容性）+ `GET /device-types/{type}/catalog`（固件 / 配件）；本地 SQLite 仅缓存与断网兜底。
- **我的**：系统权限状态 + 扫描日志 + 同步状态。
- **设备详情**：云端 `GET /my/devices/ios/{externalId}` 优先，失败降级本地缓存；读数来自本地采集与云端汇总。
- 跨平台设备（`platform = android`）标注「来自 Android，本机不可连接」，不进入本机连接流程。
- 读数采集：连接后订阅心率 `0x2A37`、电量 `0x2A19`、温度 `0x2A6E`、湿度 `0x2A6F`、气压 `0x2A6D`、体重 `0x2A9D`、体脂 `0x2A9B`、BMI `0x2A9C` 与 Nordic UART TX；notify / indicate 直接订阅，可读特征（含只读 BMI）主动读取一次；解析口径与 Android 黄金表逐字节一致，非法值静默丢弃。

## 3. 网络契约

Base URL 由构建配置注入，不写死在源码：iOS 为 `Info.plist` 的 `BASE_URL`（`Config/*.xcconfig`，拼接 `/api/v1`）；Android 为 `BuildConfig.API_BASE_URL`。

| 用途 | 端点 |
| --- | --- |
| 匿名登录 / 刷新 / 登出 | `POST /auth/anonymous`、`POST /auth/refresh`、`POST /auth/logout` |
| 类型目录 / 型号 catalog | `GET /catalog/device-types`、`GET /device-types/{type}/catalog` |
| 设备详情（iOS） | `GET /my/devices/ios/{externalId}`；Android 用 `GET /my/devices/{mac}` |
| 增量拉取 / 批量推送 | `GET /sync/changes?cursor=&limit=`、`POST /sync/push`（`Idempotency-Key`） |
| 读数 | `GET /my/devices/{platform}/{externalId}/readings`、`.../readings/summary`、`.../readings/series`、`.../readings/metrics` |
| 每日读数汇总 | `GET /my/readings/daily?scope=&date=&tz=`（`household` 另带 `householdId`） |
| 家庭 / 成员 / 房间 | `/households`、`/households/{id}/members`、`/households/{id}/rooms`、`PUT /households/{id}/rooms/order` |
| 设备归属 | `PATCH /my/devices/{platform}/{externalId}`（`alias` / `roomId` / `householdId` 三态） |
| 设备解绑 | `DELETE /my/devices/{platform}/{externalId}`（204 与 404 均视为已不存在） |
| 场景 | `/scenes`（五字段 LWW，`DELETE` 软删） |
| 推送令牌 | `POST /push/devices`、`DELETE /push/devices/{deviceId}` |
| 反馈 | `POST /feedback`、`GET /feedback/mine`、`GET /feedback/{id}`、`PATCH /feedback/{id}` |

- 标识符：iOS 用 `platform + externalId` 复合键，不依赖 MAC；跨用户一律 404。
- 字段命名：JSON 为 camelCase，与 `PJGoIoT/api/openapi.yaml` 一致；契约只增不删。
- 错误体：`{"error":{"code":"...","message":"..."}}`。
- 时间：RFC3339 UTC，客户端编解码保留微秒。

## 4. 错误码与重试

客户端错误码（仅日志与反馈使用，不直接展示给用户）：`NET-001` 网络失败、`NET-002` 非 2xx、`NET-003` 解析失败、`NET-004` Base URL 非法、`DB-001` 本地库失败、`BT-004` 蓝牙前置条件不满足、`SYNC-001` 同步前置条件不满足。

服务端错误映射统一在 `Core/Networking/APIErrorCatalog.swift`：

| code | HTTP | 处理 |
| --- | --- | --- |
| `UNAUTHORIZED` | 401 | 单飞 `POST /auth/refresh` 后重放；刷新仍 401 才进入重新登录，且只清 token，保留本地数据 |
| `RESYNC_REQUIRED` | 410 | 清游标 + `cursor=0` 全量重拉，只处理一次，不进指数退避 |
| `TIMEOUT` / `UNAVAILABLE` / `INTERNAL` | 503 / 500 | 指数退避，不改游标、不重登 |
| `RATE_LIMITED` | 429 | 按 `Retry-After`（头优先）退避 |
| 其余 4xx（含 `CONFLICT`、`SCENE_*`） | 4xx | 终态，不自动重试，等用户修改后重提 |

「退出当前会话」只吊销本机 token，不删本地数据；「删除账号」才走两步删除令牌并清库。

## 5. 空状态与降级

- 无扫描记录、无设备、无规则、无读数等一律使用真实空状态 + 主行动，不展示假数据。
- 产品 / 市场请求失败或空列表：错误或空状态 +「重试 / 刷新」；市场页明确不提供下单、订单或支付。
- 设备详情网络失败但有缓存：降级显示缓存并标注缓存时间与错误码，不白屏；云端 `deviceType = null` 显示「型号未知」，别名 / 分组 / 最近出现照常展示。
- 有本地读数但云端失败：按同一 UTC 网格展示本地图表与汇总，标注「离线：本地数据」；30 天区间标注「离线：仅本地 7 天数据」。
- 设备详情「最近记录」优先本地读数，按 20 条分页，点「加载更早记录」逐页展开；本地为空（重装 / 新设备）时按所选指标查询 `GET .../readings?metric=&limit=20` 回填，`hasMore` 时沿 `nextCursor` 续拉下一页，只做展示，不落库、不置待同步；查询失败保留本地空态，不伪造记录；切换指标后分页回到第一页。
- 家庭 / 房间无写权限：入口禁用 + 页脚说明；失败用 toast 展示可读文案，不展示 `FORBIDDEN` 码、不整页报错。
- 解绑请求离线或失败：设备卡片保留并标注「待解绑 / 联网后自动重试」，不静默消失；长按可手动重试。
- 设备基线：进入 / 切换家庭调用 `GET /my/devices`；本地已有行只补只读字段与归属真值，pending 三态 / 待解绑 / 待迁移归属一律保留；本地没有的远端设备按共享只读落地，服务端不再返回的共享占位本地清理。
- 归属事实：契约 0.23.0 起统一用 `ownerUserId == 当前 userId` 判断本人；不再使用 entityId 前缀、clientId 或「本地是否存在」推断。`is_owned` 迁移默认值 1 只是临时状态，每次基线 / 同步都用服务端事实覆盖。
- 共享只读：非本人设备（`isOwned = false`）禁止改别名 / 分组 / 房间 / 家庭归属 / 标记，界面标注「共享 · 只读」；拒绝发生在本地，不产生 push 脏位，避免服务端 push 只写调用者本人行时凭空造出个人记录。
- 解散家庭：仅 owner、非个人家庭显示红色「解散家庭」入口；二次确认写清成员 / 房间 / 邀请码会被清理、设备回各自个人家庭且不可撤销。服务端 `DELETE /households/{id}` 返回 204 后本地才级联清理（房间整段删除、设备回落个人家庭、切回个人家庭），失败保持本地原状。
- 家庭归属：在共享家庭内保存的设备自动归入当前家庭，不会落到「未归属」而在列表中消失；首页长按可把设备迁到其他家庭，跨家庭迁移同时清空旧房间、需在新家庭重新分配。离线迁移保留本机归属并落 `device_assignment_pending` 重试；403 / 404 等终态失败回滚本机归属并提示可读文案，避免设备静默消失。
- 服务端场景「标记设备」动作：本人设备写 `marked_at = 触发时间` 并置 `pending`，由下一次 push 按字段级 LWW 上报；共享只读设备只记一条警告日志，不写本地标记、不产生 push 脏位，标记内容保留在触发日志中。
- 服务端场景最近执行：`last_run_at` 只在场景引擎真实执行后落库，卡片按相对时间展示「最近执行 X」；从未执行不展示占位，不读取本地当前时间伪造。
- 告警中心未读：以 `settings.alertsLastViewedAt` 为基线，只统计基线之后触发的 warning 告警；首次进入无基线时把当前已有告警视为已读并写入基线，「全部已读」与「清空」都会推进基线；首页今日告警摘要仍按当天 `occurred_at` 真实条数统计，不受未读状态影响。
- 首页未读提示：首页告警卡在已建立基线后额外展示「N 条未读」（同一 `alertsLastViewedAt` 基线、仅 warning 计数）；无基线时不提示，避免与首次进入告警中心写基线冲突；今日告警计数语义保持不变。
- 告警「未读」筛选：只查询基线之后、`level = warning` 的规则告警并沿用同一分页；无基线时列表为空；标记全部已读后若停留在未读筛选则立即清空列表；「清空」仍按全部告警判断可用性。
- 告警静音：场景「静音告警 N 分钟」写入持久化截止时间；静音期间「我的」页告警区显示「取消静音（剩余 N 分钟）」，点按清空截止时间后下一条告警立即恢复通知；到期后该入口自动消失。
- 本地数据库不可用：回退内存库，应用仍可打开。

## 6. 权限

- iOS：`Info.plist` 声明 `NSBluetoothAlwaysUsageDescription` / `NSBluetoothPeripheralUsageDescription`，首次使用时由 `CBCentralManager` 触发系统授权，不额外弹自定义框。
- 「我的」页展示授权状态、蓝牙开关状态与跳系统设置入口；未授权 / 受限时给明确文案。
- 模拟器无真实蓝牙，状态通常为 `unsupported`，需真机验证真实授权与扫描。

## 7. 本地持久化与同步

iOS 使用 SQLite3（WAL / FULLMUTEX），业务表统一保留 `id`（UUID）、`updatedAt`、`deletedAt`、`syncState`（`pending` / `synced` / `pendingDelete`）。主要表：`saved_devices`、`rules`、`scan_logs`、`recent_devices`、`device_info_cache`、`readings`、`scenarios`（仅本机）、`rooms`、`households`、`device_assignment_pending`、`push_devices`。迁移逐版条件 ALTER，旧数据不重写。

**同步行为**

- 首次同步匿名登录，token 只存 Keychain；`expiresAt` 与游标存 UserDefaults。
- 增量拉取 `limit=200`（服务端上限 500），`hasMore` 继续，单次最多 10 页；本地无则插入，本地已同步则云端覆盖，未上传且云端更新则云端获胜并提示「另一台设备改过这条」。
- 批量推送每批设备 ≤100、读数 ≤200，幂等键由批次内容派生，重试复用同一键；成功标记 `synced`，失败保留 `pending`。
- 删除走真实 `DELETE`：本地先记 `pendingDelete` 并保留可见，服务端 204 / 404 后才写 tombstone 隐藏；离线或失败由下一次同步重试，不通过 push tombstone 假装删除。
- 拉取按最后一条 `op` 决定本地行是否存在：`op=delete` 写 tombstone；删除后 `updatedAt` 严格更新的 upsert 才视为重新添加并复用原行，旧 `updatedAt` 的 upsert 不能靠字段差异复活。
- 归属变更进增量（契约 0.25.0）：`user_device` payload 的 `householdId` / `roomId` 变化按新归属重新分桶；设备被移出家庭后，旧成员的共享占位从本机移除（硬删，不写 tombstone，设备本身未被删除）；共享快照若指向本地不可见家庭则不落地，避免伪装成个人家庭里的「未分配」设备；显式 `householdId: null` 与旧后端字段缺省分开处理。
- 归属更新不覆盖本地 pending：待解绑整条跳过；待迁移由归属队列优先；仅归属 / 只读字段变化时只更新归属列，保留 `sync_state`、字段三态与 `updatedAt`，也不因服务端推进 `updatedAt` 误报内容冲突。
- 同步实际写入（`pulled > 0`）后主线程广播 `.syncDidApplyChanges`，首页自动重读本地库，无需切换家庭或手动刷新。
- 前台周期同步：已登录且 App 处于 active 时每 15 分钟调用一次 `syncIfNeeded`（与 Android WorkManager 对齐），与前台激活共用同一拉取 / 合并 / 退避入口；回前台立即补一次并重启周期，退后台立即停。低电量模式或系统后台刷新被关闭时降级为「只在回前台时同步一次」。失败全程静默退避，连续 3 次可重试失败后才在「我的」页提示数据可能过期。
- 被移出可见家庭的共享设备：本地行硬删（不写 tombstone），但**保留本地读数**；设备重新可见时按同一服务端设备 id 落地，历史自动接回。Android 保留行并置空归属，两者的用户可见结果一致，存储方式不强行统一。
- 账号导出保留带 `deletedAt` 的记录，由服务端负责；本地 tombstone 只用于避免重复创建。
- 服务端账号导出不含本地规则与仅本机场景；这两类数据通过「我的 → 本机备份」导出为 JSON。恢复按 id 合并、备份优先，保留本机独有条目，不删除设备 / 读数 / 服务端场景；规则里的设备绑定原样保留，缺失时沿用「目标设备已删除」提示，不静默改成全部设备。
- 前台节流 120 秒自动同步，后台用 `BGAppRefreshTask`（最早 15 分钟），手动同步不受节流限制。
- 「我的」待上传总数 = 设备 + 服务端场景 + 本地读数（含 pending / pendingDelete）；脚注按三类拆分来源。进入「我的」先 `refreshStatus` 取实时计数，避免离线采集时沿用旧缓存显示「无待同步」。
- 设备详情最近记录：`syncState != synced` 的读数展示为「值 · 待同步」，已同步读数不追加标记；云端回填行按 `synced` 展示，不改本地待上传状态。
- 读数落库后立即排期一次增量上传：首次落库等 5 秒合并连续 notify，60 秒内最多一次；仅 App active 且已有登录会话时触发，退后台取消。仍走 `POST /sync/push`，并发闸门与失败退避复用 `SyncEngine`。
- 可重试失败按指数退避（30s 起、上限 300s）；410 不进该退避。

**规则与信号**

- 断开：上一轮存在、本轮不再出现（iOS 以 10s 未出现判定）。
- RSSI 低于阈值：`rssi <= threshold` 触发一次，恢复后重新武装；Android 按同一比较符对齐。
- 指标阈值：满足 `comparison` + `reading_threshold` 且连续 `consecutive` 条（1–5，默认 1）触发一次。
- 规则仅本机，不参与 push / changes。`last_triggered_at` 只在 `kind = triggered` 时写回，不推进 `updated_at` / `sync_state`；恢复事件不更新；编辑规则未携带该字段时保留原值；卡片按相对时间展示，从未触发不占位。
- 服务端场景编辑器：指标键与目录设备类型原样保留（如 `temperature_celsius`、`environmental_sensor`），界面只显示可读名；未改动即保存不得改写触发条件，未知指标键也不折叠成 `other`。
- 指标 id 归一：唯一 `MetricCatalog` 对齐契约 0.24.0 的 `x-metric-catalog`（canonical / 别名 / 单位 / 设备类型）；本地写入、读数展示、聚合、场景匹配与规则指标选择统一使用 canonical；旧本地别名数据读取时按别名集合兼容并合并，未知指标 trim 后保持小写 snake_case 原样，绝不折叠为 `other`；服务端读接口已返回 canonical，客户端不再二次转换。
- RSSI 分档唯一口径见 `PKotlinApp/docs/rssi-signal-tiers.md`；iOS 用 `nil` 表示未知，非负占位值（`0` / `127`）与 `Int.min` 哨兵按未知处理，不显示为满格。展示与排序统一走 `RSISignalView.isValid` / `validRSSIMap`，不另设过滤。
- 本机连接后的 `readRSSI` 若成功回调返回非法值，按「本次读取失败」处理：保留上次成功读到的值与时间并标记刷新失败；从未成功读过才显示「读取失败，暂无读数」，不显示 dBm。
- 设备详情：本机连接后每 **2 秒** `readRSSI` 一次（与 Android `readRemoteRssi()` 对齐），断开、页面退出、App 进后台即停表；未连接显示最近一次扫描值并标注「最近一次扫描」，连接中标注「实时读数」。刷新失败保留上一次值并标注「刷新失败」；无历史读数时显示「读取失败，暂无读数」。

**presence**

- 本机 BLE 已连接优先于云端 `presence`；`online` 只描述「900 秒内有上报」，不包装成权威在线。
- `lastSeenAt` / `presence` 是服务端只读派生字段：`lastSeenAt` 落 `server_last_seen_at`，不入 push、不置 pending、不推进本地 `updatedAt`；`presence` 不落库。
- 四档文案：本机已连接 / 云端 15 分钟内有上报 / 云端上报已超时 / 云端从未收到上报；跨平台设备另标「来自 Android，本机不可连接」。

## 8. 变更流程

1. 先改 `PJGoIoT/api/openapi.yaml`（只增不删）。
2. 更新本节端点 / 字段与两端 DTO。
3. 补单测与 e2e 断言；跨端行为变更需同时给出 Android 对应改动。
