import Foundation
import MCP
import Testing

@testable import ScreenCaptureMCP

@Test func toolHandlersRoutesSelectTargetToSelectTargetUseCase() async {
    let target = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")
    let picker = FakeContentPicker()
    picker.outcomeToReturn = .selected(target, FakeCaptureHandle())
    let overlay = FakeOverlayPresenter()
    let capturer = FakeScreenCapturer()
    let handlers = ToolHandlers(
        selectTargetUseCase: SelectTargetUseCase(contentPicker: picker, overlayPresenter: overlay),
        captureUseCase: CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay),
        endCaptureUseCase: EndCaptureUseCase(overlayPresenter: overlay)
    )
    var state = SelectionState()

    let result = await handlers.handleCallTool(name: "select_target", state: &state)

    #expect(result.content == [.text(text: "Selected: Terminal (window)", annotations: nil, _meta: nil)])
    #expect(result.isError == false)
}

@Test func toolHandlersRoutesCaptureToCaptureUseCaseAndMapsImageContent() async {
    let target = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")
    var state = SelectionState()
    state.select(target, handle: FakeCaptureHandle())
    let picker = FakeContentPicker()
    let overlay = FakeOverlayPresenter()
    let capturer = FakeScreenCapturer()
    let imageData = Data([0x01, 0x02])
    capturer.outcomeToReturn = .captured(Capture(imageData: imageData, mimeType: "image/png", takenAt: Date()))
    let handlers = ToolHandlers(
        selectTargetUseCase: SelectTargetUseCase(contentPicker: picker, overlayPresenter: overlay),
        captureUseCase: CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay),
        endCaptureUseCase: EndCaptureUseCase(overlayPresenter: overlay)
    )

    let result = await handlers.handleCallTool(name: "capture", state: &state)

    #expect(
        result.content == [
            .image(data: imageData.base64EncodedString(), mimeType: "image/png", annotations: nil, _meta: nil)
        ])
    #expect(result.isError == false)
}

@Test func toolHandlersReturnsErrorWhenSelectTargetPickerFails() async {
    let picker = FakeContentPicker()
    picker.outcomeToReturn = .failed(DummyError())
    let overlay = FakeOverlayPresenter()
    let capturer = FakeScreenCapturer()
    let handlers = ToolHandlers(
        selectTargetUseCase: SelectTargetUseCase(contentPicker: picker, overlayPresenter: overlay),
        captureUseCase: CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay),
        endCaptureUseCase: EndCaptureUseCase(overlayPresenter: overlay)
    )
    var state = SelectionState()

    let result = await handlers.handleCallTool(name: "select_target", state: &state)

    #expect(
        result.content == [
            .text(text: "Failed to present the picker: picker unavailable", annotations: nil, _meta: nil)
        ])
    #expect(result.isError == true)
}

@Test func toolHandlersRoutesEndCaptureToEndCaptureUseCase() async {
    let target = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")
    var state = SelectionState()
    state.select(target, handle: FakeCaptureHandle())
    let picker = FakeContentPicker()
    let overlay = FakeOverlayPresenter()
    let capturer = FakeScreenCapturer()
    let handlers = ToolHandlers(
        selectTargetUseCase: SelectTargetUseCase(contentPicker: picker, overlayPresenter: overlay),
        captureUseCase: CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay),
        endCaptureUseCase: EndCaptureUseCase(overlayPresenter: overlay)
    )

    let result = await handlers.handleCallTool(name: "end_capture", state: &state)

    #expect(state.isSelected == false)
    #expect(overlay.dismissCallCount == 1)
    #expect(
        result.content == [
            .text(
                text: "Capture session ended. Selection cleared and overlay dismissed.", annotations: nil,
                _meta: nil)
        ])
    #expect(result.isError == false)
}

@Test func toolHandlersReturnsErrorForUnknownToolName() async {
    let picker = FakeContentPicker()
    let overlay = FakeOverlayPresenter()
    let capturer = FakeScreenCapturer()
    let handlers = ToolHandlers(
        selectTargetUseCase: SelectTargetUseCase(contentPicker: picker, overlayPresenter: overlay),
        captureUseCase: CaptureUseCase(contentPicker: picker, screenCapturer: capturer, overlayPresenter: overlay),
        endCaptureUseCase: EndCaptureUseCase(overlayPresenter: overlay)
    )
    var state = SelectionState()

    let result = await handlers.handleCallTool(name: "does_not_exist", state: &state)

    #expect(result.content == [.text(text: "Unknown tool: does_not_exist", annotations: nil, _meta: nil)])
    #expect(result.isError == true)
}
