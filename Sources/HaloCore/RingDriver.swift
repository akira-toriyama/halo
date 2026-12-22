import Foundation

/// The window-server notifications halo subscribes to. The raw value is the
/// SkyLight event code.
public enum WindowEvent: UInt32, Sendable, CaseIterable {
    case move    = 806
    case resize  = 807
    /// The window order changed inside one app.
    case reorder = 808
    /// Another app came to the front.
    case front   = 1508

    /// When to resolve again after this event, in ms. FRONT and REORDER fire
    /// BEFORE the window server's z-order settles, so the immediate resolve
    /// reads the OLD front and misses; the first re-resolve that sees the new
    /// one flashes. Without them the safety-net poll catches it, late.
    /// (JankyBorders defers ~50ms for this.)
    var settleDelaysMs: [Int] {
        switch self {
        case .front, .reorder: [16, 40, 80]
        case .move, .resize: []
        }
    }
}

/// Port: where window events come from.
@MainActor
public protocol WindowEventSource: AnyObject {
    /// Called on the main actor for every event.
    var onEvent: ((WindowEvent) -> Void)? { get set }
    /// Replaces the WHOLE set of windows that emit MOVE / RESIZE.
    func requestWindows(_ ids: [UInt32])
}

/// Port: what is on screen.
@MainActor
public protocol WindowSource {
    /// The on-screen normal windows, front to back.
    func windows() -> [WindowSnapshot]
    func bundleID(ofPID pid: Int32) -> String?
}

/// Turns window events and polls into `RingAction`s: takes one snapshot per
/// pass, subscribes its windows, resolves the focus over it, and hands
/// `perform` what `RingDecision` decided.
@MainActor
public final class RingDriver {
    /// Runs a closure on the main actor after a delay in ms.
    public typealias Scheduler = (_ ms: Int, _ body: @escaping @MainActor () -> Void) -> Void

    /// Read on every pass. A change performs nothing by itself: the next event
    /// or poll applies it, and a ring that stays on its window does not flash.
    public var config: HaloConfig
    /// Performs one action. Set it before the first event or poll.
    public var perform: (RingAction) -> Void = { _ in }

    private let events: any WindowEventSource
    private let windows: any WindowSource
    private let selfPID: Int32
    private let schedule: Scheduler
    private var decision = RingDecision()

    /// Takes over `events.onEvent`.
    public init(config: HaloConfig, events: any WindowEventSource, windows: any WindowSource,
                selfPID: Int32, schedule: @escaping Scheduler) {
        self.config = config
        self.events = events
        self.windows = windows
        self.selfPID = selfPID
        self.schedule = schedule
        events.onEvent = { [weak self] in self?.handle($0) }
    }

    /// The safety-net pass: subscribe the on-screen windows again and re-hug,
    /// so a window opened after launch starts emitting MOVE / RESIZE and a
    /// missed event cannot leave the ring stale.
    public func poll() { pass(trigger: "poll", resubscribe: true) }

    private func handle(_ event: WindowEvent) {
        if event != .move { log.debug("evt-\(event.rawValue)") }   // MOVE floods during a drag
        pass(trigger: "event-\(event.rawValue)", resubscribe: event == .front)
        for ms in event.settleDelaysMs {
            schedule(ms) { [weak self] in
                self?.pass(trigger: "event-\(event.rawValue)+\(ms)ms", resubscribe: false)
            }
        }
    }

    private func pass(trigger: String, resubscribe: Bool) {
        let t0 = ProcessInfo.processInfo.systemUptime
        let snapshot = windows.windows()
        let resolveMs = (ProcessInfo.processInfo.systemUptime - t0) * 1000
        if trigger == "poll" {
            log.debug(String(format: "resolve %.2fms (%d windows)", resolveMs, snapshot.count))
        }
        if resubscribe { events.requestWindows(snapshot.map(\.id)) }

        let front = FocusResolver.focused(in: snapshot, selfPID: selfPID, minSize: config.minSize,
                                          isExcluded: isExcluded)
        let previous = decision.windowID
        let actions = decision.resolved(front, shake: config.shake)
        if let id = decision.windowID, id != previous {
            log.debug(String(format: "focus → wid=%u via %@ (resolve %.2fms)", id, trigger, resolveMs))
        }
        actions.forEach(perform)
    }

    /// Looks the bundle id up only when an exclusion is configured: this runs
    /// on every MOVE of a drag.
    private func isExcluded(pid: Int32) -> Bool {
        guard !config.excludedApps.isEmpty else { return false }
        return config.isExcluded(bundleID: windows.bundleID(ofPID: pid) ?? "")
    }
}
