import AppKit
import Foundation
import ScreenCaptureKit

final class ContentPickerAdapter: NSObject, ContentPicking, SCContentSharingPickerObserver, @unchecked Sendable {
    private var continuation: CheckedContinuation<PickerOutcome, Never>?
    private let lock = NSLock()

    @MainActor
    func present() async -> PickerOutcome {
        let picker = SCContentSharingPicker.shared
        var config = SCContentSharingPickerConfiguration()
        config.allowedPickerModes = [.singleWindow, .singleDisplay]
        picker.defaultConfiguration = config
        picker.isActive = true
        picker.add(self)

        logErr("[ContentPickerAdapter] presenting picker")
        let outcome = await withCheckedContinuation { (cont: CheckedContinuation<PickerOutcome, Never>) in
            lock.lock()
            self.continuation = cont
            lock.unlock()
            picker.present()
        }

        picker.isActive = false
        picker.remove(self)
        return outcome
    }

    private func resume(with outcome: PickerOutcome) {
        lock.lock()
        let cont = continuation
        continuation = nil
        lock.unlock()
        cont?.resume(returning: outcome)
    }

    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?
    ) {
        logErr("[ContentPickerAdapter] didUpdateWith filter")
        let target = Self.captureTarget(from: filter)
        resume(with: .selected(target, ScreenCaptureKitHandle(filter: filter)))
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        logErr("[ContentPickerAdapter] cancelled")
        resume(with: .cancelled)
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        logErr("[ContentPickerAdapter] failed to start: \(error)")
        resume(with: .failed(error))
    }

    private static func captureTarget(from filter: SCContentFilter) -> CaptureTarget {
        if #available(macOS 15.2, *) {
            if let window = filter.includedWindows.first {
                let appName = window.owningApplication?.applicationName ?? "Unknown App"
                let title = window.title ?? ""
                let displayName = title.isEmpty ? appName : "\(appName) — \(title)"
                return CaptureTarget(osIdentifier: String(window.windowID), kind: .window, displayName: displayName)
            }
            if let display = filter.includedDisplays.first {
                return CaptureTarget(
                    osIdentifier: String(display.displayID), kind: .display,
                    displayName: "Display \(display.displayID)")
            }
        }

        // Fallback for macOS 15.0-15.1, where includedWindows/includedDisplays are unavailable
        // and only the coarse style (window vs. display) can be determined.
        switch filter.style {
        case .display:
            return CaptureTarget(osIdentifier: UUID().uuidString, kind: .display, displayName: "Display")
        default:
            return CaptureTarget(osIdentifier: UUID().uuidString, kind: .window, displayName: "Window")
        }
    }
}
