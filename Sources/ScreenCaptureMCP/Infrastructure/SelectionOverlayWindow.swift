import AppKit

final class SelectionOverlayWindow: OverlayPresenting, @unchecked Sendable {
    private var window: NSWindow?
    private var timer: Timer?
    private var trackedTarget: CaptureTarget?

    func show(for target: CaptureTarget, handle: any CaptureHandle) async {
        await MainActor.run {
            self.showOnMain(for: target)
        }
    }

    func hide() async {
        await MainActor.run {
            self.window?.orderOut(nil)
        }
    }

    func dismiss() async {
        await MainActor.run {
            self.timer?.invalidate()
            self.timer = nil
            self.window?.orderOut(nil)
            self.window = nil
            self.trackedTarget = nil
        }
    }

    @MainActor
    private func showOnMain(for target: CaptureTarget) {
        trackedTarget = target
        let overlayWindow = window ?? Self.makeWindow()
        window = overlayWindow

        updateFrame(for: target)
        if target.kind == .display {
            // Displays have no window to order relative to, so the border simply stays
            // above normal-level windows on that screen.
            overlayWindow.level = .floating
            overlayWindow.orderFrontRegardless()
        }

        timer?.invalidate()
        timer = nil
        if target.kind == .window {
            let pollTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.pollTrackedWindowFrame()
                }
            }
            RunLoop.main.add(pollTimer, forMode: .common)
            timer = pollTimer
        }
    }

    @MainActor
    private func pollTrackedWindowFrame() {
        guard let target = trackedTarget, target.kind == .window else { return }
        updateFrame(for: target)
    }

    @MainActor
    private func updateFrame(for target: CaptureTarget) {
        guard let window else { return }

        switch target.kind {
        case .display:
            guard let displayID = CGDirectDisplayID(target.osIdentifier) else { return }
            window.setFrame(CGDisplayBounds(displayID), display: true)
        case .window:
            guard let windowID = CGWindowID(target.osIdentifier),
                let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, windowID) as? [[String: Any]],
                let windowInfo = info.first,
                let bounds = windowInfo[kCGWindowBounds as String] as? [String: CGFloat],
                let x = bounds["X"], let y = bounds["Y"], let width = bounds["Width"], let height = bounds["Height"],
                let layer = windowInfo[kCGWindowLayer as String] as? Int
            else {
                // The tracked window can no longer be resolved (closed, or temporarily not
                // reported by the window server) — hide rather than leave a stale border on screen.
                window.orderOut(nil)
                return
            }
            // CGWindowListCopyWindowInfo reports Y from the top of the screen; NSWindow frames are
            // measured from the bottom, so the Y coordinate must be flipped against the main screen height.
            let screenHeight = NSScreen.main?.frame.height ?? 0
            window.setFrame(CGRect(x: x, y: screenHeight - y - height, width: width, height: height), display: true)
            // Match the tracked window's own level and order directly above it (instead of a
            // fixed floating level) so the border is correctly covered when another app's
            // window is placed above the tracked window, rather than always staying on top.
            window.level = NSWindow.Level(rawValue: layer)
            window.order(.above, relativeTo: Int(windowID))
        }
    }

    private static func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.contentView = OverlayBorderView()
        return window
    }
}

private final class OverlayBorderView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemGreen.withAlphaComponent(0.9).setStroke()
        let path = NSBezierPath(rect: bounds.insetBy(dx: 1.5, dy: 1.5))
        path.lineWidth = 3
        path.stroke()
    }
}
