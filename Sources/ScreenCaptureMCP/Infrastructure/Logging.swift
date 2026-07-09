import Foundation

// Debug/error logging must never touch stdout: the MCP stdio transport uses stdout
// exclusively for JSON-RPC framing, and any stray text there corrupts the protocol.
func logErr(_ message: String) {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
}
