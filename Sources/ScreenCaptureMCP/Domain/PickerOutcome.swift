enum PickerOutcome {
    case selected(CaptureTarget, any CaptureHandle)
    case cancelled
    case failed(Error)
}
