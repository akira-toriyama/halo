import AppKit
import QuartzCore   // CACurrentMediaTime — line-pet animation clock
import Effects      // sill: drawLinePets / LinePet / NSColor(HexColor)
import FileWatch    // sill: FileWatcher — the config.toml hot-reload trigger
import HaloCore

// The ring overlay + the app side of its driver.
//
// `HaloCore.RingDriver` decides what the ring does (which window, when to
// flash / sound / shake); BorderController performs it: a transparent
// click-through overlay hugs the window, and fx / focusSound / shake give the
// feedback. The ring's look (color / width / glow / cycle / flash) is owned
// by BorderFX — halo's local animator over sill's shared effect catalog
// (`Effects.EffectSpec`). The overlay ↔ ring arithmetic is
// `HaloCore.RingGeometry`.
//
// BorderController is the ONE owner of the config: it loads it, hot-reloads
// it when sill's `FileWatcher` reports a change to config.toml, and hands
// every tunable to driver / fx / shake / ring / sound through `applyConfig`.
//
// @MainActor: every entry point (the driver, the timers) arrives on the main
// run loop; the timer / dispatch closures re-enter via
// `MainActor.assumeIsolated`, the family's pattern (facet's BorderFX).

@MainActor
final class BorderController {
    private var cfg: HaloConfig
    private let driver: RingDriver
    private var safetyNet: Timer?
    private let overlay = NSWindow(contentRect: .zero, styleMask: [.borderless],
                                   backing: .buffered, defer: true)
    private let fx = BorderFX()
    private let shake = WindowShake()
    private let focusSound = FocusSound()
    private let ring: RingView
    /// Watches config.toml for the hot-reload. Armed at the end of `init`,
    /// right after the launch load, so a save made from then on is not
    /// missed; it lives as long as the controller (releasing it stops it).
    private var configWatcher: FileWatcher?
    /// The ONE 30 Hz redraw heartbeat — pumps `ring.needsDisplay` while the
    /// border animates (rainbow / breathing / flash) OR line-pets orbit. Both
    /// ride a single wall clock in `RingView.draw`; this is just the cadence,
    /// not an animator (the math is sill's clockless `resolveBorder`).
    private var redrawTimer: Timer?

    /// The config as last applied (launch or hot-reload).
    var config: HaloConfig { cfg }

    init(events: any WindowEventSource, windows: any WindowSource) {
        let config = HaloConfig.load()
        self.cfg = config
        self.driver = RingDriver(
            config: config, events: events, windows: windows,
            selfPID: ProcessInfo.processInfo.processIdentifier,
            schedule: { ms, body in
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(ms)) {
                    MainActor.assumeIsolated(body)
                }
            })
        self.ring = RingView(config: config, fx: fx)
        overlay.isOpaque = false
        overlay.backgroundColor = .clear
        overlay.ignoresMouseEvents = true               // click-through
        overlay.level = .floating
        overlay.hasShadow = false
        overlay.collectionBehavior = [.stationary, .ignoresCycle, .fullScreenAuxiliary]  // desktop-local (rides the Space slide)
        overlay.contentView = ring

        driver.perform = { [weak self] in self?.perform($0) }
        applyConfig(config)

        // FileWatcher follows the PATH: an in-place write, an editor's atomic
        // replace, a delete and re-create, a missing `~/.config/halo/` that
        // appears later and a symlinked config are all seen, and a sibling
        // written next to it (the schema sidecar) is not a change — each one
        // pinned by sill's FileWatcherTests. Its trailing debounce (150 ms by
        // default) hands `load()` the file once the save has settled. The
        // transitions it traces are debug detail; the reload is the
        // operational line.
        let watcher = FileWatcher(path: HaloConfig.configFilePath,
                                  trace: { log.debug("config watch: \($0)") }) { [weak self] in
            self?.reloadConfig()
        }
        watcher.start()
        configWatcher = watcher
    }

    /// First resolve + the safety-net timer (yabai-style). The live, smooth
    /// tracking comes from the ~5ms events, not from this.
    func start() {
        driver.poll()
        let timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.driver.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        safetyNet = timer
    }

    /// (Re)apply a config to driver / fx / shake / ring / sound. One path for
    /// both launch and hot-reload, so every tunable lands the same way.
    private func applyConfig(_ c: HaloConfig) {
        cfg = c
        driver.config = c
        ring.cfg = c
        shake.amplitude = c.shakeAmplitude
        shake.durationMs = c.shakeDurationMs
        fx.configure(effectName: c.effect, glow: c.glow, width: c.width,
                     cycleSeconds: c.cycleSeconds, cycleColors: c.cycleColors,
                     minWidth: c.minWidth, maxWidth: c.maxWidth, baseColor: NSColor(c.color))
        focusSound.configure(path: c.sound, volume: c.soundVolume)
        ring.needsDisplay = true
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

    /// Hot-reload: re-read + re-apply config.toml. `configWatcher` calls it
    /// once a change to the file has settled.
    private func reloadConfig() {
        log.line("config changed → hot-reload")
        applyConfig(HaloConfig.load())
        // If shake was just turned on but Accessibility isn't granted,
        // fire() would silently no-op — say so (grant takes effect live,
        // no restart, since fire() re-checks trust each time).
        if cfg.shake && !WindowShake.trusted {
            log.line("shake is on but Accessibility isn't granted — enable halo in "
                + "System Settings → Privacy & Security → Accessibility (no restart needed)")
        }
    }

    private func perform(_ action: RingAction) {
        switch action {
        case .hide:
            overlay.orderOut(nil)
        case .hug(let bounds):
            let screenH = NSScreen.screens.first?.frame.height ?? 0      // CG (y-down) → Cocoa (y-up)
            overlay.setFrame(RingGeometry.overlayFrame(hugging: bounds, screenHeight: screenH),
                             display: true)
            if !overlay.isVisible { overlay.orderFrontRegardless() }
            ring.needsDisplay = true
        case .flash:
            fx.flash()
            syncRedraw()
        case .sound:
            focusSound.play()
        case .shake(let pid, let windowID):
            shake.fire(pid: pid, wid: windowID)
        }
    }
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
