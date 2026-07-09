import MCP
import Testing

@testable import ScreenCaptureMCP

@Test func toolDefinitionsListsSelectTargetCaptureAndEndCaptureTools() {
    let names = ToolDefinitions.all.map(\.name)

    #expect(names == ["select_target", "capture", "end_capture"])
}

@Test func selectTargetToolHasExpectedDescriptionAndEmptyInputSchema() {
    let tool = ToolDefinitions.all.first { $0.name == "select_target" }

    #expect(
        tool?.description
            == "Present the native window/display picker and set it as the current capture target.")
    #expect(tool?.inputSchema == .object(["type": .string("object"), "properties": .object([:])]))
}

@Test func captureToolHasExpectedDescriptionAndEmptyInputSchema() {
    let tool = ToolDefinitions.all.first { $0.name == "capture" }

    #expect(
        tool?.description
            == "Capture the current target (auto-selecting one via the picker if none is selected) and return the image."
    )
    #expect(tool?.inputSchema == .object(["type": .string("object"), "properties": .object([:])]))
}

@Test func endCaptureToolHasExpectedDescriptionAndEmptyInputSchema() {
    let tool = ToolDefinitions.all.first { $0.name == "end_capture" }

    #expect(
        tool?.description
            == "End the capture session: clear the current selection and dismiss the overlay.")
    #expect(tool?.inputSchema == .object(["type": .string("object"), "properties": .object([:])]))
}
