import Testing

@testable import ScreenCaptureMCP

@Test func selectionStateStartsUnselected() {
    let state = SelectionState()
    #expect(state.isSelected == false)
    #expect(state.currentTarget == nil)
}

@Test func selectSetsCurrentTargetAndMarksSelected() {
    var state = SelectionState()
    let target = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")

    state.select(target)

    #expect(state.isSelected == true)
    #expect(state.currentTarget == target)
}

@Test func selectAgainReplacesCurrentTarget() {
    var state = SelectionState()
    let first = CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal")
    let second = CaptureTarget(osIdentifier: "2", kind: .display, displayName: "Built-in Display")

    state.select(first)
    state.select(second)

    #expect(state.currentTarget == second)
}

@Test func clearResetsToUnselected() {
    var state = SelectionState()
    state.select(CaptureTarget(osIdentifier: "1", kind: .window, displayName: "Terminal"))

    state.clear()

    #expect(state.isSelected == false)
    #expect(state.currentTarget == nil)
}
