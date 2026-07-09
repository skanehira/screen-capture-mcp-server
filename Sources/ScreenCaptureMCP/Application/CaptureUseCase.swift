struct CaptureUseCase {
    let contentPicker: any ContentPicking
    let screenCapturer: any ScreenCapturing
    let overlayPresenter: any OverlayPresenting

    func execute(state: inout SelectionState) async -> CaptureUseCaseResult {
        if let target = state.currentTarget, let handle = state.currentHandle {
            return await captureAndRespond(target: target, handle: handle, state: &state, allowFallback: true)
        }
        return await selectThenCapture(state: &state)
    }

    private func selectThenCapture(state: inout SelectionState) async -> CaptureUseCaseResult {
        switch await contentPicker.present() {
        case .selected(let target, let handle):
            state.select(target, handle: handle)
            return await captureAndRespond(target: target, handle: handle, state: &state, allowFallback: false)
        case .cancelled, .failed:
            return .message("No target selected; capture skipped.", isError: false)
        }
    }

    private func captureAndRespond(
        target: CaptureTarget, handle: any CaptureHandle, state: inout SelectionState, allowFallback: Bool
    ) async -> CaptureUseCaseResult {
        await overlayPresenter.hide()

        switch await screenCapturer.capture(handle) {
        case .captured(let capture):
            await overlayPresenter.show(for: target, handle: handle)
            return .image(capture.imageData, mimeType: capture.mimeType)
        case .targetUnavailable:
            state.clear()
            guard allowFallback else {
                return .message("No target selected; capture skipped.", isError: false)
            }
            return await selectThenCapture(state: &state)
        case .captureFailed(let reason):
            await overlayPresenter.show(for: target, handle: handle)
            switch reason {
            case .permissionDenied:
                return .message(
                    "Screen Recording permission is required. Grant it in System Settings > Privacy & Security > Screen Recording, then restart the MCP server.",
                    isError: true
                )
            case .other(let underlying):
                return .message("Capture failed: \(underlying)", isError: true)
            }
        }
    }
}
