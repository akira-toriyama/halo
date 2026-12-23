import CLIKit

/// halo's command line, as the one `CLIKit.Grammar` the family's CLIs share
/// (sill `docs/clikit.md`). CLIKit derives from it how argv resolves, the
/// help text, `--version` and every usage error, so none of that is written
/// here by hand.
///
/// halo is config-driven: `~/.config/halo/config.toml` is the whole control
/// surface and there is no runtime control CLI. Its one command is a
/// one-shot that never starts the agent — `halo config --emit-schema` — so
/// the grammar holds one domain with one verb. Bare `halo` runs the agent;
/// anything the grammar does not hold exits 2 with one `halo: …` line on
/// stderr (the family's no-silent-fallback rule, which CLIKit enforces).
///
/// Lives in HaloCore, not the executable, so `HaloCLITests` can resolve and
/// dispatch every route without launching the agent. The version is a
/// parameter because the executable reads it from the bundle it runs in.
public enum HaloCLI {

    public static func grammar(version: String) -> CLIKit.Grammar {
        CLIKit.Grammar(
            tool: "halo", version: version,
            summary: "active-window border for macOS",
            bare: "run as agent (config-driven; no runtime CLI)",
            domains: [
                CLIKit.Domain("config", "config.toml (never starts the agent)", verbs: [
                    CLIKit.Verb("--emit-schema", "print the config.toml JSON Schema (Draft-07)",
                                run: emitSchema),
                ]),
            ],
            // CLIKit lists the family floor (0, 2, 3) in every help; halo has
            // no command that needs the running agent, so it never exits 3.
            exitCodes: [CLIKit.ExitCode.daemonNotRunning:
                            "halo never exits 3: none of its commands needs the running agent"],
            footer: """
            CONFIG
              ~/.config/halo/config.toml is the single source of truth, hot-reloaded
              on save. halo has no control flags — every knob lives in the file.

            DOCS
              https://github.com/akira-toriyama/halo
            """)
    }

    /// `config --emit-schema`: the `config.toml` JSON Schema on stdout, byte
    /// for byte what the repo commits as `config.schema.json`
    /// (`halo config --emit-schema > config.schema.json`). Not `.ok(_:)`,
    /// which appends a newline: the schema already ends with one.
    @MainActor
    static func emitSchema(_: CLIKit.Invocation) -> CLIKit.Outcome {
        CLIKit.Outcome(exitCode: CLIKit.ExitCode.ok, stdout: HaloConfig.configSpec.jsonSchema())
    }
}
