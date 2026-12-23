import AppKit
import Effects      // sill: borderEffectFor
import HaloCore
import ThemeKitUI   // sill: OverlayShell

/// The ring on the screen: a click-through window around the hugged window,
/// with `RingView` in it.
@MainActor
final class RingOverlay {
    // Desktop-local: without `.canJoinAllSpaces` the ring slides away with its Space.
    private let shell = OverlayShell(level: .floating,
                                     collectionBehavior: [.stationary, .ignoresCycle, .fullScreenAuxiliary],
                                     rootView: RingView())

    var window: NSWindow { shell.panel }
    var ring: RingView { shell.rootView }

    func apply(_ config: HaloConfig) {
        var ring = shell.rootView
        ring.config = config
        // `random` picks here, once per config: resolved in the view, it would
        // change on every redraw.
        ring.effect = borderEffectFor(config.effect)
        shell.rootView = ring
    }

    /// Put the ring around a window with these CG (y-down) bounds.
    func hug(_ bounds: CGRect) {
        let frame = RingGeometry.overlayFrame(hugging: bounds, screenHeight: NSScreen.screens.first?.frame.height ?? 0)
        // `show` orders the window to the front of its level, which is for a
        // ring that appears and not for every step of a drag.
        if shell.isVisible {
            shell.panel.setFrame(frame, display: true)
        } else {
            // In this order, a `flash()` in the same turn is part of the view
            // that appears, and sill's border plays it from the start. A view
            // that `show` has laid out drops a flash that comes right after.
            shell.show(at: frame)
            shell.rootView.isShown = true
        }
    }

    func hide() {
        shell.hide()
        shell.rootView.isShown = false
    }

    func flash() { shell.rootView.flashToken += 1 }
}
