# halo — capability table (what the sill migration is measured against)

What halo can do, so every step of its migration onto sill has a fixed thing to be
measured against. The rule it serves: **a migration never removes a capability.** A
row leaves or changes in this table only by an explicit decision of the maintainer,
recorded on the row itself (what was decided, when, and why).

- **Baseline:** halo `main` `59b6a84` (release `v5.0.0`, a sill pin bump, and CI
  and docs commits), sill pinned at `10.4.0`. The ring was drawn with AppKit.
- **How:** read from the source, the tests, `config.schema.json`, `package.sh`
  and the Homebrew formula. **No row was exercised on a Mac for this document**,
  except where the row says so or names what holds it. A row that a task proves
  wrong is corrected in that task's pull request.
- **Who reads it:** the task that replaces a part copies the rows of that part
  into its acceptance list. It ports the behaviour into tests before it deletes
  the old implementation, and checks the rows again on the VM gate.

The "Held by" column names what fails today when the row breaks: a test class
under `Tests`, or a driver of [capsule](https://github.com/akira-toriyama/capsule),
which runs halo in a VM: `halo-hug` (the `halo` profile) or `halo-ring` (the
profile of the same name). "nothing" means that only a person looking at the
screen would notice.

Terms follow [glossary.md](glossary.md).

## 1. Which window gets the ring

| Capability | Notes | Held by |
|---|---|---|
| The ring is on the frontmost normal window (layer 0) of any app but halo | read from the window list's front-to-back order | `FocusResolverTests`, `halo-hug` |
| A window smaller than `min-size` on either axis is skipped | the next window in the order gets the ring | `FocusResolverTests` |
| A window of an app that matches `[exclude].apps` is skipped | `*` / `?` globs on the bundle id, case-insensitive, anchored | `FocusResolverTests`, `ConfigDecodeTests`, `halo-hug`; the globs, `GlobTests` in sill |
| No window qualifies: the ring disappears | it comes back, and flashes, with the next window that qualifies | `RingDriverTests`, `halo-ring` |
| The ring follows a window that moves or resizes | on every MOVE / RESIZE event of the window server | `RingDriverTests` with canned events, `halo-ring` through a drag |
| The ring moves to the new window on an app switch and on a window switch inside one app | FRONT and REORDER events, each resolved again after 16, 40 and 80 ms | `RingDriverTests` with canned events |
| A window opened after launch is followed too | a 0.4 s poll subscribes the windows on screen again and re-hugs | `RingDriverTests` checks what a poll does; nothing checks that it runs every 0.4 s |

## 2. The ring

| Capability | Notes | Held by |
|---|---|---|
| A rounded stroke `pad` points outside the window edge | the centre of the stroke is on that line at any width; circular corners of radius `corner-radius` | `RingGeometryTests`, `RingOverlayTests`, `halo-ring` |
| `effect` colours the stroke: 16 effects, `random`, `off` | `random` picks one effect each time the config is applied, at launch and on every hot reload | `RingOverlayTests` |
| `effect = "off"` draws the stroke in `color` | the alpha of a `#rrggbbaa` colour is drawn | `RingOverlayTests`, `halo-ring` |
| `glow` puts a soft shadow in the stroke's colour under it | for every effect and for `off`; two layers, whose size follows the width of the line | `RingOverlayTests`, `halo-ring` |
| `rainbow` rotates its hue; `cycle-colors` loops another effect through its flash palette | one turn per `color-cycle-ms` | `RingOverlayTests` |
| The width breathes between `min-width` and `max-width` | only with both set, `max-width` the larger, and an effect on; same period as the colour | `RingOverlayTests` |
| `width = 0` draws a line of one pixel | | `RingOverlayTests` |
| A ring at rest is not repainted | a clock runs only during a flash, a colour cycle, breathing, or with pets, and never while the ring is off the screen. The default config is at rest between focus changes | `halo-ring` by CPU time; `RingOverlayTests` for the ring off the screen |
| The ring stands still under the Reduce Motion setting of macOS | no flash, no colour cycle, no breathing, and the pets stop. The ring, the sound and the shake stay. The maintainer decided this on 2026-12-22, so that halo follows the setting as facet's grid and rail do; at the baseline halo did not read it | `RingOverlayTests` |

## 3. The overlay window

| Capability | Notes | Held by |
|---|---|---|
| The overlay is the hugged window grown by 24 pt on every side | room for the glow and the pets; `RingGeometry.glowPad` | `RingGeometryTests`, `halo-hug` |
| Clicks pass through to the window underneath | `ignoresMouseEvents` | `RingOverlayTests` checks the property |
| It never takes focus, and halo is never the active app | a panel that cannot become key, `.accessory` app, no Dock icon | `RingOverlayTests` checks the panel |
| It floats above normal windows | level `.floating` | `RingOverlayTests` checks the property |
| It stays on its own desktop and slides away with it | `.stationary`, `.ignoresCycle`, `.fullScreenAuxiliary`, and not `.canJoinAllSpaces` | `RingOverlayTests` checks the property |
| It is ordered in once, when it appears | a move only sets its frame, so it is not raised above other floating windows again | `RingOverlayTests` |
| It works on every display | window-server coordinates are flipped against the primary display's height | `RingGeometryTests` checks the flip |

## 4. Feedback on a focus change

| Capability | Notes | Held by |
|---|---|---|
| Flash: five blinks through the effect's palette, about 167 ms, 1.5 pt wider | also at launch and when the ring comes back; none with `effect = "off"`; a hot reload does not cut it | `RingDriverTests` checks when it starts; `RingOverlayTests` and `halo-ring` the rest |
| Shake: the focused window swings left and right and returns to its exact origin | position only, `shake-amplitude` points, `shake-duration-ms`; not at launch | `ShakeCurveTests` checks the curve, `RingDriverTests` when it starts |
| The shake picks the ringed window among the app's windows | falls back to the app's focused window; does nothing for a window that Accessibility cannot move | nothing |
| A focus change by click shakes on release; one that becomes a drag does not shake | with any mouse button; the drag threshold is 6 pt of pointer travel. At the baseline the release of the left button alone ended the wait, so a click of another button shook at the next left click | `DeferredShakeTests` checks the decision; nothing checks that the app asks for it |
| A shake stops when a mouse button goes down, or when the next one starts | the window goes back to its origin first | nothing |
| Sound: plays the file at `sound` at `sound-volume` | `~` is expanded; a new cue restarts the running one; not at launch; a file that does not load is logged and ignored | `RingDriverTests` checks when it plays; nothing checks the playback |

## 5. Line pets

| Capability | Notes | Held by |
|---|---|---|
| `chomp` and `ghost` walk the ring, the first one listed in front | a pet may be listed twice; they trail each other by 24 pt × `pet-scale` | `RingOverlayTests`, `halo-ring` |
| One lap takes `pet-lap-seconds` at any window size | speed is derived again from the ring's size on every repaint | `RingOverlayTests`, `halo-ring` |
| The pets are drawn over the stroke, without its glow | their colours do not follow the effect | `RingOverlayTests` |

## 6. Input

halo has no keyboard shortcut, no menu, no menu bar item and no window of its own
to click. The config file is the only control. The one input that it reads is the
mouse: the shake waits for the end of a click or a drag, and stops when a button
goes down (section 4).

## 7. Command line

| Command | What it does | Held by |
|---|---|---|
| `halo` | runs the agent | `HaloCLITests` |
| `halo config --emit-schema` | prints the JSON Schema of `config.toml` | `HaloCLITests`, `ConfigSchemaDriftTests` |
| `halo --help`, `-h`, `halo config --help` | prints the help | `HaloCLITests` |
| `halo --version`, `-V` | prints the version stamped in `Halo.app`, or `(development build)` for a bare binary | `HaloCLITests`, the formula's test |
| anything else | exits 2 with one `halo: …` line on stderr | `HaloCLITests` |

## 8. Configuration keys

halo reads `~/.config/halo/config.toml`. The template is
[`config.toml`](../config.toml) and the schema is
[`config.schema.json`](../config.schema.json).

| Table | Key | Domain | Default |
|---|---|---|---|
| `[border]` | `effect` | 16 effects + `random` + `off` | `neon` |
| `[border]` | `glow` | bool | `true` |
| `[border]` | `width` | ≥ 0 pt | `3` |
| `[border]` | `color` | colour name, `#rgb`, `#rrggbb`, `#rrggbbaa` | `#39C5C8` |
| `[border]` | `color-cycle-ms` | ≥ 100; the drawing uses at least 1000 | `6000` |
| `[border]` | `cycle-colors` | bool | `false` |
| `[border]` | `min-width`, `max-width` | points | — |
| `[border]` | `corner-radius` | ≥ 0 pt | `10` |
| `[border]` | `pad` | ≥ 0 pt | `4` |
| `[border]` | `min-size` | ≥ 0 pt | `80` |
| `[exclude]` | `apps` | array of bundle-id globs | `[]` |
| `[shake]` | `shake` | bool | `true` |
| `[shake]` | `shake-amplitude` | ≥ 0 pt | `10` |
| `[shake]` | `shake-duration-ms` | ≥ 1 | `250` |
| `[sound]` | `sound` | path; empty = off | `""` |
| `[sound]` | `sound-volume` | 0–1 | `0.3` |
| `[pets]` | `line-pets` | array of `chomp` / `ghost` | `[]` |
| `[pets]` | `pet-scale` | ≥ 0.1 | `1.5` |
| `[pets]` | `pet-lap-seconds` | ≥ 0.5 | `8` |

| Capability | Notes | Held by |
|---|---|---|
| Hot reload: a saved change applies without a restart, once per save | in-place writes and atomic replaces; `[exclude]` and `min-size` take effect at the next poll or window event | `halo-hug`; `RingDriverTests` checks the last part |
| A wrong key or value never stops halo | an unknown key or effect, a wrong type, a fraction in `color-cycle-ms` and a colour that does not parse keep the default; a number out of range is clamped; an unknown pet is dropped. At the baseline the fraction was reported and used | `ConfigDecodeTests` |
| A file that is not TOML, or cannot be read, is refused as a whole | the settings in use stay until the file is fixed; at launch they are the defaults. sill's `ConfigFile` does this for every app that loads its config through it (decided on 2026-12-15). At the baseline halo dropped the line that is not TOML and used the others, and a file that could not be read brought the defaults back | `BorderControllerTests`, `ConfigDecodeTests` |
| The log reports each problem once, in a `config: …` line with its place in the file | the line and the column, or the line alone for one that is not TOML. An unknown table, a key above the first table header and a colour that does not parse are reported too, which they were not at the baseline. So is a name defined twice: a later value replaces the earlier one, a later table adds to it. Of several lines that are not TOML, one is named | `ConfigReportTests` |
| `effect` and `line-pets` accept a name in any case | the log does not report it; the editor marks it, because JSON Schema cannot ignore case | `ConfigDecodeTests`, `ConfigReportTests` |
| No config file, or one with no known key: every default | also when the file is deleted while halo runs | `BorderControllerTests`, `ConfigDecodeTests` |
| The template names every value of `effect` | in the comment above the key | `ConfigSchemaDriftTests` |

## 9. Files and permissions

| Capability | Notes | Held by |
|---|---|---|
| Log at `/tmp/halo.log` | `HALO_DEBUG` adds the debug lines and copies the log to stderr | `halo-hug` reads the copy on stderr; nothing reads the file |
| The schema is written to `~/.config/halo/config.schema.json` at launch | only when its content differs | nothing |
| The ring, the flash, the sound and the pets need no permission | they read the window list and draw in halo's own window | nothing |
| The shake needs Accessibility | asked for at launch when `shake = true`; a hot reload with the shake on and no grant logs a line; a grant takes effect without a restart | nothing |
| halo exits when the window-server events are unavailable | with a line in the log | nothing |

## 10. Distribution

| Route | Built by | What the user gets |
|---|---|---|
| Homebrew | [the formula](../packaging/homebrew/halo.rb), copied to `akira-toriyama/homebrew-tap` when a release is published, builds the release tarball with its own install steps. It does not run `package.sh` | `Halo.app` in the keg, with the version stamped and an ad-hoc signature; no `halo` on `PATH` |
| Prebuilt `Halo.zip` | the release workflow runs `package.sh` with `RELEASE_TAG` and zips the app | an ad-hoc signature, not notarized |
| Local build | `./package.sh` (`Halo.app`, `com.halo.app`) or `./package.sh --dev` (`Halo-dev.app`, `com.halo.app.dev`); `./run.sh` builds `Halo.app` and relaunches it with `HALO_DEBUG` on | signed with `$CODESIGN_ID` or `.signing-id`, else ad-hoc |

No route ships a SwiftPM resource bundle, because no target that halo links
carries resources. The formula and `package.sh` are two separate build paths, so
every check of "the release works" has to run against both.

## 11. AppKit inventory

halo draws nothing with AppKit. The ring is a SwiftUI view (`RingView`) of sill's
`AnimatedBorderView` and `LinePetsView`, and its window is sill's `OverlayShell`.
What `Sources/Halo` still takes from AppKit:

| What | File | Role |
|---|---|---|
| `RingOverlay` | `RingOverlay.swift` | places the window of the `OverlayShell`, and orders it in and out |
| `HaloDelegate` | `HaloApp.swift` | `NSApplicationDelegate`, no drawing |
| `WindowList` | `WindowList.swift` | the bundle id of a window's app, from `NSRunningApplication` |
| `WindowShake`, `FocusSound` | their own files | Accessibility writes, `NSSound` playback; no drawing |
