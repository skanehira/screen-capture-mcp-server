struct DummyError: Error, CustomStringConvertible {
    var description: String { "picker unavailable" }
}
