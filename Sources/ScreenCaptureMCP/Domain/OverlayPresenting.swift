protocol OverlayPresenting: Sendable {
    func show(for target: CaptureTarget, handle: any CaptureHandle) async
    func hide() async
}
