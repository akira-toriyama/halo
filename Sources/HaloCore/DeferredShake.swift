import CoreGraphics

/// A shake held back because a mouse button was down when the focus changed. A
/// click that focuses a window should shake it, and the start of a drag must not:
/// the shake would pull the window off the pointer. Which one it is shows only
/// later, so the app asks again until the answer is not `.wait`.
public struct DeferredShake: Sendable {
    public enum Outcome: Sendable { case wait, shake, drop }

    /// The travel of the pointer, in points, past which the gesture is a drag.
    public static let dragThreshold: CGFloat = 6

    public let pid: Int32
    public let windowID: UInt32
    private let start: CGPoint

    /// `pointer` is where the pointer was when the focus changed.
    public init(pid: Int32, windowID: UInt32, pointer: CGPoint) {
        self.pid = pid
        self.windowID = windowID
        self.start = pointer
    }

    /// `buttons` has one bit for each button that is down now, whichever it is.
    public func outcome(buttons: Int, pointer: CGPoint) -> Outcome {
        // The release decides before the travel does: a pointer that moves on
        // right after a click is not a drag.
        if buttons == 0 { return .shake }
        return hypot(pointer.x - start.x, pointer.y - start.y) > Self.dragThreshold ? .drop : .wait
    }
}
