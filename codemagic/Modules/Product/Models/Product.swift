import Foundation

/// 产品品类。
enum ProductCategory: String, CaseIterable, Codable {
    case lighting
    case security
    case climate
    case cleaning

    var displayName: String {
        switch self {
        case .lighting: return "照明"
        case .security: return "安防"
        case .climate: return "环境"
        case .cleaning: return "清洁"
        }
    }

    var symbolName: String {
        switch self {
        case .lighting: return "lightbulb"
        case .security: return "lock"
        case .climate: return "sun.max"
        case .cleaning: return "sparkles"
        }
    }
}

/// 产品参数项。
struct ProductSpec: Equatable, Codable {
    let key: String
    let value: String
}

/// 产品模型：名称、卖点、参数与价格（以分为单位）。
struct Product: Identifiable, Equatable, Codable {
    let id: String
    let name: String
    let category: ProductCategory
    let tagline: String
    let priceCents: Int
    let highlights: [String]
    let specs: [ProductSpec]

    static let samples: [Product] = [
        Product(
            id: "light-01",
            name: "智能吸顶灯 Pro",
            category: .lighting,
            tagline: "支持无级调光与自然光模拟",
            priceCents: 39900,
            highlights: ["2700K–6500K 色温调节", "Ra95 高显色", "低蓝光护眼"],
            specs: [
                ProductSpec(key: "功率", value: "36W"),
                ProductSpec(key: "色温", value: "2700K–6500K"),
                ProductSpec(key: "连接", value: "Wi-Fi 2.4GHz"),
            ]
        ),
        Product(
            id: "light-02",
            name: "智能氛围灯带",
            category: .lighting,
            tagline: "音乐律动，随心布置",
            priceCents: 12900,
            highlights: ["1600 万色", "音乐律动", "可裁剪延展"],
            specs: [
                ProductSpec(key: "长度", value: "2 米"),
                ProductSpec(key: "功率", value: "12W"),
                ProductSpec(key: "连接", value: "蓝牙 Mesh"),
            ]
        ),
        Product(
            id: "lock-01",
            name: "智能门锁 M2",
            category: .security,
            tagline: "3D 人脸识别，秒级开门",
            priceCents: 129900,
            highlights: ["3D 人脸识别", "临时密码", "异常逗留告警"],
            specs: [
                ProductSpec(key: "解锁方式", value: "人脸 / 指纹 / 密码"),
                ProductSpec(key: "续航", value: "约 8 个月"),
                ProductSpec(key: "应急供电", value: "Type-C"),
            ]
        ),
        Product(
            id: "lock-02",
            name: "智能摄像头 C3",
            category: .security,
            tagline: "2K 超清，双向语音",
            priceCents: 24900,
            highlights: ["2K 分辨率", "AI 人形侦测", "本地存储"],
            specs: [
                ProductSpec(key: "分辨率", value: "2560×1440"),
                ProductSpec(key: "夜视", value: "红外 10 米"),
                ProductSpec(key: "存储", value: "MicroSD / 云存储"),
            ]
        ),
        Product(
            id: "climate-01",
            name: "温湿度传感器",
            category: .climate,
            tagline: "联动空调与加湿器",
            priceCents: 5900,
            highlights: ["高精度传感", "电子墨水屏", "低功耗"],
            specs: [
                ProductSpec(key: "温度范围", value: "-10°C–50°C"),
                ProductSpec(key: "湿度范围", value: "0%–99% RH"),
                ProductSpec(key: "电池", value: "CR2032"),
            ]
        ),
        Product(
            id: "clean-01",
            name: "扫拖机器人 X20",
            category: .cleaning,
            tagline: "自动集尘，激光避障",
            priceCents: 269900,
            highlights: ["激光导航", "自动集尘", "拖扫一体"],
            specs: [
                ProductSpec(key: "吸力", value: "5000Pa"),
                ProductSpec(key: "续航", value: "180 分钟"),
                ProductSpec(key: "集尘", value: "自动集尘 60 天"),
            ]
        ),
    ]
}
