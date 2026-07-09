struct SelectionState {
    private(set) var currentTarget: CaptureTarget?
    private(set) var currentHandle: (any CaptureHandle)?

    var isSelected: Bool { currentTarget != nil }

    mutating func select(_ target: CaptureTarget, handle: any CaptureHandle) {
        currentTarget = target
        currentHandle = handle
    }

    mutating func clear() {
        currentTarget = nil
        currentHandle = nil
    }
}
