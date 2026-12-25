import SwiftSoupAdapter
import Testing

@Suite struct `Standard Tests` {
    @Test func `references are given by the name without its semicolon`() {
        let terminated = Standard.references(terminated: true)
        #expect(terminated.count == 2125)
        #expect(terminated.first { $0.name == "nvle" }?.scalars == ["\u{2264}", "\u{20D2}"])
        let legacy = Standard.references(terminated: false)
        #expect(legacy.count == 106)
        #expect(legacy.first { $0.name == "amp" }?.scalars == ["&"])
        #expect(!legacy.contains { $0.name == "nvle" })
    }

    @Test func `a number in the C1 range gives its windows-1252 character`() {
        #expect(Standard.character(numbered: 0x80) == "€")
        #expect(Standard.character(numbered: 0x81) == "\u{81}")
        #expect(Standard.character(numbered: 0) == "\u{FFFD}")
    }

    @Test func `an empty system identifier is not a missing one`() {
        let transitional = "-//W3C//DTD HTML 4.01 Transitional//EN"
        #expect(Standard.mode(name: "html", publicID: transitional, systemID: "", forceQuirks: false) == .limited)
        #expect(Standard.mode(name: "html", publicID: transitional, systemID: nil, forceQuirks: false) == .quirks)
        #expect(Standard.mode(name: "html", publicID: "", systemID: nil, forceQuirks: false) == .standard)
    }

    func page(_ text: String) -> Standard.Page {
        Standard.page(text, Array(text.utf8), recordsFaults: false, in: nil)
    }

    func sources(_ text: String) -> [String] {
        let bytes = Array(text.utf8)
        return page(text).nodes.map { node in
            node.source.map { String(decoding: bytes[$0], as: UTF8.self) } ?? "-"
        }
    }

    @Test func `a node has its source where the source holds just that node`() {
        #expect(
            sources("<html><head></head><body><P A=1>x<br>&lt;</p></body></html>")
                == [
                    "<html><head></head><body><P A=1>x<br>&lt;</p></body></html>", "<head></head>",
                    "<body><P A=1>x<br>&lt;</p></body>", "<P A=1>x<br>&lt;</p>", "x", "<br>", "&lt;",
                ]
        )
        #expect(!page("<table><tr><td>x</table>").isReordered)
    }

    @Test func `a node has no source where its content stands elsewhere`() {
        #expect(sources("<table>a</table>") == ["-", "-", "-", "a", "-"])
        #expect(sources("<div><b>x</div>y") == ["-", "-", "-", "-", "-", "x", "-", "y"])
        #expect(sources("<body><p>x</p></body>y") == ["-", "-", "-", "<p>x</p>", "x", "y"])
        #expect(page("<table>a</table>").isReordered)
        #expect(!page("<body><p>x</p></body>y").isReordered)
    }

    @Test func `a closed element that holds one left open has no source, except where its end tag may go`() {
        #expect(sources("<div><i>x</div>") == ["-", "-", "-", "-", "-", "x"])
        #expect(sources("<ul><li>x</ul>")[3] == "<ul><li>x</ul>")
    }

    @Test func `ignored tags divide a text and ignored null characters do not`() {
        func texts(_ text: String) -> [String] {
            page(text).nodes.compactMap { node in
                if case .text(let text) = node.content { text } else { nil }
            }
        }
        #expect(texts("<p>&eacute;</b>b</p>") == ["é", "b"])
        #expect(texts("<p>a\0b</p>") == ["ab"])
        #expect(sources("<p>a\0b</p>").last == "-")
    }

    @Test func `a bogus comment has no source of its own and a doctype that breaks off keeps its extent`() {
        for text in ["<p></ a></p>", "<p><!x></p>", "<p><?a?></p>"] {
            let nodes = page(text).nodes
            #expect(nodes.contains { $0.isBogus && $0.source == nil }, "\(text)")
            #expect(sources(text).contains(text), "\(text)")
        }
        let doctype = page("<!DOCTYPE html PUBLIC \"a").nodes.first
        #expect(doctype?.source == nil)
        #expect(doctype?.extent != nil)
    }

    @Test func `what the end of the input breaks off has no source`() {
        for text in ["<", "&amp", "</", "<!--a", "<!--a>", "<!--", "</ a", "<?a"] {
            #expect(sources("<i>" + text).last == "-", "\(text)")
        }
        #expect(sources("<i>a").last == "a")
        #expect(sources("<i><!--a-->").last == "<!--a-->")
    }

    @Test func `an attribute without a value is told from one with an empty value`() throws {
        guard case .element(let element) = try #require(page("<body a b=''>").nodes.last).content else { return }
        #expect(element.attributes.map(\.value) == [nil, ""])
    }
}
