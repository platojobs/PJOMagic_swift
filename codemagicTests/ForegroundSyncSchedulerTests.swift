import XCTest
@testable import codemagic

/// 可手动触发的假定时器：记录周期并允许单测主动“到点”，不用真等 15 分钟。
private final class FakeRepeatingTimer: RepeatingTimerScheduling {
    private(set) var interval: TimeInterval?
    private(set) var isScheduled = false
    private var action: (() -> Void)?

    func schedule(every interval: TimeInterval, _ action: @escaping () -> Void) {
        self.interval = interval
        self.action = action
        isScheduled = true
    }

    func cancel() {
        isScheduled = false
        action = nil
    }

    func fire() {
        action?()
    }
}

/// 可手动触发的一次性假调度器：记录是否排期 / 间隔，并允许单测主动“到点”。
private final class FakeOneShotScheduler: OneShotScheduling {
    private(set) var scheduledCount = 0
    private(set) var interval: TimeInterval?
    private(set) var isScheduled = false
    private var action: (() -> Void)?

    func schedule(after interval: TimeInterval, _ action: @escaping () -> Void) {
        scheduledCount += 1
        self.interval = interval
        self.action = action
        isScheduled = true
    }

    func cancel() {
        isScheduled = false
        action = nil
    }

    func fire() {
        guard isScheduled else { return }
        isScheduled = false
        action?()
    }
}

final class ForegroundSyncSchedulerTests: XCTestCase {
    func testForegroundStartsFifteenMinutePeriodicSync() {
        let timer = FakeRepeatingTimer()
        var triggers: [ForegroundSyncScheduler.Trigger] = []
        let scheduler = ForegroundSyncScheduler(
            timer: timer,
            shouldRunPeriodic: { true },
            trigger: { triggers.append($0) }
        )

        scheduler.foregroundDidBecomeActive()

        XCTAssertEqual(triggers, [.resume], "回前台立即补一次")
        XCTAssertTrue(scheduler.isPeriodicRunning)
        XCTAssertTrue(timer.isScheduled)
        XCTAssertEqual(timer.interval, 15 * 60, "与 Android WorkManager 15 分钟对齐")

        timer.fire()
        XCTAssertEqual(triggers, [.resume, .periodic], "到点复用同一同步入口")
    }

    func testBackgroundStopsPeriodicAndForegroundResumesImmediately() {
        let timer = FakeRepeatingTimer()
        var triggers: [ForegroundSyncScheduler.Trigger] = []
        let scheduler = ForegroundSyncScheduler(
            timer: timer,
            shouldRunPeriodic: { true },
            trigger: { triggers.append($0) }
        )

        scheduler.foregroundDidBecomeActive()
        timer.fire()
        XCTAssertEqual(triggers, [.resume, .periodic])

        scheduler.backgroundDidEnter()
        XCTAssertFalse(scheduler.isPeriodicRunning)
        XCTAssertFalse(timer.isScheduled, "退后台立即取消周期")
        timer.fire()
        XCTAssertEqual(triggers, [.resume, .periodic], "后台不再产生周期触发")

        scheduler.foregroundDidBecomeActive()
        XCTAssertEqual(triggers, [.resume, .periodic, .resume], "回前台立即补一次")
        XCTAssertTrue(scheduler.isPeriodicRunning)
        XCTAssertEqual(timer.interval, 15 * 60)
    }

