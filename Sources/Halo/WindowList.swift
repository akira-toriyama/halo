import AppKit
import HaloCore

/// The window server's window list, as the driver's `WindowSource`.
struct WindowList: WindowSource {
    /// The layer-0 (normal) windows. Rows missing an id / pid / bounds are
    /// dropped: they can't be hugged anyway.
    func windows() -> [WindowSnapshot] {
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] else { return [] }
        return raw.compactMap { d in
            guard (d[kCGWindowLayer as String] as? Int ?? 0) == 0,
                  let pid = d[kCGWindowOwnerPID as String] as? Int32,
                  let wid = d[kCGWindowNumber as String] as? UInt32,
                  let b = d[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = b["X"], let y = b["Y"], let w = b["Width"], let h = b["Height"]
            else { return nil }
            return WindowSnapshot(id: wid, ownerPID: pid, bounds: CGRect(x: x, y: y, width: w, height: h))
        }
    }

    func bundleID(ofPID pid: Int32) -> String? {
        NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
    }
}
