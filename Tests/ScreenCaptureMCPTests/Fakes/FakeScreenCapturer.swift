@testable import ScreenCaptureMCP

final class FakeScreenCapturer: ScreenCapturing, @unchecked Sendable {
    var outcomeToReturn: CaptureOutcome = .targetUnavailable
    private(set) var captureCallCount = 0

    func capture(_ handle: any CaptureHandle) async -> CaptureOutcome {
        captureCallCount += 1
        return outcomeToReturn
    }
}