    func testLowPowerOrBackgroundRefreshDeniedKeepsOnlyForegroundResume() {
        let timer = FakeRepeatingTimer()
        var triggers: [ForegroundSyncScheduler.Trigger] = []
        var allowsPeriodic = false
        let scheduler = ForegroundSyncScheduler(
            timer: timer,
            shouldRunPeriodic: { allowsPeriodic },
            trigger: { triggers.append($0) }
        )

        scheduler.foregroundDidBecomeActive()
        XCTAssertEqual(triggers, [.resume], "省电降级时仍保留回前台的一次同步")
        XCTAssertFalse(scheduler.isPeriodicRunning)
        XCTAssertFalse(timer.isScheduled, "不强行维持周期")

        allowsPeriodic = true
        scheduler.constraintsDidChange()
        XCTAssertTrue(scheduler.isPeriodicRunning)
        XCTAssertEqual(timer.interval, 15 * 60, "约束解除后恢复 15 分钟周期")

        allowsPeriodic = false
        scheduler.constraintsDidChange()
        XCTAssertFalse(scheduler.isPeriodicRunning)
        XCTAssertFalse(timer.isScheduled)

        // 即使定时器回调已经在途，约束不满足时也不得触发。
        allowsPeriodic = true
        scheduler.constraintsDidChange()
        allowsPeriodic = false
        timer.fire()
        XCTAssertEqual(triggers, [.resume], "非 active / 低电量时不推进周期同步")
    }

    // MARK: - 读数落库即时同步

    func testReadingSaveCoalescesAndThrottlesSync() {
        let fake = FakeOneShotScheduler()
        var now = Date(timeIntervalSince1970: 1_000)
        var syncs = 0
        let scheduler = ReadingSyncScheduler(
            scheduler: fake,
            now: { now },
            shouldSync: { true },
            sync: { syncs += 1 }
        )

        scheduler.readingsDidSave()
        scheduler.readingsDidSave()
        XCTAssertEqual(fake.scheduledCount, 1, "连续读数合并为一次排期")
        XCTAssertEqual(fake.interval, 5, "首次落库后等 5 秒再上传")
        XCTAssertTrue(scheduler.isPending)

        fake.fire()
        XCTAssertEqual(syncs, 1)
        XCTAssertFalse(scheduler.isPending)

        scheduler.readingsDidSave()
        XCTAssertEqual(fake.scheduledCount, 1, "60 秒窗口内不重复上传")

        now = now.addingTimeInterval(61)
        scheduler.readingsDidSave()
        XCTAssertEqual(fake.scheduledCount, 2)
        fake.fire()
        XCTAssertEqual(syncs, 2)
    }

    func testReadingSyncRequiresSessionAndActiveAndDoesNotConsumeWindowWhenSkipped() {
        let fake = FakeOneShotScheduler()
        var syncs = 0
        var allowed = false
        let scheduler = ReadingSyncScheduler(
            scheduler: fake,
            shouldSync: { allowed },
            sync: { syncs += 1 }
        )

        scheduler.readingsDidSave()
        XCTAssertEqual(fake.scheduledCount, 0, "未登录 / 非 active 不排期")

        allowed = true
        scheduler.readingsDidSave()
        XCTAssertEqual(fake.scheduledCount, 1)

        allowed = false
        fake.fire()
        XCTAssertEqual(syncs, 0, "到点时已失去 active / 会话则不发请求")

        allowed = true
        scheduler.readingsDidSave()
        XCTAssertEqual(fake.scheduledCount, 2, "未真正同步不消耗 60 秒窗口")
        fake.fire()
        XCTAssertEqual(syncs, 1)
    }

    func testReadingSyncCancelledOnBackground() {
        let fake = FakeOneShotScheduler()
        var syncs = 0
        let scheduler = ReadingSyncScheduler(
            scheduler: fake,
            shouldSync: { true },
            sync: { syncs += 1 }
        )

        scheduler.readingsDidSave()
        XCTAssertTrue(scheduler.isPending)

        scheduler.backgroundDidEnter()
        XCTAssertFalse(scheduler.isPending)
        fake.fire()
        XCTAssertEqual(syncs, 0, "退后台后待执行的上传不再触发")

        scheduler.readingsDidSave()
        XCTAssertEqual(fake.scheduledCount, 2, "回前台后新的读数可重新排期")
        fake.fire()
        XCTAssertEqual(syncs, 1)
    }
}
