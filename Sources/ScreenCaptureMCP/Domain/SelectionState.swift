struct SelectionState {
    private(set) var currentTarget: CaptureTarget?

    var isSelected: Bool { currentTarget != nil }

    mutating func select(_ target: CaptureTarget) {
        currentTarget = target
    }

    mutating func clear() {
        currentTarget = nil
    }
}
