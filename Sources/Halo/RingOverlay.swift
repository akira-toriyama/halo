import AppKit
import QuartzCore   // CACurrentMediaTime — line-pet animation clock
import Effects      // sill: drawLinePets / NSColor(HexColor)
import HaloCore

/// The ring on the screen: a transparent click-through window around the
/// hugged window, and what is drawn in it.
@MainActor
final class RingOverlay {
    let window = NSWindow(contentRect: .zero, styleMask: [.borderless],
                          backing: .buffered, defer: true)
    private var cfg = HaloConfig()
    private let fx = BorderFX()
    private let ring: RingView
    /// The ONE 30 Hz redraw heartbeat — pumps `ring.needsDisplay` while the
    /// border animates (rainbow / breathing / flash) OR line-pets orbit. Both
    /// ride a single wall clock in `RingView.draw`; this is just the cadence,
    /// not an animator (the math is sill's clockless `resolveBorder`).
    private var redrawTimer: Timer?

    init() {
        ring = RingView(config: cfg, fx: fx)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true               // click-through
        window.level = .floating
        window.hasShadow = false
        window.collectionBehavior = [.stationary, .ignoresCycle, .fullScreenAuxiliary]  // desktop-local (rides the Space slide)
        window.contentView = ring
    }

    func apply(_ c: HaloConfig) {
        cfg = c
        ring.cfg = c
        fx.configure(effectName: c.effect, glow: c.glow, width: c.width,
                     cycleSeconds: c.cycleSeconds, cycleColors: c.cycleColors,
                     minWidth: c.minWidth, maxWidth: c.maxWidth, baseColor: NSColor(c.color))
        ring.needsDisplay = true
        syncRedraw()
    }

    /// Put the ring around a window with these CG (y-down) bounds.
    func hug(_ bounds: CGRect) {
        let screenH = NSScreen.screens.first?.frame.height ?? 0      // CG (y-down) → Cocoa (y-up)
        window.setFrame(RingGeometry.overlayFrame(hugging: bounds, screenHeight: screenH),
                        display: true)
        if !window.isVisible { window.orderFrontRegardless() }
        ring.needsDisplay = true
    }

    func hide() { window.orderOut(nil) }

    func flash() {
        fx.flash()
        syncRedraw()
    }

    /// Start / stop the 30 Hz redraw heartbeat to match what's animating now
    /// (border cycle / breath / flash, or line-pets orbiting forever while
    /// configured). Called whenever the animated state can change: configure,
    /// focus flash. A static border with no pets parks the timer entirely.
    private func syncRedraw() {
        if fx.animating(at: CACurrentMediaTime()) || !cfg.linePets.isEmpty {
            startRedraw()
        } else {
            stopRedraw()
        }
    }

    private func startRedraw() {
        guard redrawTimer == nil else { return }
        // 30 Hz, .common so it keeps ticking during interaction. Self-stops in
        // the tick once nothing animates (the flash burst settles by wall-clock).
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.ring.needsDisplay = true
                if !(self.fx.animating(at: CACurrentMediaTime()) || !self.cfg.linePets.isEmpty) {
                    self.stopRedraw()
                }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        redrawTimer = t
    }

    private func stopRedraw() { redrawTimer?.invalidate(); redrawTimer = nil }
}

/// The rounded stroke. Reads its style live from BorderFX (color / width /
/// glow / cycle / flash), so all of facet's border effects apply.
final class RingView: NSView {
    var cfg: HaloConfig                 // var: swapped on hot-reload
    private let fx: BorderFX

    init(config: HaloConfig, fx: BorderFX) { self.cfg = config; self.fx = fx; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError("not used") }
    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let rect = RingGeometry.ringRect(in: bounds, pad: cfg.pad)
        guard rect.width > 0, rect.height > 0 else { return }
        let path = NSBezierPath(roundedRect: rect, xRadius: cfg.cornerRadius, yRadius: cfg.cornerRadius)
        // ONE wall-clock sample for the whole frame: the border color/width and
        // the pets below walk on the exact same `now` (the "one clock").
        let now = CACurrentMediaTime()
        let style = fx.sample(at: now)
        path.lineWidth = style.width
        let stroke = style.color
        stroke.setStroke()
        // Isolate the glow shadow to the ring stroke so it doesn't bloom
        // under the pets drawn next.
        NSGraphicsContext.saveGraphicsState()
        if fx.glowEnabled {
            let shadow = NSShadow()
            shadow.shadowColor = stroke
            shadow.shadowBlurRadius = max(6, style.width * 4)
            shadow.set()
        }
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()

        // Arcade pets orbiting the ring (opt-in via `line-pets`). They ride
        // the same `rect` the ring strokes, so they walk ON the border. The
        // shared sill drawing; halo owns only the rect + the redraw cadence
        // (BorderFX keeps its timer alive while pets are configured).
        if !cfg.linePets.isEmpty {
            drawLinePets(cfg.linePets, on: rect, now: now, scale: cfg.petScale,
                         speed: PetOrbit.speed(around: rect, lapSeconds: cfg.petLapSeconds))
        }
    }
}
