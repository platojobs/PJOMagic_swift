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
}
