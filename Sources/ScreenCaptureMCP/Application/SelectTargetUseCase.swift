struct SelectTargetUseCase {
    let contentPicker: any ContentPicking
    let overlayPresenter: any OverlayPresenting

    func execute(state: inout SelectionState) async -> String {
        switch await contentPicker.present() {
        case .selected(let target, let handle):
            state.select(target, handle: handle)
            await overlayPresenter.show(for: target, handle: handle)
            return "Selected: \(target.displayName) (\(target.kind))"
        case .cancelled:
            return "Selection cancelled. The previous target (if any) is unchanged."
        case .failed(let error):
            return "Failed to present the picker: \(error)"
        }
    }
}
