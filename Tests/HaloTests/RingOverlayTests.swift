import AppKit
import Effects
import HaloCore
import XCTest
@testable import Halo

/// What the ring looks like and how it moves, read from the pixels: each test
/// holds a row of docs/capabilities.md, whatever draws the ring.
@MainActor
final class RingOverlayTests: XCTestCase {

    /// The defaults but for the glow, which would hide the edges of the line.
    private func config(_ change: (inout HaloConfig) -> Void = { _ in }) -> HaloConfig {
        var c = HaloConfig()
        c.glow = false
        change(&c)
        return c
    }

    // MARK: - The line

    /// The ring is the stroke of a rounded rectangle `pad` outside the window,
    /// with circular corners, in `color` when there is no effect.
    func testTheLineIsAStrokedRoundedRectangle() {
        let cases: [(pad: CGFloat, width: CGFloat, radius: CGFloat, rgb: UInt32, alpha: Double)] = [
            (4, 3, 10, 0x39C5C8, 1), (0, 8, 0, 0xFF2D95, 1), (10, 1, 80, 0xFFFFFF, 1), (4, 6, 500, 0x00FF00, 1),
            (4, 6, 10, 0xFF2D95, 0.5),
        ]
        for k in cases {
            let drawn = Stage(config {
                $0.effect = "off"; $0.color = HexColor(k.rgb, k.alpha)
                $0.pad = k.pad; $0.width = k.width; $0.cornerRadius = k.radius
            }).frame()
            let want = Frame(points: drawn.points, w: drawn.w, h: drawn.h) { ctx in
                ctx.scaleBy(x: drawn.scale, y: drawn.scale)
                NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
                defer { NSGraphicsContext.current = nil }
                let c = HexColor(k.rgb)
                NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: k.alpha).setStroke()
                let path = NSBezierPath(
                    roundedRect: CGRect(origin: .zero, size: drawn.points).insetBy(dx: 24 - k.pad, dy: 24 - k.pad),
                    xRadius: k.radius, yRadius: k.radius)
                path.lineWidth = k.width
                path.stroke()
            }
            XCTAssertEqual(drawn.line.centre, want.line.centre, accuracy: 0.05, "\(k)")
            XCTAssertEqual(drawn.line.width, want.line.width, accuracy: 0.1, "\(k)")
            // The renderers smooth a curved edge differently: up to 26 apart
            // at 2x, and 36 at 1x.
            XCTAssertLessThanOrEqual(drawn.difference(from: want), 48, "\(k)")
        }
    }

    func testAZeroWidthDrawsAHairline() {
        for effect in ["off", "neon"] {
            let stage = Stage(config { $0.effect = effect; $0.width = 0 })
            let f = stage.frame()
            XCTAssertEqual(f.line.width, 1 / f.scale, accuracy: 0.3 / f.scale, effect)
            XCTAssertEqual(f.line.centre, 20, accuracy: 0.5, effect)
        }
    }

    func testGlowPutsLightOutsideTheLine() {
        for effect in ["off", "neon"] {
            for (glow, pad) in [(true, 4.0), (false, 4.0)] {
                let f = Stage(config { $0.effect = effect; $0.glow = glow; $0.pad = pad }).frame()
                let light = f.at(24 - pad - 1.5 - 3, f.points.height / 2)
                if glow { XCTAssertGreaterThan(light[3], 15, effect) } else { XCTAssertEqual(light[3], 0, effect) }
            }
        }
    }

    // MARK: - The effects

    func testEveryEffectRestsOnItsOwnColour() throws {
        for name in canonicalEffectNames where !["random", "off", "rainbow"].contains(name) {
            let spec = try XCTUnwrap(borderEffectFor(name))
            let f = Stage(config { $0.effect = name }).frame()
            XCTAssertTrue(f.isLine(spec.steady), "\(name): \(String(f.line.rgb, radix: 16))")
        }
    }

    /// `random` picks when a config is applied, not when something is drawn.
    func testRandomPicksOncePerConfig() {
        let steady = canonicalEffectNames.filter { !["rainbow", "random"].contains($0) }.compactMap(borderEffectFor)
        let random = config { $0.effect = "random" }
        let stage = Stage(random)
        var seen: Set<UInt32> = []
        let rests: (Frame) -> UInt32? = { f in steady.first { f.isLine($0.steady, within: 6) }?.steady }
        for _ in 0 ..< 12 {
            stage.apply(random)
            stage.wait(0.02)
            guard stage.overlay.ring.effect?.cycles == false, let first = rests(stage.frame()) else { continue }
            stage.flash()
            stage.wait(0.25)
            // A host that stalls draws the last blink for longer.
            for _ in 0 ..< 60 where stage.frame().line.width > 3.2 { stage.wait(0.05) }
            XCTAssertEqual(rests(stage.frame()), first)
            seen.insert(first)
        }
        XCTAssertGreaterThan(seen.count, 2)
    }

    /// One turn of the hue takes `color-cycle-ms`.
    func testRainbowTurnsOncePerCycle() {
        let stage = Stage(config { $0.effect = "rainbow"; $0.colorCycleMs = 4000 })
        func hue(_ f: Frame) -> Double {
            let c = HexColor(f.line.rgb)
            return Double(NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1).hueComponent)
        }
        stage.wait(0.2)
        let a = stage.frame()
        stage.wait(1)
        let b = stage.frame()
        let turned = (hue(b) - hue(a) + 1).truncatingRemainder(dividingBy: 1)
        XCTAssertEqual(turned, b.time.timeIntervalSince(a.time) / 4, accuracy: 0.08)
    }

    func testCycleColoursLoopsAnEffectAndItRestsWithout() {
        for cycles in [true, false] {
            let stage = Stage(config { $0.effect = "neon"; $0.cycleColors = cycles; $0.colorCycleMs = 2000 })
            stage.wait(0.2)
            let seen = Set(stage.film(0.5).map(\.line.rgb))
            if cycles { XCTAssertGreaterThan(seen.count, 3) } else { XCTAssertEqual(seen.count, 1) }
        }
    }

    func testTheWidthBreathesBetweenItsBounds() {
        let breath = config { $0.minWidth = 2; $0.maxWidth = 8; $0.colorCycleMs = 1000 }
        let widths = Stage(breath).film(3.3).map(\.line.width)
        XCTAssertEqual(widths.min()!, 2, accuracy: 0.8)
        XCTAssertEqual(widths.max()!, 8, accuracy: 0.8)
    }

    /// Anything but two bounds in order, and an effect, leaves the width alone.
    func testTheWidthStandsStillOtherwise() {
        let still: [(inout HaloConfig) -> Void] = [
            { $0.maxWidth = 8 },
            { $0.minWidth = 1 },
            { $0.minWidth = 8; $0.maxWidth = 2 },
            { $0.minWidth = 2; $0.maxWidth = 8; $0.effect = "off" },
        ]
        for change in still {
            let stage = Stage(config { $0.width = 4; $0.colorCycleMs = 1000; change(&$0) })
            stage.wait(0.1)
            for f in stage.film(0.4) { XCTAssertEqual(f.line.width, 4, accuracy: 0.1) }
        }
    }

    // MARK: - The flash

    /// Film a flash that shows a blink on a line of `width`. A host that stalls
    /// for the 167 ms of a flash shows none of it, so up to five are filmed,
    /// each on the stage that `ready` sets.
    private func filmAFlash(width: CGFloat = 4.5, during change: (Stage) -> Void = { _ in },
                            ready: () -> Stage) -> [Frame] {
        for _ in 0 ..< 5 {
            let stage = ready()
            stage.flash()
            change(stage)
            var frames = stage.film(0.5)
            // The hosted runner has held the last blink for longer than that.
            let deadline = Date().addingTimeInterval(3)
            while let last = frames.last, abs(last.line.width - width) < 0.2, Date() < deadline {
                frames += stage.film(0.1)
            }
            if frames.contains(where: { f in
                abs(f.line.width - width) < 0.2 && EffectSpec.neon.flash.contains { f.isLine($0) }
            }) { return frames }
        }
        XCTFail("no blink on a line of \(width) pt in five flashes")
        return []
    }

    func testAFlashBlinksThroughThePaletteAndSettles() {
        let stage = Stage(config())
        let frames = filmAFlash { stage }
        for f in frames where abs(f.line.width - 3) > 0.1 {
            XCTAssertEqual(f.line.width, 4.5, accuracy: 0.1)
            XCTAssertTrue(EffectSpec.neon.flash.contains { f.isLine($0) }, String(f.line.rgb, radix: 16))
        }
        XCTAssertEqual(frames.last?.line.width ?? 0, 3, accuracy: 0.1)
        XCTAssertTrue(frames.last?.isLine(EffectSpec.neon.steady) ?? false)
    }

    func testOffDoesNotFlash() {
        let stage = Stage(config { $0.effect = "off" })
        let calm = stage.frame()
        stage.flash()
        for f in stage.film(0.3) { XCTAssertEqual(f.difference(from: calm), 0) }
    }

    /// `apply` is what a hot reload runs, and it may land in the middle of one.
    func testAReloadDuringAFlashDoesNotCutIt() {
        let stage = Stage(config())
        let wide = config { $0.effect = "cyber"; $0.width = 8 }
        let frames = filmAFlash(width: 9.5, during: { $0.apply(wide) }) {
            stage.apply(config())
            stage.wait(0.1)
            return stage
        }
        XCTAssertEqual(frames.last?.line.width ?? 0, 8, accuracy: 0.1)
        XCTAssertTrue(frames.last?.isLine(EffectSpec.cyber.steady) ?? false)
    }

    /// The driver hugs and flashes in one turn, at launch and when the ring
    /// comes back. On the overlay's own window, since the order in which it
    /// shows the window and the ring decides whether the flash is cut.
    func testTheRingFlashesInFullAsItAppears() throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "this Mac shows no flash")
        var overlay = RingOverlay()
        /// From the first frame of the flash to the last, the longest of three.
        /// It takes 167 ms, and a host that stalls hides an end of it, or draws
        /// its last frame for longer.
        func longestFlash(ready: () -> Void) -> TimeInterval {
            (0 ..< 3).map { _ in
                ready()
                overlay.hug(CGRect(x: -5000, y: 100, width: 300, height: 200))
                overlay.flash()
                var wide: [Date] = []
                let end = Date().addingTimeInterval(0.4)
                while Date() < end {
                    let frame = Frame(of: overlay.window)
                    if frame.line.width > 4 { wide.append(frame.time) }
                    RunLoop.main.run(until: Date().addingTimeInterval(0.01))
                }
                return wide.last.map { $0.timeIntervalSince(wide[0]) } ?? 0
            }.max()!
        }
        let launch = longestFlash {
            overlay.hide()
            overlay = RingOverlay()
            overlay.apply(config())
        }
        XCTAssertGreaterThan(launch, 0.12)
        let back = longestFlash {
            overlay.hide()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertGreaterThan(back, 0.12)
        overlay.hide()
    }

    // MARK: - Reduce Motion

    /// macOS asks for less motion: the ring stays, and nothing on it moves.
    func testReduceMotionHoldsTheRingStill() {
        let moving: [(String, (inout HaloConfig) -> Void)] = [
            ("rainbow", { $0.effect = "rainbow" }),
            ("cycle-colors", { $0.cycleColors = true }),
            ("breath", { $0.minWidth = 2; $0.maxWidth = 8 }),
            ("pets", { $0.linePets = [.chomp, .ghost] }),
        ]
        for (what, change) in moving {
            let stage = Stage(config { $0.colorCycleMs = 1000; change(&$0) }, reduceMotion: true)
            stage.wait(0.1)
            let calm = stage.frame()
            XCTAssertGreaterThan(calm.line.width, 1.5, what)
            stage.flash()
            for f in stage.film(0.3) { XCTAssertEqual(f.difference(from: calm), 0, what) }
        }
    }

    // MARK: - The pets

    private func isChomp(_ p: [Int]) -> Bool { p[3] > 250 && p[0] > 200 && p[1] > 180 && p[2] < 90 }
    private func isGhost(_ p: [Int]) -> Bool { p[3] > 250 && p[0] > 200 && p[1] < 60 && p[2] < 60 }

    /// One lap takes `pet-lap-seconds` whatever the size of the window, and the
    /// pets keep their order and their distance.
    func testPetsLapTheRingInTheirTime() throws {
        for size in [CGSize(width: 300, height: 200), CGSize(width: 700, height: 300)] {
            let stage = Stage(config { $0.linePets = [.chomp, .ghost]; $0.petLapSeconds = 4 }, size: size)
            let around = 2 * (size.width + size.height + 16)
            stage.wait(0.8)                                   // both past the first corner
            let a = stage.frame()
            stage.wait(0.8)
            let b = stage.frame()
            let chomp = try [a, b].map { try XCTUnwrap($0.lap(inset: 20, where: isChomp)) }
            let gone = (chomp[1] - chomp[0] + 1).truncatingRemainder(dividingBy: 1)
            XCTAssertEqual(Double(gone), b.time.timeIntervalSince(a.time) / 4, accuracy: 0.03, "\(size)")
            let ghost = try XCTUnwrap(b.lap(inset: 20, where: isGhost))
            let behind = (chomp[1] - ghost + 1).truncatingRemainder(dividingBy: 1) * around
            XCTAssertEqual(behind, 24 * 1.5, accuracy: 6, "\(size)")
        }
    }

    /// Chomp covers the line where it walks, and has no light of its own.
    func testPetsAreDrawnOverTheLine() {
        let f = Stage(config { $0.glow = true; $0.linePets = [.chomp] }).frame()
        let ring = CGRect(origin: .zero, size: f.points).insetBy(dx: 20, dy: 20)
        let yellow = f.pixels(where: isChomp)
        let covers = yellow.filter { !ring.insetBy(dx: 1, dy: 1).contains($0) && ring.insetBy(dx: -1, dy: -1).contains($0) }
        XCTAssertGreaterThan(covers.count, 5)
        XCTAssertEqual(yellow.map(\.y).reduce(0, +) / CGFloat(max(yellow.count, 1)), ring.minY, accuracy: 1)
        // The line and its light are blue.
        let light = f.pixels { $0[3] < 200 && $0[0] > $0[2] + 10 }
        XCTAssertLessThan(light.count, yellow.count / 10)
    }

    // MARK: - The window

    func testTheOverlayOnlyShows() {
        let w = RingOverlay().window
        XCTAssertTrue(w.ignoresMouseEvents)
        XCTAssertFalse(w.canBecomeKey)
        XCTAssertFalse(w.canBecomeMain)
        XCTAssertFalse(w.isOpaque)
        XCTAssertFalse(w.hasShadow)
        XCTAssertEqual(w.level, .floating)
        XCTAssertEqual(w.collectionBehavior, [.stationary, .ignoresCycle, .fullScreenAuxiliary])
    }

    func testTheOverlayFollowsAndHides() {
        let overlay = RingOverlay()
        let primary = NSScreen.screens[0].frame.height
        for bounds in [CGRect(x: -5000, y: 100, width: 300, height: 200), CGRect(x: -4900, y: -40, width: 500, height: 90)] {
            overlay.hug(bounds)
            XCTAssertTrue(overlay.window.isVisible)
            XCTAssertFalse(overlay.window.isKeyWindow)
            XCTAssertEqual(overlay.window.frame, RingGeometry.overlayFrame(hugging: bounds, screenHeight: primary))
        }
        overlay.hide()
        XCTAssertFalse(overlay.window.isVisible)
    }

    /// A move must not raise the ring over another floating window again.
    func testAMoveDoesNotRaiseTheOverlay() throws {
        let overlay = RingOverlay()
        overlay.hug(CGRect(x: -5000, y: 100, width: 300, height: 200))
        let above = NSWindow(contentRect: CGRect(x: -5000, y: 100, width: 100, height: 100), styleMask: [.borderless],
                             backing: .buffered, defer: false)
        above.isReleasedWhenClosed = false
        above.level = .floating
        above.orderFrontRegardless()
        defer { above.orderOut(nil); overlay.hide() }
        overlay.hug(CGRect(x: -4990, y: 110, width: 300, height: 200))
        // Front to back.
        let order = try XCTUnwrap(NSWindow.windowNumbers()).map(\.intValue)
        let numbers = [above.windowNumber, overlay.window.windowNumber]
        XCTAssertEqual(order.filter(numbers.contains), numbers)
    }

    /// Pets never rest, but a ring that is not on the screen must.
    func testAHiddenRingCostsNothing() {
        let stage = Stage(config { $0.linePets = [.chomp] })
        stage.wait(0.2)
        stage.hide()
        stage.wait(0.2)
        let (cpu, from) = (clock(), Date())
        stage.wait(0.6)
        let share = Double(clock() - cpu) / Double(CLOCKS_PER_SEC) / Date().timeIntervalSince(from)
        XCTAssertLessThan(share, 0.1, "of a core")
    }
}
