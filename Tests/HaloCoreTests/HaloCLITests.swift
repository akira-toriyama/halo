import CLIKit
import Testing
@testable import HaloCore

/// Every route of halo's command line, resolved and dispatched without
/// launching the agent. The wording of usage errors and the help layout are
/// CLIKit's (pinned by sill's DispatchTests / HelpTests); what is pinned here
/// is halo's table: which argv runs the agent, which prints, and which is
/// refused.
@Suite @MainActor struct HaloCLITests {

    private let grammar = HaloCLI.grammar(version: "9.9.9")

    private func run(_ argv: [String]) -> CLIKit.Outcome? {
        CLIKit.dispatch(argv, grammar)
    }

    @Test func bareArgvRunsTheAgent() {
        #expect(run([]) == nil)
    }

    @Test func emitSchemaPrintsTheCommittedSchemaByteForByte() throws {
        let out = try #require(run(["config", "--emit-schema"]))
        #expect(out.exitCode == 0)
        #expect(out.stdout == HaloConfig.configSpec.jsonSchema())
        #expect(out.stderr == "")
        // `halo config --emit-schema > config.schema.json` must not grow a
        // second trailing newline (ConfigSchemaDriftTests compares the file).
        #expect(out.stdout.hasSuffix("}\n"))
        #expect(!out.stdout.hasSuffix("\n\n"))
    }

    @Test func theOldTopLevelSpellingPointsAtTheNewOne() throws {
        let out = try #require(run(["--emit-schema"]))
        #expect(out.exitCode == 2)
        #expect(out.stdout == "")
        #expect(out.stderr.hasPrefix("halo: "))
        #expect(out.stderr.contains("`halo config --emit-schema`"))
    }

    @Test(arguments: [["--debug"], ["start"], ["config"], ["config", "--emit-schema", "--json"],
                      ["config", "--emit-schema", "--emit-schema"], ["--help", "config"]])
    func anyOtherArgumentIsRefusedWithExit2(_ argv: [String]) throws {
        let out = try #require(run(argv))
        #expect(out.exitCode == 2)
        #expect(out.stdout == "")
        #expect(out.stderr.hasPrefix("halo: "))
    }

    @Test(arguments: [["--help"], ["-h"]])
    func helpListsTheCommandAndTheConfigPath(_ argv: [String]) throws {
        let out = try #require(run(argv))
        #expect(out.exitCode == 0)
        #expect(out.stdout.hasPrefix("halo — active-window border for macOS\n"))
        #expect(out.stdout.contains("halo config --emit-schema"))
        #expect(out.stdout.contains("~/.config/halo/config.toml"))
        #expect(out.stdout.contains("halo never exits 3: none of its commands needs the running agent"))
    }

    @Test func domainHelpListsTheVerb() throws {
        let out = try #require(run(["config", "--help"]))
        #expect(out.exitCode == 0)
        #expect(out.stdout.contains("halo config --emit-schema"))
    }

    @Test(arguments: [["--version"], ["-V"]])
    func versionPrintsTheToolAndTheGivenVersion(_ argv: [String]) throws {
        let out = try #require(run(argv))
        #expect(out.exitCode == 0)
        #expect(out.stdout == "halo 9.9.9\n")
    }
}
