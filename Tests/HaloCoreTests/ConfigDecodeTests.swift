import Palette
import XCTest
@testable import HaloCore

/// What halo runs on for a given config.toml: the clamp-to-default policy per
/// field kind, pinned so a Spec edit cannot silently change what a typo does to
/// the ring.
final class ConfigDecodeTests: XCTestCase {

    private func decode(_ text: String) throws -> HaloConfig {
        try XCTUnwrap(HaloConfig.file.load(text: text).root)
    }

    func testEmptyAndUnknownKeysKeepDefaults() throws {
        let d = HaloConfig()
        let c = try decode("[border]\nnonsense = 1\n[nope]\nx = 2\n")
        XCTAssertEqual(c.effect, d.effect)
        XCTAssertEqual(c.width, d.width)
        XCTAssertEqual(c.color, d.color)
        XCTAssertEqual(c.shake, d.shake)
    }

    func testEffectIsLowercasedAndUnknownKeepsDefault() throws {
        XCTAssertEqual(try decode("[border]\neffect = \"RAINBOW\"\n").effect, "rainbow")
        XCTAssertEqual(try decode("[border]\neffect = \"neonish\"\n").effect, "neon")
    }

    func testColorCycleMsFloorsAt100() throws {
        XCTAssertEqual(try decode("[border]\ncolor-cycle-ms = 2500\n").cycleSeconds, 2.5)
        XCTAssertEqual(try decode("[border]\ncolor-cycle-ms = 5\n").cycleSeconds, 0.1)
        // Not a whole number: a wrong type, so it is not used.
        XCTAssertEqual(try decode("[border]\ncolor-cycle-ms = 2500.5\n").cycleSeconds, 6)
    }

    func testColorParsesSillGrammarAndStaysHex() throws {
        XCTAssertEqual(try decode("[border]\ncolor = \"#ff0000\"\n").color, HexColor(0xFF0000))
        XCTAssertEqual(try decode("[border]\ncolor = \"not a color\"\n").color, HexColor(0x39C5C8))
    }

    func testSoundVolumeClampsToUnit() throws {
        XCTAssertEqual(try decode("[sound]\nsound-volume = 7\n").soundVolume, 1)
        XCTAssertEqual(try decode("[sound]\nsound-volume = -1\n").soundVolume, 0)
    }

    func testSchemaMinIsARuntimeClampForEveryNumberField() throws {
        let c = try decode("""
            [border]
            width = -5
            corner-radius = -1
            pad = -2
            min-size = -80
            min-width = -3
            [shake]
            shake-amplitude = -10
            """)
        XCTAssertEqual(c.width, 0)
        XCTAssertEqual(c.cornerRadius, 0)
        XCTAssertEqual(c.pad, 0)
        XCTAssertEqual(c.minSize, 0)
        XCTAssertEqual(c.shakeAmplitude, 0)
        XCTAssertEqual(c.minWidth, -3)        // the breathing bounds declare no schema min
        XCTAssertEqual(try decode("[border]\nwidth = 2.5\n").width, 2.5)
    }

    func testShakeDurationAndPetFloors() throws {
        XCTAssertEqual(try decode("[shake]\nshake-duration-ms = 0\n").shakeDurationMs, 1)
        XCTAssertEqual(try decode("[pets]\npet-scale = 0\n").petScale, 0.1)
        XCTAssertEqual(try decode("[pets]\npet-lap-seconds = 0.01\n").petLapSeconds, 0.5)
    }

    func testLinePetsLowercaseAndDropUnknown() throws {
        let c = try decode("[pets]\nline-pets = [\"Chomp\", \"dragon\", \" ghost \"]\n")
        XCTAssertEqual(c.linePets, [.chomp, .ghost])
    }

    func testAFileThatIsNotTOMLIsRefusedAsAWhole() {
        // The header without its `]` used to put `shake = false` in [border],
        // where nothing read it.
        for text in ["[border]\nwidth = 5\n[shake\nshake = false\n",
                     "[border]\neffect = rainbow\nwidth = 5\n"] {
            XCTAssertNil(HaloConfig.file.load(text: text).root, text)
        }
    }

    func testExcludedAppsGlobThroughIsExcluded() throws {
        let c = try decode("[exclude]\napps = [\"com.apple.finder\", \"*chrome*\"]\n")
        XCTAssertTrue(c.isExcluded(bundleID: "com.google.Chrome"))
        XCTAssertFalse(c.isExcluded(bundleID: "com.apple.Safari"))
        XCTAssertFalse(HaloConfig().isExcluded(bundleID: "com.apple.finder"))
    }
}
