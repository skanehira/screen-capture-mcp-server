import Testing

@testable import ScreenCaptureMCP

@Test func selectTargetUseCaseUpdatesStateAndShowsOverlayWhenSelected() async {
    let target = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")
    let picker = FakeContentPicker()
    picker.outcomeToReturn = .selected(target, FakeCaptureHandle())
    let overlay = FakeOverlayPresenter()
    var state = SelectionState()
    let useCase = SelectTargetUseCase(contentPicker: picker, overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(state.currentTarget == target)
    #expect(overlay.shownTargets == [target])
    #expect(result == SelectTargetUseCaseResult(message: "Selected: Terminal (window)", isError: false))
}

@Test func selectTargetUseCaseLeavesStateUnchangedWhenCancelled() async {
    let picker = FakeContentPicker()
    picker.outcomeToReturn = .cancelled
    let overlay = FakeOverlayPresenter()
    var state = SelectionState()
    let useCase = SelectTargetUseCase(contentPicker: picker, overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(state.currentTarget == nil)
    #expect(overlay.shownTargets.isEmpty)
    #expect(
        result
            == SelectTargetUseCaseResult(
                message: "Selection cancelled. The previous target (if any) is unchanged.", isError: false))
}

@Test func selectTargetUseCaseKeepsPreviousSelectionWhenCancelledAfterAlreadySelected() async {
    let existing = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")
    var state = SelectionState()
    state.select(existing, handle: FakeCaptureHandle())
    let picker = FakeContentPicker()
    picker.outcomeToReturn = .cancelled
    let overlay = FakeOverlayPresenter()
    let useCase = SelectTargetUseCase(contentPicker: picker, overlayPresenter: overlay)

    _ = await useCase.execute(state: &state)

    #expect(state.currentTarget == existing)
}

@Test func selectTargetUseCaseReturnsErrorWhenPickerFails() async {
    let picker = FakeContentPicker()
    picker.outcomeToReturn = .failed(DummyError())
    let overlay = FakeOverlayPresenter()
    var state = SelectionState()
    let useCase = SelectTargetUseCase(contentPicker: picker, overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(state.currentTarget == nil)
    #expect(
        result
            == SelectTargetUseCaseResult(message: "Failed to present the picker: picker unavailable", isError: true))
}
