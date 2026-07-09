import Foundation
import MCP

struct ToolHandlers {
    let selectTargetUseCase: SelectTargetUseCase
    let captureUseCase: CaptureUseCase

    func handleCallTool(name: String, state: inout SelectionState) async -> CallTool.Result {
        switch name {
        case "select_target":
            let message = await selectTargetUseCase.execute(state: &state)
            return CallTool.Result(content: [.text(text: message, annotations: nil, _meta: nil)], isError: false)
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
        default:
            return CallTool.Result(
                content: [.text(text: "Unknown tool: \(name)", annotations: nil, _meta: nil)], isError: true)
        }
    }
}
