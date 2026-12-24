import XCTest
@testable import HaloCore

/// What halo writes to /tmp/halo.log about a config.toml, one line per mistake.
final class ConfigReportTests: XCTestCase {

    private func report(_ text: String) -> [String] { HaloConfig.file.load(text: text).messages }

    func testCommittedTemplateIsClean() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Tests/HaloCoreTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // <repo root>
        let text = try String(contentsOf: repoRoot.appendingPathComponent("config.toml"), encoding: .utf8)
        XCTAssertEqual(report(text), [])
    }

    func testEveryMistakeIsReportedOnceAndPlaced() {
        XCTAssertEqual(report("""
            glow = false
            [border]
            width = -5
            color = "not a color"
            color-cycle-ms = 2500.5
            glow = "yes"
            wdith = 3
            [sound]
            sound-volume = 7
            [pets]
            line-pets = ["chomp", "dragon"]
            [nope]
            [border]
            """), [
                "glow (config.toml:1:1): unknown key 'glow'",
                "border.width (config.toml:3:9): must be ≥ 0 (got -5), so 0 is used",
                "border.color (config.toml:4:9): 'not a color' is not accepted: "
                    + "write a color name, #rgb, #rrggbb or #rrggbbaa",
                "border.color-cycle-ms (config.toml:5:18): expected integer, so the default is used",
                "border.glow (config.toml:6:8): expected boolean, so the default is used",
                "border.wdith (config.toml:7:1): unknown key 'wdith'",
                "sound.sound-volume (config.toml:9:16): must be ≤ 1 (got 7), so 1 is used",
                "pets.line-pets[1] (config.toml:11:13): 'dragon' not in [chomp, ghost]",
                "nope (config.toml:12:1): unknown table 'nope'",
                "border (config.toml:13:1): defined again, which TOML does not allow: "
                    + "this adds to the one on line 2",
            ])
    }

    func testAnUnknownEffectIsReportedWithTheNamesThereAre() {
        let lines = report("[border]\neffect = \"neonish\"\n")
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines.first?.contains("'neonish' not in [neon, "), true, "\(lines)")
    }

    /// A name that works is not a mistake.
    func testNamesInAnyCaseAreNotReported() {
        XCTAssertEqual(report("[border]\neffect = \"RAINBOW\"\n[pets]\nline-pets = [\"Chomp\", \" ghost \"]\n"), [])
    }

    func testAFileThatIsNotTOMLIsReportedWithItsLine() {
        let lines = report("[border]\nwidth = 5\n[shake\nshake = false\n")
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines.first?.hasPrefix("not valid TOML (config.toml:3"), true, "\(lines)")
    }
}
