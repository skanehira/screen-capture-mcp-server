import Foundation
import MCP

struct ToolHandlers {
    let selectTargetUseCase: SelectTargetUseCase
    let captureUseCase: CaptureUseCase
    let endCaptureUseCase: EndCaptureUseCase

    func handleCallTool(name: String, state: inout SelectionState) async -> CallTool.Result {
        switch name {
        case "select_target":
            let result = await selectTargetUseCase.execute(state: &state)
            return CallTool.Result(
                content: [.text(text: result.message, annotations: nil, _meta: nil)], isError: result.isError)
        case "capture":
            switch await captureUseCase.execute(state: &state) {
            case .image(let data, let mimeType):
                return CallTool.Result(
                    content: [
                        .image(data: data.base64EncodedString(), mimeType: mimeType, annotations: nil, _meta: nil)
                    ],
                    isError: false
                )
            case .message(let text, let isError):
                return CallTool.Result(content: [.text(text: text, annotations: nil, _meta: nil)], isError: isError)
            }
        case "end_capture":
            let result = await endCaptureUseCase.execute(state: &state)
            return CallTool.Result(
                content: [.text(text: result.message, annotations: nil, _meta: nil)], isError: result.isError)
        default:
            return CallTool.Result(
                content: [.text(text: "Unknown tool: \(name)", annotations: nil, _meta: nil)], isError: true)
        }
    }
}
