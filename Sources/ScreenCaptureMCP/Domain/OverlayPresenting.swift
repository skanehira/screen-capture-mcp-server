protocol OverlayPresenting: Sendable {
    func show(for target: CaptureTarget, handle: any CaptureHandle)
    func hide()
}
