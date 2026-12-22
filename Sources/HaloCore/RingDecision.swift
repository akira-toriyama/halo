import CoreGraphics

/// One thing the app does to the screen, the speaker or a window after a
/// resolve. The app performs a resolve's actions in the order given.
public enum RingAction: Sendable, Equatable {
    /// No window qualifies: take the ring off the screen.
    case hide
    /// Put the ring around a window with these CG (y-down) bounds.
    case hug(CGRect)
    case flash
    case sound
    case shake(pid: Int32, windowID: UInt32)
}

/// Decides, one resolve after another, what the ring does: hide, hug, and
/// the focus feedback (flash, sound, shake) when the focused window is not
/// the one of the previous resolve.
public struct RingDecision: Sendable {
    /// The window the ring is on; nil while it is hidden.
    public private(set) var windowID: UInt32?

    /// Gates the sound and the shake off the launch resolve: halo just
    /// started, nobody changed focus. Set by the first resolve that finds a
    /// window and never reset — gating on `windowID` instead would drop both
    /// after any transient defocus, since a hide clears it.
    private var didFirstResolve = false

    public init() {}

    /// `front` is `FocusResolver`'s pick, nil when no window qualifies.
    public mutating func resolved(_ front: WindowSnapshot?, shake: Bool) -> [RingAction] {
        guard let front else {
            windowID = nil
            return [.hide]
        }
        var actions: [RingAction] = [.hug(front.bounds)]
        if front.id != windowID {
            windowID = front.id
            actions.append(.flash)
            if didFirstResolve {
                actions.append(.sound)
                if shake { actions.append(.shake(pid: front.ownerPID, windowID: front.id)) }
            }
        }
        didFirstResolve = true
        return actions
    }
}
