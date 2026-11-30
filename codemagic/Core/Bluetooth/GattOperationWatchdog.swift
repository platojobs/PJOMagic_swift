import Foundation

/// 为串行 GATT 操作提供一次性超时令牌。
///
/// 只有当前操作能触发超时；操作完成或主动取消后，旧令牌的迟到回调一律忽略。
/// 调度闭包可注入，单测不需要真机或真实等待。
final class GattOperationWatchdog {
    typealias Schedule = (_ delay: TimeInterval, _ work: @escaping () -> Void) -> Void

    let delay: TimeInterval
    private let schedule: Schedule
    private var token = 0
    private var isArmed = false

    init(
        delay: TimeInterval = 8,
        schedule: @escaping Schedule = { delay, work in
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
    ) {
        self.delay = delay
        self.schedule = schedule
    }

    /// 开始一次操作的超时计时；超时回调只在仍是当前操作时执行。
    @discardableResult
    func arm(onTimeout: @escaping () -> Void) -> Int {
        token &+= 1
        let current = token
        isArmed = true
        schedule(delay) { [weak self] in
            guard let self, self.isArmed, self.token == current else { return }
            self.isArmed = false
            onTimeout()
        }
        return current
    }

    /// 操作完成 / 断开 / 取消：之后任何迟到超时都不会触发。
    func disarm() {
        isArmed = false
        token &+= 1
    }

    var isWaiting: Bool { isArmed }
}
