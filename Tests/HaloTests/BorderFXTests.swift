import AppKit
import QuartzCore
import XCTest
@testable import Halo

/// The flash burst across a config change: `configure` is what a hot reload
/// runs, and it may land in the middle of one.
@MainActor
final class BorderFXTests: XCTestCase {

    private func configure(_ fx: BorderFX, effect: String, width: CGFloat = 3) {
        fx.configure(effectName: effect, glow: true, width: width, cycleSeconds: 6, cycleColors: false,
                     minWidth: nil, maxWidth: nil, baseColor: .systemTeal)
    }

    func testAReloadDuringAFlashDoesNotCutIt() {
        let fx = BorderFX()
        configure(fx, effect: "neon")
        XCTAssertFalse(fx.animating(at: CACurrentMediaTime()), "neon is at rest between focus changes")

        fx.flash()
        let start = CACurrentMediaTime()
        configure(fx, effect: "cyber", width: 8)
        XCTAssertTrue(fx.animating(at: start + 0.05))
        XCTAssertGreaterThan(fx.sample(at: start + 0.05).width, 8, "the burst is wider than the new width")
        XCTAssertFalse(fx.animating(at: start + 1))
        XCTAssertEqual(fx.sample(at: start + 1).width, 8)
    }

    func testOffDoesNotFlash() {
        let fx = BorderFX()
        configure(fx, effect: "off")
        fx.flash()
        XCTAssertFalse(fx.animating(at: CACurrentMediaTime()))
    }
}
