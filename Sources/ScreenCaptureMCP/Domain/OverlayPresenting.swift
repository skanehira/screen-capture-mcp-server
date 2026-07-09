protocol OverlayPresenting: Sendable {
    /// Shows the overlay for the given target. Also used to re-show after a temporary `hide()`.
    func show(for target: CaptureTarget, handle: any CaptureHandle) async
    /// Temporarily hides the overlay (e.g. immediately before a capture) with the expectation
    /// that `show(for:handle:)` will be called again shortly after.
    func hide() async
    /// Permanently tears down the overlay for the end of a capture session (stops any tracking,
    /// hides the window, and discards state) as opposed to the temporary `hide()`.
    func dismiss() async
}
