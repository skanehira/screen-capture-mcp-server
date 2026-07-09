import Foundation
import Testing

@testable import ScreenCaptureMCP

@Test func captureUseCaseReturnsImageWhenAlreadySelectedAndCaptureSucceeds() async {
    let target = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")
    var state = SelectionState()
    state.select(target, handle: FakeCaptureHandle())
    let picker = FakeContentPicker()
    let capturer = FakeScreenCapturer()
    let imageData = Data([0x01, 0x02, 0x03])
    capturer.outcomeToReturn = .captured(Capture(imageData: imageData, mimeType: "image/png", takenAt: Date()))
    let overlay = FakeOverlayPresenter()
    let useCase = CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(picker.presentCallCount == 0)
    #expect(overlay.hideCallCount == 1)
    #expect(overlay.shownTargets == [target])
    #expect(result == .image(imageData, mimeType: "image/png"))
}

@Test func captureUseCasePresentsPickerAutomaticallyWhenUnselectedThenCaptures() async {
    var state = SelectionState()
    let target = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")
    let picker = FakeContentPicker()
    picker.outcomeToReturn = .selected(target, FakeCaptureHandle())
    let capturer = FakeScreenCapturer()
    let imageData = Data([0x09])
    capturer.outcomeToReturn = .captured(Capture(imageData: imageData, mimeType: "image/png", takenAt: Date()))
    let overlay = FakeOverlayPresenter()
    let useCase = CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(picker.presentCallCount == 1)
    #expect(state.currentTarget == target)
    #expect(result == .image(imageData, mimeType: "image/png"))
}

@Test func captureUseCaseSkipsCaptureWhenUnselectedAndPickerCancelled() async {
    var state = SelectionState()
    let picker = FakeContentPicker()
    picker.outcomeToReturn = .cancelled
    let capturer = FakeScreenCapturer()
    let overlay = FakeOverlayPresenter()
    let useCase = CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(capturer.captureCallCount == 0)
    #expect(state.isSelected == false)
    #expect(result == .message("No target selected; capture skipped.", isError: false))
}

@Test func captureUseCaseFallsBackToPickerOnceWhenTargetUnavailableThenCapturesNewTarget() async {
    let staleTarget = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Closed Window")
    var state = SelectionState()
    state.select(staleTarget, handle: FakeCaptureHandle())

    let newTarget = CaptureTarget(osIdentifier: "2", kind: .window, displayName: "Terminal")
    let picker = FakeContentPicker()
    picker.outcomeToReturn = .selected(newTarget, FakeCaptureHandle())

    let capturer = SequencedFakeScreenCapturer(outcomes: [
        .targetUnavailable,
        .captured(Capture(imageData: Data([0x0A]), mimeType: "image/png", takenAt: Date())),
    ])
    let overlay = FakeOverlayPresenter()
    let useCase = CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(picker.presentCallCount == 1)
    #expect(capturer.captureCallCount == 2)
    #expect(state.currentTarget == newTarget)
    #expect(result == .image(Data([0x0A]), mimeType: "image/png"))
}

@Test func captureUseCaseReturnsSkipMessageWhenTargetUnavailableAndFallbackPickerCancelled() async {
    let staleTarget = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Closed Window")
    var state = SelectionState()
    state.select(staleTarget, handle: FakeCaptureHandle())

    let picker = FakeContentPicker()
    picker.outcomeToReturn = .cancelled
    let capturer = FakeScreenCapturer()
    capturer.outcomeToReturn = .targetUnavailable
    let overlay = FakeOverlayPresenter()
    let useCase = CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(picker.presentCallCount == 1)
    #expect(capturer.captureCallCount == 1)
    #expect(state.isSelected == false)
    #expect(result == .message("No target selected; capture skipped.", isError: false))
}

@Test func captureUseCaseReturnsPermissionGuidanceWhenCaptureFailsWithPermissionDenied() async {
    let target = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")
    var state = SelectionState()
    state.select(target, handle: FakeCaptureHandle())
    let picker = FakeContentPicker()
    let capturer = FakeScreenCapturer()
    capturer.outcomeToReturn = .captureFailed(.permissionDenied)
    let overlay = FakeOverlayPresenter()
    let useCase = CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(overlay.shownTargets == [target])
    #expect(
        result
            == .message(
                "Screen Recording permission is required. Grant it in System Settings > Privacy & Security > Screen Recording, then restart the MCP server.",
                isError: true
            ))
}

@Test func captureUseCaseReturnsGenericErrorMessageWhenCaptureFailsWithOtherReason() async {
    let target = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")
    var state = SelectionState()
    state.select(target, handle: FakeCaptureHandle())
    let picker = FakeContentPicker()
    let capturer = FakeScreenCapturer()
    capturer.outcomeToReturn = .captureFailed(.other(underlying: DummyError()))
    let overlay = FakeOverlayPresenter()
    let useCase = CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay)

    let result = await useCase.execute(state: &state)

    #expect(overlay.shownTargets == [target])
    #expect(result == .message("Capture failed: picker unavailable", isError: true))
}
