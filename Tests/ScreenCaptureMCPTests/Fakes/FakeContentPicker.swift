@testable import ScreenCaptureMCP

final class FakeContentPicker: ContentPicking, @unchecked Sendable {
    var outcomeToReturn: PickerOutcome = .cancelled
    private(set) var presentCallCount = 0

    func present() async -> PickerOutcome {
        presentCallCount += 1
        return outcomeToReturn
    }
}
