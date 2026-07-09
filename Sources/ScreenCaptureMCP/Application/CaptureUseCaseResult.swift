import Foundation

enum CaptureUseCaseResult: Equatable {
    case image(Data, mimeType: String)
    case message(String, isError: Bool)
}
