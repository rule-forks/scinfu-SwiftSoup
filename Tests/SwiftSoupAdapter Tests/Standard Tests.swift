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

    @Test func `foreign names get the spelling of their own vocabulary`() {
        #expect(Standard.element("foreignobject", in: .svg) == "foreignObject")
        #expect(Standard.element("foreignobject", in: .mathml) == "foreignobject")
        #expect(Standard.attribute("viewbox", in: .svg) == "viewBox")
        #expect(Standard.attribute("xlink:href", in: .svg) == "xlink:href")
        #expect(Standard.attribute("definitionurl", in: .mathml) == "definitionURL")
    }
}
