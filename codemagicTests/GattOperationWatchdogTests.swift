import XCTest
@testable import codemagic

/// GATT 超时看门狗：只有当前操作能触发超时，完成 / 取消后迟到回调必须失效。
final class GattOperationWatchdogTests: XCTestCase {
    private var scheduled: [() -> Void] = []
    private var delays: [TimeInterval] = []

    private func makeWatchdog() -> GattOperationWatchdog {
        GattOperationWatchdog(delay: 8) { [weak self] delay, work in
            self?.delays.append(delay)
            self?.scheduled.append(work)
        }
    }

    func testDefaultDelayIsEightSeconds() {
        XCTAssertEqual(GattOperationWatchdog().delay, 8)
    }

    func testTimeoutFiresForCurrentOperation() {
        let watchdog = makeWatchdog()
        var timeouts = 0

        watchdog.arm { timeouts += 1 }
        XCTAssertTrue(watchdog.isWaiting)
        XCTAssertEqual(delays, [8])

        scheduled[0]()

        XCTAssertEqual(timeouts, 1)
        XCTAssertFalse(watchdog.isWaiting)
    }

    func testDisarmDropsLateTimeout() {
        let watchdog = makeWatchdog()
        var timeouts = 0

        watchdog.arm { timeouts += 1 }
        watchdog.disarm()
        scheduled[0]()

        XCTAssertEqual(timeouts, 0)
        XCTAssertFalse(watchdog.isWaiting)
    }

    func testNewOperationSupersedesOldTimeout() {
        let watchdog = makeWatchdog()
        var timeouts = 0

        watchdog.arm { timeouts += 1 }
        watchdog.arm { timeouts += 1 }
        scheduled[0]()

        XCTAssertEqual(timeouts, 0, "旧操作超时不得结束新操作")

        scheduled[1]()
        XCTAssertEqual(timeouts, 1)
    }

    func testTimeoutOnlyFiresOnce() {
        let watchdog = makeWatchdog()
        var timeouts = 0

        watchdog.arm { timeouts += 1 }
        scheduled[0]()
        watchdog.arm { timeouts += 1 }
        scheduled[0]()

        XCTAssertEqual(timeouts, 1, "旧令牌重复回调不得影响当前操作")
    }
}
