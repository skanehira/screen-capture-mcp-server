struct EndCaptureUseCase {
    let overlayPresenter: any OverlayPresenting

    func execute(state: inout SelectionState) async -> EndCaptureUseCaseResult {
        let wasSelected = state.isSelected
        state.clear()
        await overlayPresenter.dismiss()

        if wasSelected {
            return EndCaptureUseCaseResult(
                message: "Capture session ended. Selection cleared and overlay dismissed.", isError: false)
        } else {
            return EndCaptureUseCaseResult(message: "No target was selected. Overlay dismissed.", isError: false)
        }
    }
}
