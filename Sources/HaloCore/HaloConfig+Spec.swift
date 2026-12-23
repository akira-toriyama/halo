// HaloConfig+Spec — the one declaration of halo's `config.toml`. sill's
// `ConfigSchema` fills `HaloConfig` from it, reports what is wrong with the file,
// and emits the JSON Schema that taplo uses in the editor, so a key cannot be in
// one of them and missing from another. What a builder does with a value the key
// cannot hold is written in sill's `FieldBuilders.swift`.

import ConfigSchema
import Palette

extension HaloConfig {

    /// The user's config file, and the schema beside it. halo never writes the
    /// config itself.
    public static var file: ConfigFile<HaloConfig> {
        ConfigFile("~/.config/halo/config.toml", seed: HaloConfig(), spec: configSpec)
    }

    /// Computed, because a `Spec` holds closures and is not `Sendable`.
    public static var configSpec: ConfigSchema.Spec<HaloConfig> {
        ConfigSchema.Spec(title: "halo config.toml", sections: [
            .init("border", doc: "Active-window ring: effect palette + base color, glow, width, cycle, breath.", fields: [
                .string("effect", \.effect, domain: canonicalEffectNames, default: "neon",
                        doc: "Effect palette layered on the ring; unknown keeps default."),
                .bool("glow", \.glow, default: true, doc: "Soft outward glow under the stroke."),
                .number("width", \.width, min: 0, default: 3, doc: "Ring line width (points)."),
                .int("color-cycle-ms", \.colorCycleMs, min: 100, default: 6000,
                     doc: "Animation period (ms): rainbow hue rotation / cycle-colors / width breath."),
                .bool("cycle-colors", \.cycleColors, default: false,
                      doc: "Loop a non-rainbow effect through its own flash palette."),
                .number("min-width", \.minWidth, doc: "Width-breathing floor (set with max-width, max > min)."),
                .number("max-width", \.maxWidth, doc: "Width-breathing ceil."),
                // No domain: the grammar is open, and a list of the color names
                // would make the editor mark every `#rrggbb`.
                .string("color", \.color, default: "#39C5C8",
                        doc: "Resting color when effect = off (name or #RRGGBB).", parse: parseColorToken)
                    .hint { _ in "write a color name, #rgb, #rrggbb or #rrggbbaa" },
                .number("corner-radius", \.cornerRadius, min: 0, default: 10,
                        doc: "Ring corner radius (points)."),
                .number("pad", \.pad, min: 0, default: 4,
                        doc: "Gap between the window edge and the ring (points)."),
                .number("min-size", \.minSize, min: 0, default: 80,
                        doc: "Ignore windows smaller than this (drops tiny popups)."),
            ]),

            .init("exclude", doc: "Bundle IDs that never get a ring.", fields: [
                .strings("apps", \.excludedApps, default: [],
                         doc: "Bundle-id globs (`*` / `?`), e.g. \"com.apple.finder\", \"*chrome*\"; `[]` = none."),
            ]),

            .init("shake", doc: "Focus-shake: a quick horizontal jiggle of the focused window (needs Accessibility).", fields: [
                .bool("shake", \.shake, default: true, doc: "Jiggle the focused window on focus change."),
                .number("shake-amplitude", \.shakeAmplitude, min: 0, default: 10,
                        doc: "Peak horizontal swing (points)."),
                .number("shake-duration-ms", \.shakeDurationMs, min: 1, default: 250,
                        doc: "Total shake duration (ms)."),
            ]),

            .init("sound", doc: "Focus-sound: play a short audio cue on focus change (no permission).", fields: [
                .string("sound", \.sound, default: "",
                        doc: "Audio file path; empty = off. e.g. \"~/.local/share/sounds/window_focused.wav\"."),
                .number("sound-volume", \.soundVolume, min: 0, max: 1, default: 0.3,
                        doc: "Playback volume, 0.0 … 1.0."),
            ]),

            .init("pets", doc: "Line-pets: arcade sprites that orbit the ring (opt-in, no permission).", fields: [
                .enumerations("line-pets", \.linePets, default: [],
                              doc: "Pets orbiting the ring; `[]` = off. e.g. [\"chomp\", \"ghost\"]."),
                .number("pet-scale", \.petScale, min: 0.1, default: 1.5, doc: "Pet size multiplier."),
                .number("pet-lap-seconds", \.petLapSeconds, min: 0.5, default: 8,
                        doc: "Seconds for a pet to circle the window once."),
            ]),
        ])
    }
}
