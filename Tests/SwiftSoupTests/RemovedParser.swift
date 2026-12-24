import XCTest
@testable import SwiftSoup

// The original's tests reach into the original's HTML parser. This fork reads HTML with whatwg-html, so those members
// are gone. They stand here so that the original's test files compile unchanged; a test that calls one fails.

struct RemovedParserError: Error {
    let member: String
}

enum RemovedParserState {
    case InBody
}

extension HtmlTreeBuilder {
    private func removed<Value>(_ value: Value, _ member: String = #function) -> Value {
        XCTFail("This fork has no HtmlTreeBuilder.\(member): whatwg-html reads the HTML")
        return value
    }

    func transition(_ state: RemovedParserState) { removed(()) }
    func isFosterInserts() -> Bool { removed(false) }
    func markStructuralChange(_ node: Node? = nil) { removed(()) }
    func appendFragmentNode(_ node: Node, to parent: Element) { removed(()) }

    func push(_ element: Element) throws { throw RemovedParserError(member: #function) }
    @discardableResult func pop() -> Element { removed(doc) }
    func onStack(_ element: Element) -> Bool { removed(false) }
    func aboveOnStack(_ element: Element) -> Element? { removed(nil) }
    func getFromStack(_ name: String) -> Element? { removed(nil) }
    @discardableResult func removeFromStack(_ element: Element) -> Bool { removed(false) }
    func popStackToClose(_ name: [UInt8]) { removed(()) }
    func clearStackToTableContext() { removed(()) }
    func inScope(_ name: String) throws -> Bool { throw RemovedParserError(member: #function) }
    func inScope(_ name: [UInt8], _ extras: ParsingStrings) throws -> Bool { throw RemovedParserError(member: #function) }
    func inButtonScope(_ name: String) throws -> Bool { throw RemovedParserError(member: #function) }

    func lastFormattingElement() -> Element? { removed(nil) }
    func pushActiveFormattingElements(_ element: Element) throws { throw RemovedParserError(member: #function) }
    func isInActiveFormattingElements(_ element: Element) -> Bool { removed(false) }
    func insertMarkerToFormattingElements() throws { throw RemovedParserError(member: #function) }
    func clearFormattingElementsToLastMarker() { removed(()) }
    func removeFromActiveFormattingElements(_ element: Element) { removed(()) }
}
