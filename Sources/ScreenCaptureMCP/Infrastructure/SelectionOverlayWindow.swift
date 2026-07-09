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

    @MainActor
    private func showOnMain(for target: CaptureTarget) {
        trackedTarget = target
        let overlayWindow = window ?? Self.makeWindow()
        window = overlayWindow

        updateFrame(for: target)
        overlayWindow.orderFrontRegardless()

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
                let bounds = info.first?[kCGWindowBounds as String] as? [String: CGFloat],
                let x = bounds["X"], let y = bounds["Y"], let width = bounds["Width"], let height = bounds["Height"]
            else {
                return
            }
            // CGWindowListCopyWindowInfo reports Y from the top of the screen; NSWindow frames are
            // measured from the bottom, so the Y coordinate must be flipped against the main screen height.
            let screenHeight = NSScreen.main?.frame.height ?? 0
            window.setFrame(CGRect(x: x, y: screenHeight - y - height, width: width, height: height), display: true)
        }
    }

    private static func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = .floating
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
