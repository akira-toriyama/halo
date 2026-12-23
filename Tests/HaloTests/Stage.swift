import AppKit
import HaloCore
import SwiftUI
import ThemeKitUI
import XCTest
@testable import Halo

/// A `RingOverlay` far off the screen, and the pixels it draws. Points are the
/// overlay's own, y down from its top-left corner.
///
/// The view of the overlay is drawn in a window of the stage, where the test
/// says whether Reduce Motion is on: it is on on the hosted runner, and
/// SwiftUI's public environment cannot set it.
@MainActor
final class Stage {
    let overlay = RingOverlay()
    private let shown = OverlayShell(level: .floating, rootView: AnyView(EmptyView()))
    private let reduceMotion: Bool
    /// The size of the hugged window; the overlay is 24 pt larger on every side.
    let size: CGSize

    init(_ config: HaloConfig, size: CGSize = CGSize(width: 300, height: 200), reduceMotion: Bool = false) {
        self.size = size
        self.reduceMotion = reduceMotion
        apply(config)
        hug()
    }

    func apply(_ config: HaloConfig) { overlay.apply(config); sync() }
    func hug() { overlay.hug(CGRect(origin: CGPoint(x: -5000, y: 100), size: size)); sync() }
    func hide() { overlay.hide(); sync() }
    func flash() { overlay.flash(); sync() }

    /// In the order of `RingOverlay.hug`: the window first, then what it shows.
    private func sync() {
        if overlay.window.isVisible { shown.show(at: overlay.window.frame) } else { shown.hide() }
        shown.rootView = AnyView(overlay.ring.environment(\._accessibilityReduceMotion, reduceMotion))
    }

    func wait(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    /// What is drawn now, and when that was.
    func frame() -> Frame { Frame(of: shown.panel) }

    /// The frames of the next `seconds`.
    func film(_ seconds: TimeInterval) -> [Frame] {
        let end = Date().addingTimeInterval(seconds)
        var frames: [Frame] = []
        while Date() < end {
            frames.append(frame())
            wait(0.01)
        }
        return frames
    }
}

/// One picture of the overlay: premultiplied sRGB.
struct Frame {
    let time = Date()
    let points: CGSize
    let w: Int, h: Int
    let px: [UInt8]
    var scale: CGFloat { CGFloat(w) / points.width }

    /// What a window shows now, on the screen or off it.
    @MainActor
    init(of window: NSWindow) {
        let view = window.contentView!
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        self.init(rep.cgImage!, points: view.bounds.size)
    }

    init(_ image: CGImage, points: CGSize) {
        let (w, h) = (image.width, image.height)
        self.init(points: points, w: w, h: h) {
            $0.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
    }

    /// `draw` gets a context of w × h pixels, y up.
    init(points: CGSize, w: Int, h: Int, draw: (CGContext) -> Void) {
        self.points = points; self.w = w; self.h = h
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        buf.withUnsafeMutableBytes { raw in
            draw(CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                           space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!)
        }
        px = buf
    }

    /// `[r, g, b, a]` of the pixel that holds a point.
    func at(_ x: CGFloat, _ y: CGFloat) -> [Int] {
        let i = (min(h - 1, Int(y * scale)) * w + min(w - 1, Int(x * scale))) * 4
        return px[i ..< i + 4].map(Int.init)
    }

    /// The line where it crosses the middle of the left side: its colour, its
    /// centre and its width in points. Only for a ring without its glow.
    var line: (rgb: UInt32, centre: CGFloat, width: CGFloat) {
        let y = points.height / 2
        let across = (0 ..< Int(60 * scale)).map { at((CGFloat($0) + 0.5) / scale, y) }
        let held = across.map { CGFloat($0[3]) / 255 }
        let sum = held.reduce(0, +)
        let centre = zip(held.indices, held).reduce(0) { $0 + (CGFloat($1.0) + 0.5) * $1.1 } / max(sum, 0.001)
        let c = across.max { $0[3] < $1[3] }!
        return (UInt32(c[0] << 16 | c[1] << 8 | c[2]), centre / scale, sum / scale)
    }

    /// The largest difference of a channel anywhere, of 255.
    func difference(from other: Frame) -> Int {
        guard px.count == other.px.count else { return 255 }
        guard px != other.px else { return 0 }
        return px.withUnsafeBufferPointer { a in
            other.px.withUnsafeBufferPointer { b in
                var most = 0, i = 0
                while i < a.count { most = max(most, abs(Int(a[i]) - Int(b[i]))); i += 1 }
                return most
            }
        }
    }

    /// Whether the line has this colour. A bitmap in the display's colour space
    /// comes back to sRGB a few values off.
    func isLine(_ rgb: UInt32, within tolerance: Int = 14) -> Bool {
        let c = line.rgb
        return [16, 8, 0].allSatisfy { abs(Int((c >> $0) & 0xFF) - Int((rgb >> $0) & 0xFF)) <= tolerance }
    }

    /// The pixels that match, in points.
    func pixels(where matches: ([Int]) -> Bool) -> [CGPoint] {
        px.withUnsafeBufferPointer { p in
            var found: [CGPoint] = [], i = 0
            while i < p.count {
                if p[i + 3] > 20, matches([Int(p[i]), Int(p[i + 1]), Int(p[i + 2]), Int(p[i + 3])]) {
                    found.append(CGPoint(x: (CGFloat(i / 4 % w) + 0.5) / scale, y: (CGFloat(i / 4 / w) + 0.5) / scale))
                }
                i += 4
            }
            return found
        }
    }

    /// How far along the ring the pixels that match sit, clockwise from its top
    /// left corner, 0..<1; nil when none does. `inset` is from the overlay's
    /// edge to the ring.
    func lap(inset: CGFloat, where matches: ([Int]) -> Bool) -> CGFloat? {
        let ring = CGSize(width: points.width - 2 * inset, height: points.height - 2 * inset)
        let around = 2 * (ring.width + ring.height)
        var s: CGFloat = 0, c: CGFloat = 0
        for p in pixels(where: matches) {
            let x = p.x - inset, y = p.y - inset
            // The nearest side decides.
            let sides = [(abs(y), x), (abs(ring.width - x), ring.width + y),
                         (abs(ring.height - y), 2 * ring.width + ring.height - x), (abs(x), around - y)]
            let turn = 2 * .pi * sides.min { $0.0 < $1.0 }!.1 / around
            s += sin(turn); c += cos(turn)
        }
        guard s != 0 || c != 0 else { return nil }
        let turn = atan2(s, c) / (2 * .pi)
        return turn < 0 ? turn + 1 : turn
    }
}
