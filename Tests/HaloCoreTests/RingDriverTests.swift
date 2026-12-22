import XCTest
@testable import HaloCore

/// The ring driven by canned events over canned snapshots: what is performed,
/// in which order, and which windows are subscribed.
@MainActor
final class RingDriverTests: XCTestCase {

    private final class Events: WindowEventSource {
        var onEvent: ((WindowEvent) -> Void)?
        var requested: [[UInt32]] = []
        func requestWindows(_ ids: [UInt32]) { requested.append(ids) }
        func send(_ event: WindowEvent) { onEvent?(event) }
    }

    private final class Screen: WindowSource {
        var front: [WindowSnapshot] = []
        var bundleIDs: [Int32: String] = [:]
        var lookups = 0
        func windows() -> [WindowSnapshot] { front }
        func bundleID(ofPID pid: Int32) -> String? { lookups += 1; return bundleIDs[pid] }
    }

    /// Holds the settle re-resolves until the test lets the time pass.
    private final class Clock {
        var pending: [(ms: Int, body: @MainActor () -> Void)] = []
        @MainActor func advance(to ms: Int) {
            let due = pending.filter { $0.ms <= ms }
            pending.removeAll { $0.ms <= ms }
            due.forEach { $0.body() }
        }
    }

    private let events = Events()
    private let screen = Screen()
    private let clock = Clock()
    private var performed: [RingAction] = []

    private let a = WindowSnapshot(id: 1, ownerPID: 100, bounds: CGRect(x: 0, y: 0, width: 400, height: 300))
    private let b = WindowSnapshot(id: 2, ownerPID: 200, bounds: CGRect(x: 50, y: 60, width: 500, height: 400))

    private func makeDriver(_ configure: (inout HaloConfig) -> Void = { _ in }) -> RingDriver {
        var config = HaloConfig()
        configure(&config)
        let driver = RingDriver(config: config, events: events, windows: screen, selfPID: 42,
                                schedule: { [clock] ms, body in clock.pending.append((ms, body)) })
        driver.perform = { [weak self] in self?.performed.append($0) }
        return driver
    }

    /// The actions performed since the last call.
    private func drain() -> [RingAction] {
        defer { performed = [] }
        return performed
    }

    private func feedback(on w: WindowSnapshot) -> [RingAction] {
        [.hug(w.bounds), .flash, .sound, .shake(pid: w.ownerPID, windowID: w.id)]
    }

    // MARK: focus feedback

    func testLaunchFlashesWithoutSoundOrShake() {
        let driver = makeDriver()
        screen.front = [a, b]
        driver.poll()
        XCTAssertEqual(drain(), [.hug(a.bounds), .flash])
    }

    func testAFocusChangeHugsThenFlashesThenSoundsThenShakes() {
        let driver = makeDriver()
        screen.front = [a, b]
        driver.poll()
        _ = drain()

        screen.front = [b, a]
        driver.poll()
        XCTAssertEqual(drain(), feedback(on: b))
    }

    func testShakeOffLeavesTheFlashAndTheSound() {
        let driver = makeDriver { $0.shake = false }
        screen.front = [a, b]
        driver.poll()
        _ = drain()

        screen.front = [b, a]
        driver.poll()
        XCTAssertEqual(drain(), [.hug(b.bounds), .flash, .sound])
    }

    func testTheRingComesBackWithTheFullFeedback() {
        let driver = makeDriver()
        screen.front = [a]
        driver.poll()
        _ = drain()

        screen.front = []
        driver.poll()
        XCTAssertEqual(drain(), [.hide])

        // The same window as before the hide: still a focus change.
        screen.front = [a]
        driver.poll()
        XCTAssertEqual(drain(), feedback(on: a))
    }

    func testALaunchWithNoWindowKeepsTheFirstWindowSilent() {
        let driver = makeDriver()
        driver.poll()
        XCTAssertEqual(drain(), [.hide])

        screen.front = [a]
        driver.poll()
        XCTAssertEqual(drain(), [.hug(a.bounds), .flash])
    }

