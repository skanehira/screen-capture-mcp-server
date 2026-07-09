import AppKit
import MCP

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Foundation.Notification) {
        NSApp.setActivationPolicy(.accessory)
        logErr("[app] launched, pid=\(ProcessInfo.processInfo.processIdentifier)")

        Task {
            var state = SelectionState()

            let contentPicker = ContentPickerAdapter()
            let overlayPresenter = SelectionOverlayWindow()

            let handlers = ToolHandlers(
                selectTargetUseCase: SelectTargetUseCase(
                    contentPicker: contentPicker,
                    overlayPresenter: overlayPresenter
                ),
                captureUseCase: CaptureUseCase(
                    contentPicker: contentPicker,
                    screenCapturer: ScreenCaptureAdapter(),
                    overlayPresenter: overlayPresenter
                ),
                endCaptureUseCase: EndCaptureUseCase(overlayPresenter: overlayPresenter)
            )

            let server = Server(
                name: "screen-capture-mcp-server",
                version: "0.1.0",
                capabilities: .init(tools: .init(listChanged: false))
            )

            await server.withMethodHandler(ListTools.self) { _ in
                .init(tools: ToolDefinitions.all)
            }

            await server.withMethodHandler(CallTool.self) { params in
                await handlers.handleCallTool(name: params.name, state: &state)
            }

            let transport = StdioTransport()
            do {
                try await server.start(transport: transport)
                logErr("[app] MCP server started over stdio")
            } catch {
                logErr("[app] MCP server failed to start: \(error)")
            }
        }
    }
}

let delegate = AppDelegate()
let app = NSApplication.shared
app.delegate = delegate
app.run()
