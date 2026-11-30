import BackgroundTasks
import UIKit

/// 前后台同步协调：前台周期拉取 + 后台刷新任务。
///
/// - 前台：`sceneDidBecomeActive` 调用 `syncOnForeground()`，立即补一次并按 15 分钟周期拉取；
///   周期触发复用 `SyncEngine.syncIfNeeded`，与手动 / 前台激活共用同一条合并与退避链路。
/// - 后台：`sceneDidEnterBackground` 停掉前台周期并提交后台刷新任务，系统择机执行；
/// - 低电量模式或系统后台刷新被关闭时只保留回前台的即时同步，不维持周期（省电降级）。
/// - 任务到期或失败都会 `setTaskCompleted`，不会悬挂后台任务。
final class SyncCoordinator {
    static let shared = SyncCoordinator()
    static let taskIdentifier = "com.platojobs.codemagic.sync"

    private var engine: SyncEngine?
    private var isRegistered = false
    private var constraintObservers: [NSObjectProtocol] = []
    private var readingSyncObserver: NSObjectProtocol?

    private lazy var foregroundScheduler = ForegroundSyncScheduler(
        shouldRunPeriodic: { [weak self] in self?.canRunPeriodicForegroundSync ?? false },
        trigger: { [weak self] trigger in self?.handleForegroundTrigger(trigger) }
    )

    private lazy var readingSyncScheduler = ReadingSyncScheduler(
        shouldSync: { [weak self] in
            guard let self, let engine = self.engine else { return false }
            return UIApplication.shared.applicationState == .active && engine.hasSession
        },
        sync: { [weak self] in
            // 读数刚落库，跳过前台 120 秒节流；失败退避与并发闸门仍由引擎统一处理。
            self?.engine?.syncIfNeeded(minimumInterval: 0)
        }
    )

    private init() {}

    func configure(engine: SyncEngine) {
        self.engine = engine
        registerBackgroundTask()
        observeForegroundConstraints()
        observeReadingSaves()
    }

    /// 回到前台：立即补一次，并重启 15 分钟周期（受省电 / 后台刷新开关约束）。
    func syncOnForeground() {
        foregroundScheduler.foregroundDidBecomeActive()
    }

    func scheduleBackgroundSync() {
        // 进入后台先停前台周期与待执行的读数同步，避免留下无效定时器。
        foregroundScheduler.backgroundDidEnter()
        readingSyncScheduler.backgroundDidEnter()
        guard engine != nil else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // 模拟器、低电量模式或后台刷新被用户关闭时会失败；同步不因此中断。
        }
    }

    // MARK: - Private

    /// 周期同步只在「前台 active + 非低电量 + 系统允许后台刷新」时维持。
    /// 任一条件不满足都降级为「只在回到前台时同步一次」，不强行唤醒。
    private var canRunPeriodicForegroundSync: Bool {
        guard UIApplication.shared.applicationState == .active else { return false }
        guard !ProcessInfo.processInfo.isLowPowerModeEnabled else { return false }
        return UIApplication.shared.backgroundRefreshStatus != .denied
    }

    private func handleForegroundTrigger(_ trigger: ForegroundSyncScheduler.Trigger) {
        guard let engine else { return }
        switch trigger {
        case .resume:
            // 首次前台同步仍走原流程：没有会话时会创建匿名账号。
            engine.syncIfNeeded()
        case .periodic:
            // 周期同步只对已登录会话生效，不在后台 / 周期里凭空建号。
            guard engine.hasSession else { return }
            engine.syncIfNeeded(minimumInterval: 0)
        }
    }

    private func observeForegroundConstraints() {
        guard constraintObservers.isEmpty else { return }
        let center = NotificationCenter.default
        constraintObservers.append(center.addObserver(
            forName: .NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.foregroundScheduler.constraintsDidChange()
        })
        constraintObservers.append(center.addObserver(
            forName: UIApplication.backgroundRefreshStatusDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.foregroundScheduler.constraintsDidChange()
        })
        // 覆盖控制中心 / 来电等 willResignActive → didBecomeActive 的短暂离场。
        constraintObservers.append(center.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.foregroundScheduler.backgroundDidEnter()
            self?.readingSyncScheduler.backgroundDidEnter()
        })
        constraintObservers.append(center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.foregroundScheduler.constraintsDidChange()
        })
    }

    /// 读数落库后尽快增量上传：首页今日读数 / 跨端最近记录不再等 15 分钟周期。
    private func observeReadingSaves() {
        guard readingSyncObserver == nil else { return }
        readingSyncObserver = NotificationCenter.default.addObserver(
            forName: .readingsDidSave,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.readingSyncScheduler.readingsDidSave()
        }
    }

    private func registerBackgroundTask() {
        guard !isRegistered else { return }
        isRegistered = true
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.taskIdentifier,
            using: nil
        ) { [weak self] task in
            self?.handle(task)
        }
    }

    private func handle(_ task: BGTask) {
        // 每次执行后必须重新提交下一次请求。
        scheduleBackgroundSync()

        guard let engine, let refreshTask = task as? BGAppRefreshTask else {
            task.setTaskCompleted(success: false)
            return
        }

        var isCompleted = false
        func complete(_ success: Bool) {
            DispatchQueue.main.async {
                guard !isCompleted else { return }
                isCompleted = true
                refreshTask.setTaskCompleted(success: success)
            }
        }

        refreshTask.expirationHandler = { complete(false) }

        DispatchQueue.main.async {
            // 后台只做受限的「推送」：不拉增量、不建匿名账号，单次最多 100 设备 / 200 读数，
            // 并以 15 分钟最小间隔与失败节流避免唤醒风暴。
            engine.pushPendingInBackground { result in
                switch result {
                case .success:
                    complete(true)
                case .failure:
                    complete(false)
                }
            }
        }
    }
}
