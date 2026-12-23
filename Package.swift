// swift-tools-version:6.0
//
// halo — active-window border for macOS.
//
// A focused, standalone tool in the facet family: draws a neon ring
// around the currently-focused window, follows it smoothly as you drag
// it (private-SkyLight window-server events at ~5ms), and flashes on
// focus change. Pairs with facet but depends on nothing from it — a
// separate sibling repo, per facet's "adjacent features → sibling
// repos" decision (2026-06-05): the border is facet-adjacent but not
// core window management, so it lives on its own and keeps facet's core
// minimal. Swift 6 language mode (the tools-6.0 default, like the rest of
// the family): everything app-side is @MainActor — halo IS single-threaded
// on the main run loop, and the compiler now holds that line.
//
//   HaloCore   pure logic: config decode + schema (ConfigSchema), the
//              focus resolve over window snapshots, the driver that turns
//              window events into ring actions, overlay ↔ ring geometry,
//              the shake curve, the process `log` (sill LogKit). No AppKit,
//              no SkyLight, no AX. Fully testable.
//
//   Halo       executable: @main, the private-SkyLight event seam, the
//              window-list read, the ring (sill's overlay window with its
//              border and pets in it), the AX focus-shake, the focus-sound,
//              the config.toml hot-reload (sill FileWatch). The ONLY module
//              that imports AppKit and SwiftUI.
//
// Tests live under Tests/HaloCoreTests and Tests/HaloTests.

import PackageDescription

let package = Package(
    name: "halo",
    // macOS-26 floor, inherited from sill. sill v2.0.0 raised its own floor to
    // 26 for the SwiftUI migration, so any consumer that steps past sill 1.x
    // adopts it too — this is that step (family policy t-tbar D2 / t-fs7p).
    // Spelled as a string because `.v26` does not exist in this toolchain's
    // PackageDescription.
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "halo", targets: ["Halo"]),
        .library(name: "HaloCore", targets: ["HaloCore"]),
    ],
    dependencies: [
        // sill — the swift app family's shared library. The app draws the
        // ring with it (`ThemeKitUI`, `Effects`, `PaletteKit`). HaloCore
        // links only the modules without AppKit: the `Palette` vocabulary
        // (canonicalEffectNames / canonicalLinePetNames, parseColorToken,
        // HexColor, LinePet), `ScreenCoords`, `ConfigSchema`, `LogKit` and
        // `CLIKit`.
        //
        // Swap to `.package(path: "../sill")` for atomic local sill+halo
        // editing during dev; the committed form pins the published tag.
        // `.upToNextMinor` off the current major, the same pin shape as the
        // rest of the family. `ConfigSchema` drives BOTH the config.toml
        // decode AND the JSON Schema emitted for taplo completion
        // (`halo config --emit-schema`). 11.2.0 is the floor because its
        // `AnimatedBorderView` stops its clock while nothing on the ring
        // moves, and can glow without an effect (sill#271).
        //
        // COUPLED with swift-toml-edit below: sill >= 8.1.0 requires
        // swift-toml-edit 3.x, sill <= 8.0.x requires 2.x — bumping either
        // alone fails to resolve, so they move together in one commit.
        // Dependabot ignores akira-toriyama/*, so nothing else warns.
        .package(url: "https://github.com/akira-toriyama/sill", .upToNextMinor(from: "11.2.0")),
        // swift-toml-edit — the family's ONE TOML implementation (Sill-1).
        // Provides the `Toml` module halo reads config with (`Toml.parseFlat`,
        // the sole call site); the module name is unchanged so `import Toml`
        // survives. v3.0.0 made `Toml.parse` delegate to the strict tiler;
        // `parseFlat` stays the lenient line scanner BY DESIGN, so the major
        // is a no-op here.
        .package(url: "https://github.com/akira-toriyama/swift-toml-edit", .upToNextMajor(from: "3.0.0")),
    ],
    targets: [
        .target(
            name: "HaloCore",
            dependencies: [
                .product(name: "Palette", package: "sill"),
                // Toml: the family's pure config parser (`Toml.parseFlat`).
                .product(name: "Toml", package: "swift-toml-edit"),
                // ConfigSchema: one declarative `Spec` drives BOTH the
                // config.toml decode and the JSON Schema emitted for taplo
                // completion (`halo config --emit-schema`) — so the two never drift.
                .product(name: "ConfigSchema", package: "sill"),
                // LogKit: the family's `/tmp/<app>.log` + `<APP>_DEBUG`
                // logger, behind HaloCore's one `log`.
                .product(name: "LogKit", package: "sill"),
                // CLIKit: the family's command-line grammar. `HaloCLI`
                // declares halo's one table; the executable dispatches it.
                .product(name: "CLIKit", package: "sill"),
                // ScreenCoords: window-server bounds → AppKit frames.
                .product(name: "ScreenCoords", package: "sill"),
            ]),
        .executableTarget(
            name: "Halo",
            dependencies: [
                "HaloCore",
                .product(name: "Effects", package: "sill"),
                // The ring itself: OverlayShell, AnimatedBorderView and
                // LinePetsView, in a palette from PaletteKit.
                .product(name: "ThemeKitUI", package: "sill"),
                .product(name: "PaletteKit", package: "sill"),
                // FileWatch: the config-file watcher that triggers the
                // config.toml hot-reload (BorderController).
                .product(name: "FileWatch", package: "sill"),
                // CLIKit: `main` dispatches `HaloCLI.grammar` and exits
                // through `CLIKit.finish`.
                .product(name: "CLIKit", package: "sill"),
            ]),
        // Pure-logic tests, plus the drift guard: the committed
        // config.schema.json must equal the live `configSpec.jsonSchema()`.
        // CLT ships no XCTest, so these run in CI (the shared swift-build
        // action's `swift test` step).
        .testTarget(
            name: "HaloCoreTests",
            dependencies: [
                "HaloCore",
                .product(name: "Palette", package: "sill"),
                .product(name: "ConfigSchema", package: "sill"),
                .product(name: "CLIKit", package: "sill"),
            ]),
        // The app-side logic that needs AppKit types but no window server.
        .testTarget(name: "HaloTests", dependencies: ["Halo"]),
    ]
)
