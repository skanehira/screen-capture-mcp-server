protocol ScreenCapturing: Sendable {
    func capture(_ handle: any CaptureHandle) async -> CaptureOutcome
}
