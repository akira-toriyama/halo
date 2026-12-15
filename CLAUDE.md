# CLAUDE.md — halo

Guidance for working in this repository.

## Docs

English-only and code-first — follow the fleet
[doc-consistency policy](https://github.com/akira-toriyama/.github/blob/main/docs/doc-consistency-policy.md)
(no stored translations; truth lives in the code/CLI, docs point to it).

## CLI surface (config-driven — no control CLI)

halo is **config-driven**: `~/.config/halo/config.toml` (hot-reloaded on save)
is the only control surface — there is no runtime control CLI. Under atelier
Phase 3 (unifying the family's CLI grammar) halo got no control verbs, because
inventing a control CLI would be a feature, not a refactor.

Its command line is one sill `CLIKit.Grammar`
([Sources/HaloCore/HaloCLI.swift](Sources/HaloCore/HaloCLI.swift)), the table
every family CLI declares (sill
[`docs/clikit.md`](https://github.com/akira-toriyama/sill/blob/main/docs/clikit.md)):
`halo config --emit-schema` (writes config.toml's JSON Schema to stdout), plus
`--help` / `-h` (`halo config --help` too) and `--version` / `-V`. **Any other
argument exits 2, loudly** (the family's "no silent fallback" sub-rule — never
start up silently); CLIKit enforces it. A normal launch with no arguments
(`open Halo.app` / brew services / a LaunchAgent) has an empty argv, so it runs
the agent. A new command is a new verb in the grammar, never hand-parsed argv.
`HaloCLITests` resolves every route.

## Shared libraries (atelier)

This app rides the swift app family's shared libraries (see the
[atelier](https://github.com/akira-toriyama/atelier) plan). Where a shared
library owns a responsibility, **extend the library rather than reimplementing
it** (the north star: never say "copy facet's theme" again). The exact
module → target wiring is authoritative in [Package.swift](Package.swift).

- **[sill](https://github.com/akira-toriyama/sill)** — the shared theming / CLI
  foundation (design → [`docs/DESIGN.md`](https://github.com/akira-toriyama/sill/blob/main/docs/DESIGN.md)).
  `HaloCore` uses `Palette` (the pure color / effect-name / pet vocabulary),
  `ConfigSchema` (the decode + the taplo schema behind `config --emit-schema`),
  `LogKit` (the process `log`: /tmp/halo.log, switched by `HALO_DEBUG`) and
  `CLIKit` (the command-line grammar); the `Halo` executable adds `Effects`
  (border resolve, pets drawing, the `NSColor` bridge) and `FileWatch` (the
  config.toml hot-reload trigger).

- **[swift-toml-edit](https://github.com/akira-toriyama/swift-toml-edit)** — the
  family's one TOML implementation (the `Toml` module, a Swift port of
  toml_edit). halo uses it to parse config.toml.

## Roadmap board (GitHub Projects)

Issue workflow — the aggregated Project "roadmap" #5, Inbox by default, the
Status flow, `Closes #N` — is a family-wide policy. Canonical →
https://github.com/akira-toriyama/atelier/blob/main/docs/roadmap-board.md
