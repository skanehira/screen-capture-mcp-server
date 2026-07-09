@testable import ScreenCaptureMCP

final class SequencedFakeScreenCapturer: ScreenCapturing, @unchecked Sendable {
    private var outcomes: [CaptureOutcome]
    private(set) var captureCallCount = 0

    init(outcomes: [CaptureOutcome]) {
        self.outcomes = outcomes
    }

    func capture(_ handle: any CaptureHandle) async -> CaptureOutcome {
        captureCallCount += 1
        return outcomes.isEmpty ? .targetUnavailable : outcomes.removeFirst()
    }
}
