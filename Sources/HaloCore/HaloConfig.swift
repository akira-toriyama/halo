import CoreGraphics
import Glob
import Palette

// halo's settings, with the defaults it runs on. `HaloConfig+Spec.swift` says
// how `~/.config/halo/config.toml` fills them.
//
// `[border]` mirrors facet's, key for key and semantic for semantic, so the two
// feel the same.
//
// Pure: colors stay `HexColor` (sill's Palette vocabulary); the app
// materializes `NSColor` at the AppKit seam.
public struct HaloConfig: Sendable {
    // --- border theme ---
    public var effect: String       = "neon"     // off | neon | cyber | vapor | kawaii | rainbow | chomp | random
    public var glow: Bool           = true
    public var width: CGFloat       = 3
    public var colorCycleMs: Int    = 6000        // rainbow / cycle-colors / breath period
    /// `colorCycleMs` in the seconds that sill's border takes.
    public var cycleSeconds: CGFloat { CGFloat(colorCycleMs) / 1000 }
    public var cycleColors: Bool    = false       // loop a non-rainbow effect through its flash palette
    public var minWidth: CGFloat?   = nil         // set both min/max (max>min) → width breathes
    public var maxWidth: CGFloat?   = nil
    public var color: HexColor      = HexColor(0x39C5C8)   // resting color when effect = off

    // --- halo-specific geometry / scope ---
    public var cornerRadius: CGFloat = 10
    public var pad: CGFloat         = 4            // gap window edge → ring
    public var minSize: CGFloat     = 80          // ignore tiny popups
    /// `[exclude].apps` — bundle-id globs (family-shared shape; wand's
    /// grammar: `*` / `?`, e.g. "com.apple.finder", "*chrome*").
    public var excludedApps: [String] = []

    /// True when `bundleID` matches an `[exclude].apps` glob. The app
    /// resolves pid → bundle id (an `NSRunningApplication` lookup) and
    /// only when an exclusion is configured — see `RingDriver`.
    public func isExcluded(bundleID: String) -> Bool {
        excludedApps.contains { globMatch(bundleID, pattern: $0) }
    }

    // --- focus shake (moves the real window — needs Accessibility) ---
    public var shake: Bool             = true     // jiggle the focused window on focus change
    public var shakeAmplitude: CGFloat = 10       // peak horizontal swing (pt)
    public var shakeDurationMs: Double = 250      // total shake duration (ms)

    // --- focus sound (plays an audio cue on focus change — no permission) ---
    public var sound: String       = ""           // audio file path; empty = off
    public var soundVolume: Double  = 0.3          // 0…1

    // --- line-pets (arcade sprites orbiting the ring; opt-in, no permission) ---
    public var linePets: [LinePet]  = []          // e.g. "chomp, ghost"; empty = off
    public var petScale: CGFloat    = 1.5         // pet size ×multiplier (halo has no font-size to scale from)
    public var petLapSeconds: CGFloat = 8         // seconds to orbit the ring once — window-size-independent
                                                   // (constant pt/s would crawl on a big window, sprint on a small one)

    public init() {}
}
