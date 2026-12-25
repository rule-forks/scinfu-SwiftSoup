import Foundation

/// A page that keeps the rules of HTML, from the same seed as a page that may not: every element is closed and stands
/// where it may.
extension Writer {
    static let plain = ["a", "word", "two words", "é", "日本", "\u{1F600}", "&amp;", "&lt;", "&gt;", "&quot;", "&nbsp;", "&copy;", "&#x41;", "\"", "'", ">", "\n", "`", "\\"]

    mutating func validPage() -> String {
        var text = random.chance(30) ? "<!DOCTYPE html>" : ""
        if random.chance(35) {
            text += "<html><head>"
            for _ in 0..<random.number(0...3) {
                text += random.pick([
                    "<title>word</title>", "<meta charset=\"utf-8\">", "<base href=\"http://b.example/x/\">", "<link rel=\"stylesheet\" href=\"s.css\">",
                    "<style>p > a { x: \"<b>\" }</style>", "<script>if (a < b && c) { \"</p>\" }</script>", "<!-- c -->",
                ])
            }
            text += "</head><body\(validAttributes())>" + flow(0) + "</body></html>"
        } else {
            text += "<body>" + flow(0) + "</body>"
        }
        return text
    }

    private mutating func flow(_ depth: Int) -> String {
        (0..<random.number(1...(depth > 2 ? 2 : 4))).map { _ in block(depth) }.joined()
    }

    private mutating func phrase(_ depth: Int, linked: Bool = false) -> String {
        (0..<random.number(0...3)).map { _ in
            switch random.number(0...(depth > 3 ? 4 : 9)) {
            case 0...3: return random.pick(Writer.plain)
            case 4: return "<\(random.pick(["br", "img", "input", "wbr", "embed"]))\(validAttributes())>"
            case 5: return "<!-- note -->"
            case 6, 7:
                let name = random.pick(["b", "i", "em", "strong", "u", "span", "small", "code", "cite", "q", "sub", "sup"])
                return element(name, phrase(depth + 1, linked: linked))
            case 8: return linked ? "word" : element("a", phrase(depth + 1, linked: true), href: true)
            default: return "<select\(validAttributes())>" + (0..<random.number(0...3)).map { _ in element("option", random.pick(["a", "word", "é"])) }.joined() + "</select>"
            }
        }.joined()
    }

    private mutating func element(_ name: String, _ inside: String, href: Bool = false) -> String {
        var start = "<\(name)"
        if href { start += " href=\"\(Writer.quotable(random.pick(Writer.values)))\"" }
        let others = validAttributes(without: href ? ["href"] : [])
        return "\(start)\(others)>\(inside)</\(name)>"
    }

    private mutating func block(_ depth: Int) -> String {
        switch random.number(0...(depth > 2 ? 4 : 11)) {
        case 0: return phrase(depth)
        case 1, 2: return element(random.pick(["p", "h1", "h2", "h3"]), phrase(depth))
        case 3: return element("pre", "a  b\n c" + phrase(depth))
        case 4: return element("textarea", "a &lt; b") + element("iframe", "")
        case 5, 6: return element(random.pick(["div", "section", "article", "nav", "header", "footer", "blockquote", "figure", "main", "center"]), flow(depth + 1))
        case 7: return element(random.pick(["ul", "ol"]), (0..<random.number(0...3)).map { _ in element("li", flow(depth + 1)) }.joined())
        case 8: return element("dl", element("dt", phrase(depth)) + element("dd", flow(depth + 1)))
        case 9:
            let rows = (0..<random.number(1...3)).map { _ in
                element("tr", (0..<random.number(1...3)).map { _ in element(random.pick(["td", "th"]), flow(depth + 1)) }.joined())
            }.joined()
            return element("table", element("caption", phrase(depth)) + element("tbody", rows))
        case 10: return element(random.pick(["x-y", "label", "fieldset", "ruby"]), phrase(depth))
        default: return element("template", element("p", "a")) + "<svg><desc>a</desc></svg>"
        }
    }

    private static func quotable(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "")
    }

    private mutating func validAttributes(without: [String] = []) -> String {
        guard random.chance(45) else { return "" }
        var text = ""
        var taken = Set(without)
        for _ in 0..<random.number(1...3) {
            let name = random.pick(Writer.names)
            let value = Writer.quotable(random.pick(Writer.values))
            guard !["HREF", "Class", "xmlns", "xml:lang"].contains(name), taken.insert(name).inserted else { continue }
            text += random.chance(10) ? " \(name)" : " \(name)=\"\(value)\""
        }
        return text
    }
}
