import LogKit

/// The process-wide logger: `/tmp/halo.log`, with `debug` lines and the
/// stderr mirror switched on by `HALO_DEBUG` (sill LogKit's family shape;
/// run.sh sets it, a plain `open` / brew run stays quiet; there is no
/// `--debug` flag). A global `let`, not an injected value, because every
/// layer logs — the config decode in this module as much as the AppKit
/// seams in `Halo` — and an agent has exactly one process to log for.
public let log = Log(app: "halo")
