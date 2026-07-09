@testable import ScreenCaptureMCP

final class FakeOverlayPresenter: OverlayPresenting, @unchecked Sendable {
    private(set) var shownTargets: [CaptureTarget] = []
    private(set) var hideCallCount = 0
    private(set) var dismissCallCount = 0

    func show(for target: CaptureTarget, handle: any CaptureHandle) async {
        shownTargets.append(target)
    }

    func hide() async {
        hideCallCount += 1
    }

    func dismiss() async {
        dismissCallCount += 1
    }
}
