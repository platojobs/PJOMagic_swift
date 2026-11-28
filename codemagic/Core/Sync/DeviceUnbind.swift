import Foundation

/// 设备解绑结果：`deleted` 表示服务端已确认删除（204 / 404），`pending` 表示离线或失败，已落待解绑。
enum DeviceUnbindOutcome: Equatable {
    case deleted
    case pending
}

/// 首页等界面依赖的窄接口，便于单测注入；生产实现为 `SyncEngine`。
protocol DeviceUnbindServicing: AnyObject {
    func unbindDevice(id: UUID, completion: @escaping (Result<DeviceUnbindOutcome, AppError>) -> Void)
}
