import Foundation
import SwiftSoup

/// One input: a page, how it is read, what is selected in it, how it is changed and how it is written.
struct Page {
    var text: String
    let isXML: Bool
    var preservesTags: Bool
    var preservesAttributes: Bool
    var selectors: [String]
    var edits: [Edit]
    var output: Output
    var context: String
    /// Where the text of the page was made from.
    let start: Random

    struct Edit {
        let selector: String
        let kind: Int
        var value: String
    }

    struct Output {
        var prettyPrint: Bool
        let outline: Bool
        let xmlSyntax: Bool
        let escape: Int
        let indent: UInt

        var settings: OutputSettings {
            let settings = OutputSettings()
                .prettyPrint(pretty: prettyPrint)
                .outline(outlineMode: outline)
                .escapeMode([Entities.EscapeMode.xhtml, .base, .extended][escape])
                .indentAmount(indentAmount: indent)
            return xmlSyntax ? settings.syntax(syntax: .xml) : settings
        }
    }

    init(_ random: inout Random) {
        isXML = random.chance(15)
        preservesTags = random.chance(15)
        preservesAttributes = random.chance(15)
        start = random
        var writer = Writer(random: random, isXML: isXML)
        text = writer.page()
        selectors = (0..<writer.random.number(2...6)).map { _ in writer.selector() }
        edits = (0..<writer.random.number(1...5)).map { _ in
            Edit(selector: writer.selector(), kind: writer.random.number(0...14), value: writer.value())
        }
        output = Output(
            prettyPrint: writer.random.chance(60),
            outline: writer.random.chance(15),
            xmlSyntax: writer.random.chance(10),
            escape: writer.random.number(0...2),
            indent: UInt(writer.random.number(0...3))
        )
        context = writer.random.pick(["div", "body", "table", "tbody", "tr", "td", "select", "ul", "head", "html", "p", "textarea", "title", "svg"])
        random = writer.random
        if random.chance(35) {
            for _ in 0..<random.pick([1, 1, 1, 2, 3]) { text = Writer.broken(text, &random) }
        }
    }

    var shown: String {
        "\(isXML ? "XML" : "HTML") case \(preservesTags ? 1 : 0)\(preservesAttributes ? 1 : 0) context \(context) "
            + "selectors \(selectors) edits \(edits.map { "\($0.kind) \($0.selector) \($0.value.debugDescription)" }) "
            + "output \(output.prettyPrint) \(output.outline) \(output.xmlSyntax) \(output.escape) \(output.indent): \(text)"
    }

    var parser: Parser {
        let parser = isXML ? Parser.xmlParser() : Parser.htmlParser()
        if preservesTags || preservesAttributes { parser.settings(ParseSettings(preservesTags, preservesAttributes)) }
        return parser
    }

    func document() throws -> Document {
        try parser.parseInput(text, "http://example.com/dir/page.html")
    }
}
