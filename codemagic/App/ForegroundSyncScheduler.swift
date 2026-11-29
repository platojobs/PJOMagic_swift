import Foundation

/// 可替换的重复定时器：生产环境用 `Timer`，单测注入假实现，避免真等 15 分钟。
protocol RepeatingTimerScheduling: AnyObject {
    func schedule(every interval: TimeInterval, _ action: @escaping () -> Void)
    func cancel()
}

/// 基于主线程 `Timer` 的实现；`.common` 模式保证滚动等跟踪状态下仍按时触发。
final class TimerRepeatingScheduler: RepeatingTimerScheduling {
    private var timer: Timer?

    func schedule(every interval: TimeInterval, _ action: @escaping () -> Void) {
        cancel()
        let timer = Timer(timeInterval: interval, repeats: true) { _ in action() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
    }

    deinit {
        cancel()
    }
}

/// 前台周期同步调度（与 Android WorkManager 的 15 分钟周期对齐）。
///
/// - 回到前台：立即补一次（`resume`），再启动 15 分钟周期；
/// - 进入后台：立即取消周期；
/// - 低电量 / 系统后台刷新被关闭 / 非 active：不维持周期，只保留回前台的即时同步。
///
/// 周期触发复用 `SyncEngine.syncIfNeeded`，与前台激活走同一条拉取 / 合并 / 退避链路，
/// 不另写并行逻辑。
final class ForegroundSyncScheduler {
    enum Trigger: Equatable {
        /// 回到前台，立即补一次；仍受引擎 120 秒节流与失败退避约束。
        case resume
        /// 前台周期到点。
        case periodic
    }

    /// 与 Android 对齐：15 分钟。
    static let interval: TimeInterval = 15 * 60

    private let interval: TimeInterval
    private let timer: RepeatingTimerScheduling
    private let shouldRunPeriodic: () -> Bool
    private let trigger: (Trigger) -> Void

    private(set) var isPeriodicRunning = false

    init(
        interval: TimeInterval = ForegroundSyncScheduler.interval,
        timer: RepeatingTimerScheduling = TimerRepeatingScheduler(),
        shouldRunPeriodic: @escaping () -> Bool,
        trigger: @escaping (Trigger) -> Void
    ) {
        self.interval = interval
        self.timer = timer
        self.shouldRunPeriodic = shouldRunPeriodic
        self.trigger = trigger
    }

    /// 场景回到前台：先补一次即时同步，再按当前约束重启周期。
    func foregroundDidBecomeActive() {
        trigger(.resume)
        restartPeriodicIfAllowed()
    }

    /// 电量 / 后台刷新 / 前后台状态变化：只重算周期，不额外补同步。
    func constraintsDidChange() {
        restartPeriodicIfAllowed()
    }

    /// 进入后台：立即停周期，不留下后台定时器。
    func backgroundDidEnter() {
        stopPeriodic()
    }

    private func restartPeriodicIfAllowed() {
        stopPeriodic()
        guard shouldRunPeriodic() else { return }
        isPeriodicRunning = true
        timer.schedule(every: interval) { [weak self] in
            guard let self, self.isPeriodicRunning, self.shouldRunPeriodic() else { return }
            self.trigger(.periodic)
        }
    }

    private func stopPeriodic() {
        isPeriodicRunning = false
        timer.cancel()
    }
}
