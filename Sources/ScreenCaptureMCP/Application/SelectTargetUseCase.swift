struct SelectTargetUseCase {
    let contentPicker: any ContentPicking
    let overlayPresenter: any OverlayPresenting

    func execute(state: inout SelectionState) async -> SelectTargetUseCaseResult {
        switch await contentPicker.present() {
        case .selected(let target, let handle):
            state.select(target, handle: handle)
            await overlayPresenter.show(for: target, handle: handle)
            return SelectTargetUseCaseResult(
                message: "Selected: \(target.displayName) (\(target.kind))", isError: false)
        case .cancelled:
            return SelectTargetUseCaseResult(
                message: "Selection cancelled. The previous target (if any) is unchanged.", isError: false)
        case .failed(let error):
            return SelectTargetUseCaseResult(message: "Failed to present the picker: \(error)", isError: true)
        }
    }
}
