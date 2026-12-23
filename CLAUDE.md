# CLAUDE.md — halo

この repo で作業するときの手引き。

## 文書

英語だけで書き、コードを第一にする。fleet の
[doc-consistency policy](https://github.com/akira-toriyama/.github/blob/main/docs/doc-consistency-policy.md)
に従う（翻訳を保存しない。真実はコードと CLI にあり、文書はそれを指す）。

## ビルドとテスト

commit の前に、`swift build` と `swift test` の両方を手元で通す。どの toolchain で動くかと、`no such module 'XCTest'`
で落ちたときの直し方は、hub の [docs/swift-toolchain.md](https://github.com/akira-toriyama/.github/blob/main/docs/swift-toolchain.md) にある。

## CLI の表面（設定駆動 — 操作用の CLI は無い）

halo は**設定駆動**。操作の入り口は `~/.config/halo/config.toml`（保存すると hot reload される）だけで、実行中に操作する
CLI は無い。atelier の Phase 3（family の CLI の文法の統一）で、halo には操作の verb を足さなかった。操作用の CLI を
新しく作るのは機能の追加で、refactor ではないため。

コマンドラインは、1 つの sill `CLIKit.Grammar`
（[Sources/HaloCore/HaloCLI.swift](Sources/HaloCore/HaloCLI.swift)）で、family のどの CLI も宣言する表（sill の
[`docs/clikit.md`](https://github.com/akira-toriyama/sill/blob/main/docs/clikit.md)）にあたる。持つのは
`halo config --emit-schema`（config.toml の JSON Schema を stdout に書く）、`--help` / `-h`（`halo config --help` も）、
`--version` / `-V`。**ほかの引数はすべて、はっきりエラーを出して exit 2 になる**（family の「黙った fallback をしない」
という下位規則。黙って起動することは決してない）。CLIKit がそれを強制する。引数の無い普通の起動（`open Halo.app` /
brew services / LaunchAgent）は argv が空なので、agent を動かす。新しいコマンドは文法の新しい verb にし、argv を手で
parse しない。`HaloCLITests` がすべての経路を解決する。

## 共有ライブラリ（atelier）

このアプリは、swift app family の共有ライブラリに載っている（計画は
[atelier](https://github.com/akira-toriyama/atelier) を見る）。共有ライブラリが責務を持つところでは、**作り直さずに
ライブラリを拡張する**（目指すのは、「facet の theme をコピーして」と二度と言わないこと）。module → target の正確な配線は
[Package.swift](Package.swift) が正本。

- **[sill](https://github.com/akira-toriyama/sill)** — 共有の theming / CLI の土台（設計 →
  [`docs/DESIGN.md`](https://github.com/akira-toriyama/sill/blob/main/docs/DESIGN.md)）。`HaloCore` が使うのは、
  `Palette`（色・effect 名・pet の純粋な語彙）、`ConfigSchema`（config.toml の読み込み・decode・誤りの報告と、
  `config --emit-schema` の裏にある taplo の schema）、`Glob`（`[exclude].apps` の照合）、`LogKit`
  （プロセスの `log`: /tmp/halo.log。`HALO_DEBUG` で切り替える）、`CLIKit`（コマンドラインの文法）、`ScreenCoords`
  （CG の座標から AppKit の座標への変換）。実行ファイルの `Halo` は、これに `ThemeKitUI`（輪の窓・枠・pet）、
  `Effects`（effect の表）、`PaletteKit`（枠に渡す色）、`FileWatch`（config.toml の hot reload のきっかけ）を加える。

- **[swift-toml-edit](https://github.com/akira-toriyama/swift-toml-edit)** — family で唯一の TOML 実装（`Toml` module、
  toml_edit の Swift への移植）。sill の `ConfigSchema` が使い、halo は直接 import しない。

## roadmap の board（GitHub Projects）

issue の流れ（集約した Project "roadmap" #5、既定は Inbox、Status の流れ、`Closes #N`）は、family 全体の方針。正本 →
https://github.com/akira-toriyama/atelier/blob/main/docs/roadmap-board.md
