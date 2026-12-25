import Foundation

extension Page {
    /// Each difference the README lists, as a change that takes its cause out of the page and leaves the rest.
    static let causes: [(name: String, without: (Page) -> Page)] = [
        ("a slash at the end of a tag", { $0.replacing("(<[A-Za-z][^<>]*?)/+>", "$1>") }),
        ("a title or textarea without an end tag", { $0.renamed("title", where: unclosed).renamed("textarea", where: unclosed) }),
        ("a noscript element", { $0.renamed("noscript") }),
        ("a carriage return", { $0.replacing("\\r\\n?", "\n").replacing("&#(13|[xX][dD]);", "x", inValues: true) }),
        ("a comment that starts with three hyphens", { $0.replacing("<!---+", "<!--") }),
        ("a null character", { $0.replacing("\\x{0}", "") }),
        ("an attribute name in capitals", { $0.replacing("(?<=[ /\"'])HREF(?![A-Za-z-])", "href").replacing("(?<=[ /\"'])Class(?![A-Za-z-])", "class") }),
        ("a second html or body tag", { $0.tagsOnce() }),
        ("a frameset tag", { $0.renamed("frameset") }),
        ("an image tag", { $0.replacing("(?i)(</?)image(?![A-Za-z-])", "$1img") }),
        ("a character reference that names no character", { $0.replacing("&#(0+(?![0-9xX])|0*[0-9]{7,}|[xX]0*[dD][89a-fA-F][0-9a-fA-F]{2});?", "x", inValues: true) }),
        ("white space before the body", { $0.startingAtOnce() }),
        ("text at the end of the page", { $0.ended() }),
        ("markup that breaks the rules of HTML", { $0.valid() }),
        ("a select element", { $0.renamed("select").selectionAside() }),
        ("a page written back as its source has it", { $0.indented() }),
    ]

    /// The page made again from its seed with every element closed and where it may stand, and every value put into it
    /// whole.
    private func valid() -> Page {
        guard !isXML else { return self }
        var page = self
        var writer = Writer(random: start, isXML: false)
        page.text = writer.validPage()
        page.context = "div"
        page.edits = edits.map { edit in
            Edit(selector: edit.selector, kind: edit.kind, value: [4, 5, 6, 7, 8, 10].contains(edit.kind) ? "<span>x</span>" : edit.value)
        }
        return page
    }

    private func indented() -> Page {
        var page = self
        page.output.prettyPrint = true
        return page
    }

    private func tagsOnce() -> Page {
        var page = self
        for name in ["html", "body"] {
            guard let first = page.text.range(of: "<\(name)(?![A-Za-z-])", options: [.regularExpression, .caseInsensitive]) else { continue }
            let early = page.text[..<first.lowerBound].contains { !$0.isWhitespace }
            let rest = String(page.text[first.upperBound...])
                .replacingOccurrences(of: "(?i)<\(name)(?![A-Za-z-])", with: "<x-\(name)", options: .regularExpression)
            page.text = page.text[..<first.lowerBound] + (early ? "<x-\(name)" : String(page.text[first])) + rest
        }
        return page
    }

    private func selectionAside() -> Page {
        var page = self
        if context == "select" { page.context = "div" }
        return page
    }

    /// What stands before the body: white space, comments, a doctype and the elements of the head.
    private static let ahead = "^(" + [
        "\u{FEFF}", "<!--(?s:.*?)-->", "<[!?][^>]*>", "<(title|style|script|x-noscript|template)\\b[^<>]*>(?s:.*?)</\\2>",
        "</?(html|head|meta|link|base)\\b(?:\"[^\"]*\"|'[^']*'|[^'\">])*>", "[ \\t\\r\\n\\u000C]+", "&#(9|10|13|32);",
    ].joined(separator: "|") + ")"

    private func startingAtOnce() -> Page {
        var page = self
        var rest = text[...]
        var kept = ""
        while let found = rest.range(of: Page.ahead, options: [.regularExpression, .caseInsensitive]) {
            let piece = rest[found]
            if piece.first == "<" || piece.first == "\u{FEFF}" { kept += piece }
            rest = rest[found.upperBound...]
        }
        page.text = kept + rest
        return page
    }

    private func ended() -> Page {
        var page = self
        if !text.hasSuffix(">") { page.text += "<br>" }
        return page
    }

    private static func unclosed(_ name: String, _ text: String) -> Bool {
        func count(_ start: String) -> Int { text.lowercased().components(separatedBy: start).count - 1 }
        return count("<\(name)") != count("</\(name)")
    }

    private func replacing(_ pattern: String, _ other: String, inValues: Bool = false) -> Page {
        var page = self
        func change(_ text: String) -> String { text.replacingOccurrences(of: pattern, with: other, options: .regularExpression) }
        page.text = change(text)
        if inValues { page.edits = edits.map { Edit(selector: $0.selector, kind: $0.kind, value: change($0.value)) } }
        return page
    }

    private func renamed(_ name: String, where applies: (String, String) -> Bool = { _, _ in true }) -> Page {
        applies(name, text) ? replacing("(?i)(</?)\(name)(?![A-Za-z-])", "$1x-\(name)") : self
    }
}
