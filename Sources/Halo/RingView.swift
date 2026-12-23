import AppKit
import Effects      // sill: EffectSpec
import HaloCore
import PaletteKit   // sill: pal, NSColor(HexColor)
import SwiftUI
import ThemeKitUI   // sill: AnimatedBorderView, LinePetsView

/// What the overlay shows: sill's animated border and its pets, on the line
/// that `RingGeometry` puts around the window. Both own their clocks, and both
/// stand still under Reduce Motion.
struct RingView: View {
    var config = HaloConfig()
    /// `config.effect`, resolved. nil draws the line in `config.color`.
    var effect: EffectSpec?
    /// Bump it to flash. The burst is the border's state, so a new `config` in
    /// the middle of one does not cut it.
    var flashToken = 0
    /// False takes the ring out of the view. In a window that is ordered out,
    /// the clock of a ring that moves would tick on, at up to a whole core.
    var isShown = false

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        if isShown { ring }
    }

    private var ring: some View {
        border
            // Here and not in the colour: the border strokes its line once more
            // for each layer of the glow, which would add up to a denser one.
            .opacity(effect == nil ? config.color.alpha : 1)
            .overlay {
                if !config.linePets.isEmpty {
                    LinePetsView(pets: config.linePets, inset: RingGeometry.glowPad - config.pad,
                                 scale: config.petScale, lapSeconds: config.petLapSeconds)
                }
            }
    }

    private var border: some View {
        let width = widths
        var border = AnimatedBorderView(
            palette: pal.with(primary: NSColor(HexColor(config.color.rgb))),
            effect: effect,
            in: RingLine(inset: width.lowerBound / 2, pad: config.pad, cornerRadius: config.cornerRadius),
            lineWidth: width.lowerBound,
            breathTo: width.upperBound,
            cycleSeconds: config.cycleSeconds,
            glow: config.glow ? .bloom : .none,
            flashToken: flashToken)
        border.cyclesColors = config.cycleColors
        border.glowsWithoutEffect = true
        return border
    }

    /// The widths that the line breathes between, equal when it does not. A
    /// width of 0 is a line of one pixel; sill would draw none.
    private var widths: ClosedRange<CGFloat> {
        let hairline = 1 / displayScale
        if effect != nil, let low = config.minWidth, let high = config.maxWidth, high > low {
            return max(low, hairline) ... max(high, hairline)
        }
        return max(config.width, hairline) ... max(config.width, hairline)
    }
}

/// The ring's line in the overlay. `AnimatedBorderView` cuts its light at its
/// own frame, so it fills the overlay, and the shape brings the line in.
private struct RingLine: Shape {
    /// What the border takes off its frame before it asks for the path.
    let inset: CGFloat
    let pad: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let ring = RingGeometry.ringRect(in: rect.insetBy(dx: -inset, dy: -inset), pad: pad)
        guard ring.width > 0, ring.height > 0 else { return Path() }
        // CGPath and not SwiftUI's rounded rectangle, which takes one radius for
        // both axes: each stops at half its side, so a radius past both ends in
        // an ellipse.
        return Path(CGPath(roundedRect: ring, cornerWidth: min(cornerRadius, ring.width / 2),
                           cornerHeight: min(cornerRadius, ring.height / 2), transform: nil))
    }
}
