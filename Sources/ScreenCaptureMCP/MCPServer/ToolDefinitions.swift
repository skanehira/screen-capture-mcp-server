import MCP

enum ToolDefinitions {
    static let selectTarget = Tool(
        name: "select_target",
        description: "Present the native window/display picker and set it as the current capture target.",
        inputSchema: .object(["type": .string("object"), "properties": .object([:])])
    )

    static let capture = Tool(
        name: "capture",
        description:
            "Capture the current target (auto-selecting one via the picker if none is selected) and return the image.",
        inputSchema: .object(["type": .string("object"), "properties": .object([:])])
    )

    static let endCapture = Tool(
        name: "end_capture",
        description: "End the capture session: clear the current selection and dismiss the overlay.",
        inputSchema: .object(["type": .string("object"), "properties": .object([:])])
    )

    static let all: [Tool] = [selectTarget, capture, endCapture]
}
