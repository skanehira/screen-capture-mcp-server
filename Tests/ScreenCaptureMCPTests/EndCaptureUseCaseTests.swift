import Testing

@testable import ScreenCaptureMCP

@Test func endCaptureUseCaseClearsSelectionAndDismissesOverlayWhenSelected() async {
    let target = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")
    var state = SelectionState()
    state.select(target, handle: FakeCaptureHandle())
    let overlay = FakeOverlayPresenter()
    let useCase = EndCaptureUseCase(overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(state.isSelected == false)
    #expect(state.currentTarget == nil)
    #expect(overlay.dismissCallCount == 1)
    #expect(
        result
            == EndCaptureUseCaseResult(
                message: "Capture session ended. Selection cleared and overlay dismissed.", isError: false))
}

@Test func endCaptureUseCaseDismissesOverlayWhenAlreadyUnselected() async {
    var state = SelectionState()
    let overlay = FakeOverlayPresenter()
    let useCase = EndCaptureUseCase(overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(state.isSelected == false)
    #expect(overlay.dismissCallCount == 1)
    #expect(
        result == EndCaptureUseCaseResult(message: "No target was selected. Overlay dismissed.", isError: false))
}
