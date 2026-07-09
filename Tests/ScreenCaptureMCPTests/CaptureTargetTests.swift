import Testing

@testable import ScreenCaptureMCP

@Test func captureTargetsWithSameFieldsAreEqual() {
    let a = CaptureTarget(osIdentifier: "42", kind: .window, displayName: "Terminal")
    let b = CaptureTarget(osIdentifier: "42", kind: .window, displayName: "Terminal")

    #expect(a == b)
}

@Test func captureTargetsWithDifferentFieldsAreNotEqual() {
    let a = CaptureTarget(osIdentifier: "42", kind: .window, displayName: "Terminal")
    let b = CaptureTarget(osIdentifier: "43", kind: .window, displayName: "Terminal")

    #expect(a != b)
}