    // MARK: events

    func testMoveAndResizeFollowTheWindowWithoutFeedback() {
        let driver = makeDriver()
        screen.front = [a, b]
        driver.poll()
        _ = drain()

        var moved = a
        moved.bounds = CGRect(x: 30, y: 40, width: 640, height: 480)
        screen.front = [moved, b]
        for event in [WindowEvent.move, .resize] {
            events.send(event)
            XCTAssertEqual(drain(), [.hug(moved.bounds)], "\(event)")
        }
        XCTAssertTrue(clock.pending.isEmpty)
        withExtendedLifetime(driver) {}
    }

    /// FRONT and REORDER arrive before the z-order settles: the immediate
    /// resolve and the 16 ms one still see the old front, the 40 ms one sees
    /// the new front, and the 80 ms one must not repeat the feedback.
    func testASwitchIsResolvedAgainUntilTheOrderSettles() {
        for event in [WindowEvent.front, .reorder] {
            let driver = makeDriver()
            screen.front = [a, b]
            driver.poll()
            _ = drain()

            events.send(event)
            XCTAssertEqual(drain(), [.hug(a.bounds)], "\(event)")
            XCTAssertEqual(clock.pending.map(\.ms), [16, 40, 80], "\(event)")

            clock.advance(to: 16)
            XCTAssertEqual(drain(), [.hug(a.bounds)], "\(event)")

            screen.front = [b, a]
            clock.advance(to: 40)
            XCTAssertEqual(drain(), feedback(on: b), "\(event)")

            clock.advance(to: 80)
            XCTAssertEqual(drain(), [.hug(b.bounds)], "\(event)")
        }
    }

    func testPollAndFrontSubscribeTheWholeSnapshot() {
        let driver = makeDriver()
        screen.front = [a]
        driver.poll()
        XCTAssertEqual(events.requested, [[1]])

        // A window opened after launch.
        screen.front = [b, a]
        driver.poll()
        XCTAssertEqual(events.requested, [[1], [2, 1]])

        events.send(.front)
        XCTAssertEqual(events.requested.count, 3)
        clock.advance(to: 80)
        [WindowEvent.move, .resize, .reorder].forEach(events.send)
        clock.advance(to: 80)
        XCTAssertEqual(events.requested.count, 3)
    }

    // MARK: hot reload

    /// A reload in the middle of a flash must neither start a second one nor
    /// repeat the sound and the shake.
    func testAReloadKeepsTheRingOnItsWindowWithoutFeedback() {
        let driver = makeDriver()
        screen.front = [a, b]
        driver.poll()
        _ = drain()

        var reloaded = driver.config
        reloaded.effect = "cyber"
        reloaded.width = 8
        driver.config = reloaded
        XCTAssertEqual(drain(), [])
        driver.poll()
        XCTAssertEqual(drain(), [.hug(a.bounds)])
    }

    func testAReloadedExclusionMovesTheRingAtTheNextPass() {
        let driver = makeDriver()
        screen.front = [a, b]
        screen.bundleIDs = [100: "com.apple.calculator", 200: "com.apple.finder"]
        driver.poll()
        _ = drain()
        XCTAssertEqual(screen.lookups, 0, "no exclusion, no bundle-id lookup")

        driver.config.excludedApps = ["com.apple.calc*"]
        XCTAssertEqual(drain(), [])
        events.send(.move)
        XCTAssertEqual(drain(), feedback(on: b))
    }

    func testAReloadedMinSizeMovesTheRingAtTheNextPass() {
        let driver = makeDriver()
        screen.front = [a, b]
        driver.poll()
        _ = drain()

        driver.config.minSize = 350
        driver.poll()
        XCTAssertEqual(drain(), feedback(on: b))
    }
}
