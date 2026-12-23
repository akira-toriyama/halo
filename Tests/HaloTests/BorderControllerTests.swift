import ConfigSchema
import HaloCore
import XCTest
@testable import Halo

/// Which settings halo runs on when config.toml is there, gone or refused.
@MainActor
final class BorderControllerTests: XCTestCase {

    private final class NoEvents: WindowEventSource {
        var onEvent: ((WindowEvent) -> Void)?
        func requestWindows(_ ids: [UInt32]) {}
    }

    private struct NoWindows: WindowSource {
        func windows() -> [WindowSnapshot] { [] }
        func bundleID(ofPID pid: Int32) -> String? { nil }
    }

    private var directory = URL(fileURLWithPath: "/")
    private var url: URL { directory.appendingPathComponent("config.toml") }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("halo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func save(_ text: String) throws { try Data(text.utf8).write(to: url) }

    private func launch() -> BorderController {
        BorderController(events: NoEvents(), windows: NoWindows(),
                         file: ConfigFile(url.path, seed: HaloConfig(), spec: HaloConfig.configSpec))
    }

    func testARefusedFileKeepsTheSettingsInUse() throws {
        try save("[border]\nwidth = 7\n[shake]\nshake = false\n")
        let halo = launch()
        XCTAssertEqual(halo.config.width, 7)

        try save("[border]\nwidth = 2\n[shake\nshake = false\n")
        halo.reloadConfig()
        XCTAssertEqual(halo.config.width, 7)
        XCTAssertFalse(halo.config.shake)

        try save("[border]\nwidth = 2\n")
        halo.reloadConfig()
        XCTAssertEqual(halo.config.width, 2)
        XCTAssertTrue(halo.config.shake)
    }

    func testARefusedFileAtLaunchLeavesTheDefaults() throws {
        for refused in [Data("[border]\nwidth = 7\n[shake\n".utf8), Data([0x77, 0xFF, 0xFE])] {
            try refused.write(to: url)
            XCTAssertEqual(launch().config.width, HaloConfig().width)
        }
    }

    func testADeletedFileBringsTheDefaultsBack() throws {
        try save("[border]\nwidth = 7\n")
        let halo = launch()
        try FileManager.default.removeItem(at: url)
        halo.reloadConfig()
        XCTAssertEqual(halo.config.width, HaloConfig().width)
    }
}
