enum CaptureOutcome {
    case captured(Capture)
    case targetUnavailable
    case captureFailed(CaptureFailureReason)
}

enum CaptureFailureReason {
    case permissionDenied
    case other(underlying: Error)
}
