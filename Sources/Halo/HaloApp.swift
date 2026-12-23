import AppKit
import ApplicationServices
import CLIKit
import HaloCore

// halo — active-window border. Entry point + lifecycle.
//
// `@main enum HaloApp` — NOT top-level `main.swift`: the enum form keeps
// `@testable import Halo` possible without launching the agent (the
// family's shape — perch / wand / chord / glance). The file is named
// after the type, not `Main.swift`: a case-only rename of main.swift
// fails `git checkout` on a case-insensitive APFS checkout (measured on
// capsule's worktree, 2026-09-03).
//
// CLI surface. halo is config-driven — `~/.config/halo/config.toml`
// (hot-reloaded on save) is the entire control plane; there is no runtime
// control CLI. The command line is one CLIKit grammar (`HaloCLI`):
// `halo config --emit-schema`, plus the `--help` / `-h` and `--version` /
// `-V` every family tool has. CLIKit rejects any other argument with exit 2
// and one `halo: …` line on stderr, instead of halo launching anyway having
// ignored it. A normal agent launch (`open Halo.app`, brew services,
// LaunchAgent) passes no argv, so `dispatch` returns nil and the agent runs.
@main
enum HaloApp {
    @MainActor
    static func main() {
        let argv = Array(CommandLine.arguments.dropFirst())
        if let outcome = CLIKit.dispatch(argv, HaloCLI.grammar(version: version)) {
            CLIKit.finish(outcome)
        }

        // Refresh the taplo schema sidecar next to the user config so editor
        // completion/validation just works (idempotent; writes only on change,
        // and the config watcher ignores a sibling of config.toml, so no
        // hot-reload churn). Best-effort — never blocks start.
        do {
            try HaloConfig.file.installSchema()
        } catch {
            log.line("config: cannot write the schema for the editor: \(error.localizedDescription)")
        }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)        // LSUIElement: agent, no Dock icon
        // NSApp holds its delegate weakly: keep it alive for the whole run
        // by contract, not by the optimizer's ordering of the last release.
        withExtendedLifetime(HaloDelegate()) { delegate in
            app.delegate = delegate
            app.run()
        }
    }

    /// The marketing version (`CFBundleShortVersionString`) that package.sh
    /// and the Homebrew formula stamp into Halo.app from the release tag. A
    /// binary run outside the bundle (`.build/…/halo`) has no Info.plist, so
    /// it says it is a development build instead of a stale number — facet's
    /// `--version` reads the same key the same way.
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "(development build)"
    }
}

// An LSUIElement agent (no Dock icon, never steals focus). It opens a
// dedicated window-event connection, then keeps a transparent ring hugged
// to whatever window is frontmost. Config is owned by BorderController
// (loaded there, hot-reloaded there); the delegate only wires the seam.
@MainActor
final class HaloDelegate: NSObject, NSApplicationDelegate {
    private let events = WindowServerEvents()
    private var border: BorderController!

    func applicationDidFinishLaunching(_ note: Notification) {
        log.line("halo up (verbose=\(log.debugEnabled))")

        border = BorderController(events: events, windows: WindowList())

        // The ring itself is read-only, but focus-shake MOVES the focused
        // window via AX, which needs Accessibility. Prompt only when the
        // feature is on — `shake = false` keeps halo permission-free.
        if border.config.shake,
           !AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) {
            log.line("focus-shake needs Accessibility — grant halo in System Settings → "
                + "Privacy & Security → Accessibility, then restart (or set shake = false)")
        }

        guard events.start() else {
            log.line("‼️ could not start the window-event seam — exiting")
            NSApp.terminate(nil); return
        }
        border.start()
    }
}
