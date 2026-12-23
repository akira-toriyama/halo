import ConfigSchema // sill: ConfigFile — reads, checks and decodes config.toml
import FileWatch    // sill: FileWatcher — the config.toml hot-reload trigger
import Foundation
import HaloCore

// The app side of the driver.
//
// `HaloCore.RingDriver` decides what the ring does (which window, when to
// flash / sound / shake); BorderController performs it: `RingOverlay` hugs
// the window and flashes, focusSound and shake give the rest of the feedback.
//
// BorderController is the ONE owner of the config: it loads it, hot-reloads
// it when sill's `FileWatcher` reports a change to config.toml, and hands
// every tunable to driver / ring / shake / sound through `applyConfig`.
//
// @MainActor: every entry point (the driver, the timers) arrives on the main
// run loop; the timer / dispatch closures re-enter via
// `MainActor.assumeIsolated`, the family's pattern.

@MainActor
final class BorderController {
    private let file: ConfigFile<HaloConfig>
    private var cfg: HaloConfig
    private let driver: RingDriver
    private var safetyNet: Timer?
    private let ring = RingOverlay()
    private let shake = WindowShake()
    private let focusSound = FocusSound()
    /// Watches config.toml for the hot-reload. Armed at the end of `init`,
    /// right after the launch load, so a save made from then on is not
    /// missed; it lives as long as the controller (releasing it stops it).
    private var configWatcher: FileWatcher?

    /// The config as last applied (launch or hot-reload).
    var config: HaloConfig { cfg }

    init(events: any WindowEventSource, windows: any WindowSource,
         file: ConfigFile<HaloConfig> = HaloConfig.file) {
        self.file = file
        self.cfg = file.seed
        self.driver = RingDriver(
            config: file.seed, events: events, windows: windows,
            selfPID: ProcessInfo.processInfo.processIdentifier,
            schedule: { ms, body in
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(ms)) {
                    MainActor.assumeIsolated(body)
                }
            })

        driver.perform = { [weak self] in self?.perform($0) }
        if let config = readConfig() {
            applyConfig(config)
        } else {
            log.line("config: running on the defaults until the file is fixed")
            applyConfig(file.seed)
        }

        // FileWatcher follows the PATH: an in-place write, an editor's atomic
        // replace, a delete and re-create, a missing `~/.config/halo/` that
        // appears later and a symlinked config are all seen, and a sibling
        // written next to it (the schema sidecar) is not a change — each one
        // pinned by sill's FileWatcherTests. Its trailing debounce (150 ms by
        // default) hands `readConfig()` the file once the save has settled. The
        // transitions it traces are debug detail; the reload is the
        // operational line.
        let watcher = FileWatcher(path: file.path,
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

    /// Read config.toml, and say in the log what is wrong with it. nil when the
    /// file is refused as a whole: it cannot be read, or it is not TOML.
    private func readConfig() -> HaloConfig? {
        let load = file.load()
        for line in load.messages { log.line("config: \(line)") }
        return load.root
    }

    /// (Re)apply a config to driver / ring / shake / sound. One path for
    /// both launch and hot-reload, so every tunable lands the same way.
    private func applyConfig(_ c: HaloConfig) {
        cfg = c
        driver.config = c
        ring.apply(c)
        shake.amplitude = c.shakeAmplitude
        shake.durationMs = c.shakeDurationMs
        focusSound.configure(path: c.sound, volume: c.soundVolume)
    }

    /// Hot-reload: re-read + re-apply config.toml. `configWatcher` calls it
    /// once a change to the file has settled. A refused file changes nothing.
    func reloadConfig() {
        log.line("config changed → hot-reload")
        guard let config = readConfig() else {
            log.line("config: keeping the settings in use until the file is fixed")
            return
        }
        applyConfig(config)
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
            ring.hide()
        case .hug(let bounds):
            ring.hug(bounds)
        case .flash:
            ring.flash()
        case .sound:
            focusSound.play()
        case .shake(let pid, let windowID):
            shake.fire(pid: pid, wid: windowID)
        }
    }
}
