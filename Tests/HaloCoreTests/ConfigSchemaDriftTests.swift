import Palette
import XCTest
@testable import HaloCore

/// The committed `config.schema.json` (shipped next to `config.toml`,
/// pointed at by its `#:schema` directive) MUST equal what the live spec
/// emits — otherwise editor completion drifts from the actual parser.
/// Regenerate with: `halo config --emit-schema > config.schema.json`.
///
/// `config.toml` names the effects in a comment, for a reader without that
/// completion, and sill adds effects.
final class ConfigSchemaDriftTests: XCTestCase {

    // Located relative to THIS source file, so the check is independent of
    // the test runner's working directory.
    private let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()   // Tests/HaloCoreTests
        .deletingLastPathComponent()   // Tests
        .deletingLastPathComponent()   // <repo root>

    func testTheTemplateNamesEveryEffect() throws {
        let template = try String(contentsOf: repoRoot.appendingPathComponent("config.toml"), encoding: .utf8)
        let comment = template.prefix(upTo: try XCTUnwrap(template.range(of: "\neffect = ")).lowerBound)
        // The names are the lines indented under the comment, up to a dash.
        let named = comment.split(separator: "\n").filter { $0.hasPrefix("#   ") }.flatMap {
            $0.dropFirst().prefix { $0 != "—" }.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        }
        XCTAssertEqual(named, canonicalEffectNames)
    }

    func testCommittedSchemaMatchesSpec() throws {
        let url = repoRoot.appendingPathComponent("config.schema.json")
        let committed = try String(contentsOf: url, encoding: .utf8)
        XCTAssertEqual(
            committed, HaloConfig.configSpec.jsonSchema(),
            "config.schema.json is stale — run "
                + "`halo config --emit-schema > config.schema.json` and commit.")
    }
}
