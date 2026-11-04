import Foundation

/// 商城商品模型。图片使用稳定的远程占位源（picsum），由 Kingfisher 负责缓存。
struct ShopProduct: Identifiable, Equatable, Codable {
    let id: String
    let name: String
    let summary: String
    let priceCents: Int
    let originalPriceCents: Int?
    let promotionLabel: String?
    let imageURLString: String
    let description: String

    var imageURL: URL? {
        URL(string: imageURLString)
    }

    static let samples: [ShopProduct] = [
        ShopProduct(
            id: "shop-light",
            name: "智能吸顶灯 Pro",
            summary: "无级调光 · Ra95 高显色",
            priceCents: 32900,
            originalPriceCents: 39900,
            promotionLabel: "限时直降 70 元",
            imageURLString: "https://picsum.photos/seed/codemagic-light/400/300",
            description: "支持 2700K–6500K 色温调节，接入家庭自动化后可随场景自动开关。"
        ),
        ShopProduct(
            id: "shop-lock",
            name: "智能门锁 M2",
            summary: "3D 人脸识别 · 秒级开门",
            priceCents: 119900,
            originalPriceCents: 139900,
            promotionLabel: "以旧换新",
            imageURLString: "https://picsum.photos/seed/codemagic-lock/400/300",
            description: "支持人脸、指纹、密码与临时密码，异常逗留自动推送提醒。"
        ),
        ShopProduct(
            id: "shop-camera",
            name: "智能摄像头 C3",
            summary: "2K 超清 · 双向语音",
            priceCents: 21900,
            originalPriceCents: nil,
            promotionLabel: nil,
            imageURLString: "https://picsum.photos/seed/codemagic-camera/400/300",
            description: "AI 人形侦测与本地存储，夜视距离 10 米，支持双向语音通话。"
        ),
        ShopProduct(
            id: "shop-cleaner",
            name: "扫拖机器人 X20",
            summary: "激光避障 · 自动集尘",
            priceCents: 249900,
            originalPriceCents: 269900,
            promotionLabel: "新品首发",
            imageURLString: "https://picsum.photos/seed/codemagic-cleaner/400/300",
            description: "5000Pa 吸力，拖扫一体，自动集尘最长 60 天免手倒。"
        ),
        ShopProduct(
            id: "shop-sensor",
            name: "温湿度传感器",
            summary: "电子墨水屏 · 低功耗",
            priceCents: 4900,
            originalPriceCents: 5900,
            promotionLabel: "买二件 9 折",
            imageURLString: "https://picsum.photos/seed/codemagic-sensor/400/300",
            description: "高精度温湿度采集，可联动空调、加湿器与新风系统。"
        ),
        ShopProduct(
            id: "shop-strip",
            name: "智能氛围灯带",
            summary: "1600 万色 · 音乐律动",
            priceCents: 9900,
            originalPriceCents: nil,
            promotionLabel: nil,
            imageURLString: "https://picsum.photos/seed/codemagic-strip/400/300",
            description: "2 米可裁剪灯带，支持音乐律动与场景联动。"
        ),
    ]
}
