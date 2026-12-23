# The source of this formula is packaging/homebrew/halo.rb in
# akira-toriyama/halo. Edit that file, not Formula/halo.rb in
# akira-toriyama/homebrew-tap. At every published release of halo, the
# update-tap workflow copies the file from the release tag over the tap's
# formula and fills in `url` and `sha256`, which hold placeholders in the
# source. The workflow refuses to overwrite an edit made in the tap unless the
# file at the release tag holds the same edit.
class Halo < Formula
  desc "Neon ring around the active window on macOS — drag-follow + focus flash"
  homepage "https://github.com/akira-toriyama/halo"
  url "https://github.com/akira-toriyama/halo/archive/refs/tags/v0.0.0.tar.gz"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"
  license "MIT"
  head "https://github.com/akira-toriyama/halo.git", branch: "main"

  # swift-tools-version 6.0 requires a Swift 6 toolchain. Builds with
  # the Xcode CLT swift just as well as a full Xcode.app — no full
  # IDE required at install time. macOS 26 (Tahoe) is the floor —
  # halo's Package.swift declares `platforms: [.macOS("26.0")]` (the
  # floor sill raised for its SwiftUI migration), so an older host
  # would only fail later inside `swift build`.
  depends_on macos: :tahoe

  def install
    # A plist that holds only the version, for the linker to put into the
    # binary. Started through a symlink, halo does not find Halo.app, and
    # Bundle.main reads this plist.
    system "/usr/libexec/PlistBuddy", "-c",
           "Add :CFBundleShortVersionString string #{version}", buildpath/"version.plist"

    # SwiftPM resolves sill + swift-toml-edit (and their transitive
    # packages) from GitHub; --disable-sandbox lets swiftpm fetch and
    # write its cache under brew's restricted home.
    system "swift", "build", "--disable-sandbox", "-c", "release",
           "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT",
           "-Xlinker", "__info_plist", "-Xlinker", buildpath/"version.plist"

    app = prefix/"Halo.app"
    (app/"Contents/MacOS").mkpath
    (app/"Contents/Resources").mkpath
    cp "Info.plist", app/"Contents/Info.plist"
    cp ".build/release/halo", app/"Contents/MacOS/halo"

    # Info.plist's CFBundleIconFile = AppIcon.
    cp "AppIcon.icns", app/"Contents/Resources/AppIcon.icns" if File.exist?("AppIcon.icns")

    # Stamp the release version, as package.sh does from the git tag: a
    # tarball has no tag, and the committed Info.plist value is only a
    # fallback.
    system "/usr/libexec/PlistBuddy", "-c",
           "Set :CFBundleShortVersionString #{version}", app/"Contents/Info.plist"

    # Ad-hoc signing. The ring is read-only (private SkyLight + a
    # click-through overlay), but focus-shake moves the focused window
    # via Accessibility, and TCC keys that grant to the signing identity
    # — so an ad-hoc-signed upgrade drops it (the caveats say so). The
    # self-signed-cert step halo's package.sh offers is a dev-loop
    # convenience, not something a formula can do.
    system "codesign", "--force", "--sign", "-", app
  end

  def caveats
    <<~EOS
      halo draws a neon ring around your active window. It's a GUI agent
      (LSUIElement, no Dock icon, never steals focus). The ring needs no
      permissions; the optional focus-shake (on by default) moves the
      focused window via Accessibility.

      Grant halo Accessibility for focus-shake (System Settings → Privacy
      & Security → Accessibility), or set `shake = false` in config.toml
      to keep halo permission-free. Homebrew installs are ad-hoc signed,
      so re-grant after each `brew upgrade halo`.

      Launch:
        open #{opt_prefix}/Halo.app

      Drop in a config (optional — sensible defaults otherwise):
        curl --create-dirs -o ~/.config/halo/config.toml \\
          https://raw.githubusercontent.com/akira-toriyama/halo/main/config.toml

      Auto-start on login (optional):
        Add #{opt_prefix}/Halo.app to System Settings → General → Login Items.
    EOS
  end

  test do
    # Started inside Halo.app, halo prints the version in the bundle's
    # Info.plist. Started through a symlink, it prints the version in the
    # binary's own plist; install makes no link under bin/, so the test makes
    # one. `config --emit-schema` prints config.toml's JSON Schema. Each
    # command exits before halo starts the agent: no SkyLight, no
    # Accessibility.
    halo = prefix/"Halo.app/Contents/MacOS/halo"
    assert_equal "halo #{version}\n", shell_output("#{halo} --version")
    ln_s halo, testpath/"halo"
    assert_equal "halo #{version}\n", shell_output("#{testpath}/halo --version")
    schema = shell_output("#{halo} config --emit-schema")
    assert_match "http://json-schema.org/draft-07/schema#", schema
    assert_match "\"title\" : \"halo config.toml\"", schema
  end
end
