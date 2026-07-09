protocol ContentPicking: Sendable {
    func present() async -> PickerOutcome
}
