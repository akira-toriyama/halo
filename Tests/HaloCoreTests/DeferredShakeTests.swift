import XCTest
@testable import HaloCore

/// A focus change under a held mouse button: a click shakes when it ends, a drag
/// never does.
final class DeferredShakeTests: XCTestCase {

    private let shake = DeferredShake(pid: 1, windowID: 2, pointer: CGPoint(x: 100, y: 100))
    private let left = 1 << 0, right = 1 << 1, middle = 1 << 2

    func testAClickOfAnyButtonShakesWhenItEnds() {
        for button in [left, right, middle] {
            XCTAssertEqual(shake.outcome(buttons: button, pointer: CGPoint(x: 103, y: 104)), .wait)
            XCTAssertEqual(shake.outcome(buttons: 0, pointer: CGPoint(x: 103, y: 104)), .shake)
        }
    }

    func testADragOfAnyButtonDropsTheShake() {
        for button in [left, right, middle] {
            XCTAssertEqual(shake.outcome(buttons: button, pointer: CGPoint(x: 100, y: 107)), .drop)
        }
    }

    func testAPointerThatMovesOnAfterTheClickIsNotADrag() {
        XCTAssertEqual(shake.outcome(buttons: 0, pointer: CGPoint(x: 400, y: 100)), .shake)
    }
}
