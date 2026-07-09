import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

struct ScreenCaptureAdapter: ScreenCapturing {
    func capture(_ handle: any CaptureHandle) async -> CaptureOutcome {
        guard let handle = handle as? ScreenCaptureKitHandle else {
            return .captureFailed(.other(underlying: ScreenCaptureAdapterError.invalidHandle))
        }

        let configuration = SCStreamConfiguration()
        do {
            let cgImage = try await SCScreenshotManager.captureImage(
                contentFilter: handle.filter, configuration: configuration)
            guard let pngData = Self.encodePNG(cgImage) else {
                return .captureFailed(.other(underlying: ScreenCaptureAdapterError.encodingFailed))
            }
            return .captured(Capture(imageData: pngData, mimeType: "image/png", takenAt: Date()))
        } catch let error as SCStreamError {
            logErr("[ScreenCaptureAdapter] capture failed: \(error)")
            switch error.code {
            case .userDeclined:
                return .captureFailed(.permissionDenied)
            case .noWindowList, .noDisplayList, .noCaptureSource:
                return .targetUnavailable
            default:
                return .captureFailed(.other(underlying: error))
            }
        } catch {
            logErr("[ScreenCaptureAdapter] capture failed: \(error)")
            return .captureFailed(.other(underlying: error))
        }
    }

    private static func encodePNG(_ image: CGImage) -> Data? {
        let mutableData = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                mutableData, UTType.png.identifier as CFString, 1, nil)
        else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return mutableData as Data
    }
}

enum ScreenCaptureAdapterError: Error, CustomStringConvertible {
    case invalidHandle
    case encodingFailed

    var description: String {
        switch self {
        case .invalidHandle: return "Internal error: capture handle was not produced by this adapter."
        case .encodingFailed: return "Failed to encode the captured image as PNG."
        }
    }
}
