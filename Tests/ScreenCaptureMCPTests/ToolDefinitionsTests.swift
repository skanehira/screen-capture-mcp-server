import MCP
import Testing

@testable import ScreenCaptureMCP

@Test func toolDefinitionsListsSelectTargetAndCaptureTools() {
    let names = ToolDefinitions.all.map(\.name)

    #expect(names == ["select_target", "capture"])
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
