import Foundation

/// The pieces that a page, a selector and a value are made of.
struct Writer {
    var random: Random
    let isXML: Bool

    static let inline = ["a", "b", "i", "em", "strong", "u", "span", "small", "code", "cite", "q", "sub", "sup", "strike", "font", "x-y", "nobr"]
    static let blocks = [
        "div", "p", "ul", "ol", "li", "dl", "dt", "dd", "blockquote", "pre", "h1", "h2", "h3", "section", "article", "nav", "header", "footer", "form",
        "fieldset", "button", "label", "center", "address", "listing", "figure", "main",
    ]
    static let tables = ["table", "caption", "colgroup", "col", "thead", "tbody", "tfoot", "tr", "td", "th"]
    static let rare = [
        "html", "head", "body", "title", "textarea", "noscript", "select", "option", "optgroup", "script", "style", "template", "svg", "math", "mi",
        "foreignObject", "desc", "frameset", "frame", "iframe", "plaintext", "xmp", "noembed", "noframes", "image", "ruby", "rt", "rp", "keygen", "marquee",
        "object", "applet", "Camel-Case", "ns:tag",
    ]
    static let empty = ["br", "hr", "img", "input", "meta", "link", "base", "wbr", "area", "embed", "source", "track", "param"]
    static let names = ["id", "class", "href", "src", "title", "alt", "width", "rel", "style", "cite", "data-x", "data-long-name", "onclick", "name", "value", "type", "align", "start", "span", "colspan", "action", "lang", "xml:lang", "xmlns", "HREF", "Class", "checked", "disabled"]
    static let values = [
        "", "a", "b c", "main", "x", "1", "-1", "http://a.example/p.png", "https://a.example/?q=1&r=2", "/rel/path", "page.html", "#top", "mailto:a@example.com",
        "ftp://example.com", "javascript:alert(1)", "JaVaScRiPt:alert(1)", " javascript:alert(1)", "java\tscript:alert(1)", "data:text/html,<b>x</b>",
        " http://a.example/ ", "vbscript:x", "&amp;", "&copy", "&notit;", "a\"b", "a'b", "a<b>c", "é", "\u{1F600}", "line\nline", "&#106;avascript:x", "color: red; x: url(a)", "//host/p",
    ]
    static let words = [
        "a", "word", "two words", "  spaced  ", "é", "日本", "\u{1F600}", "&amp;", "&lt;", "&gt;", "&quot;", "&nbsp;", "\u{A0}", "&copy;", "&copy", "&notin;", "&notit;",
        "&#128;", "&#x41;", "&#0;", "&#xD800;", "&#1114112;", "&unknown;", "&", "<", ">", "\"", "'", "\n", "\n\n", "\t", "]]>", "-->", "`", "\\",
    ]

    mutating func page() -> String {
        if isXML { return xml() }
        var text = ""
        if random.chance(30) {
            text += random.pick([
                "<!DOCTYPE html>", "<!doctype html>\n", "<!DOCTYPE html PUBLIC \"-//W3C//DTD HTML 4.01//EN\" \"http://www.w3.org/TR/html4/strict.dtd\">",
                "<!DOCTYPE html SYSTEM \"about:legacy-compat\">", "<!DOCTYPE foo>", "<?xml-stylesheet href=\"a\"?>", "\u{FEFF}<!DOCTYPE html>",
            ])
        }
        if random.chance(35) {
            text += "<html\(attributes())>\n<head>"
            for _ in 0..<random.number(0...3) {
                text += random.pick([
                    "<title>\(random.pick(Writer.words))</title>", "<meta charset=\"utf-8\">", "<base href=\"http://b.example/x/\">", "<link rel=stylesheet href=s.css>",
                    "<style>p > a { x: \"<b>\" }</style>", "<script>if (a < b && c) { \"</p>\" }</script>", "<noscript><link rel=a href=b></noscript>", "<!-- c -->",
                ])
            }
            text += "</head>\n<body\(attributes())>" + content(0) + "</body></html>"
        } else {
            for _ in 0..<random.number(1...3) { text += content(0) }
        }
        return text
    }

    mutating func content(_ depth: Int) -> String {
        (0..<random.number(0...(depth > 3 ? 2 : 4))).map { _ in node(depth) }.joined()
    }

    mutating func node(_ depth: Int) -> String {
        if depth > 5 { return random.pick(Writer.words) }
        switch random.number(0...19) {
        case 0...4: return (0..<random.number(1...4)).map { _ in random.pick(Writer.words) }.joined(separator: random.pick(["", " "]))
        case 5: return random.pick(["<!-- note -->", "<!---x-->", "<!---->", "<!--a--!>", "<!x>", "<![CDATA[a<b]]>", "<?pi a?>", "</>", "</ a>"])
        case 6, 7: return "<\(random.pick(Writer.empty))\(attributes())\(random.pick(["", "", "/", " /"]))>"
        case 8...10: return element(random.pick(Writer.inline), depth)
        case 11...14: return element(random.pick(Writer.blocks), depth)
        case 15: return table(depth)
        case 16:
            let start = "<select\(attributes())>"
            return start + (0..<random.number(0...3)).map { _ in random.chance(80) ? element("option", depth + 1) : node(depth + 1) }.joined() + "</select>"
        case 17: return element(random.pick(Writer.rare), depth)
        case 18:
            let name = random.pick(["script", "style", "textarea", "title", "xmp"])
            return "<\(name)\(attributes())>\(random.pick(["", "a < b", "<p>x</p>", "\nline\r\nline", "&amp;", "</\(name)x>", "<!--<script>x</script>-->"]))</\(name)>"
        default:
            let value = random.pick(Writer.values)
            let others = attributes()
            return "<a href=\"\(value)\"\(others)>\(content(depth + 1))</a>"
        }
    }

    mutating func element(_ name: String, _ depth: Int) -> String {
        let end = random.number(0...19)
        let start = "<\(name)\(attributes())>"
        let inner = content(depth + 1)
        return start + inner + (end == 0 ? "" : end == 1 ? "</\(random.pick(Writer.inline))>" : "</\(name)>")
    }

    mutating func table(_ depth: Int) -> String {
        var text = "<table\(attributes())>"
        if random.chance(20) { text += element("caption", depth + 1) }
        if random.chance(15) { text += "<colgroup><col span=2></colgroup>" }
        for _ in 0..<random.number(0...3) {
            text += random.chance(20) ? "<tbody>" : ""
            text += "<tr>"
            for _ in 0..<random.number(0...3) {
                let cell = random.pick(["td", "td", "th"])
                let others = attributes()
                text += "<\(cell)\(others)>" + content(depth + 2)
            }
            text += random.chance(10) ? node(depth + 1) : ""
            text += random.chance(60) ? "</tr>" : ""
        }
        return text + "</table>"
    }

    mutating func attributes() -> String {
        guard random.chance(45) else { return "" }
        var text = ""
        for _ in 0..<random.number(1...3) {
            let name = random.pick(Writer.names)
            let value = random.pick(Writer.values)
            switch random.number(0...9) {
            case 0: text += " \(name)"
            case 1: text += " \(name)=\(value.filter { !" \"'<>=`\n\t".contains($0) })"
            case 2: text += " \(name)='\(value.replacingOccurrences(of: "'", with: ""))'"
            default: text += " \(name)=\"\(value.replacingOccurrences(of: "\"", with: ""))\""
            }
        }
        return text
    }

    mutating func xml() -> String {
        var text = random.chance(60) ? "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" : ""
        if random.chance(10) { text += "<!DOCTYPE root SYSTEM \"a.dtd\">" }
        for _ in 0..<random.number(1...3) { text += xmlNode(0) }
        return text
    }

    mutating func xmlNode(_ depth: Int) -> String {
        switch random.number(0...(depth > 4 ? 3 : 9)) {
        case 0, 1: return random.pick(Writer.words)
        case 2: return random.pick(["<!-- c -->", "<![CDATA[a<b&c]]>", "<?pi a=\"b\"?>", "<!ELEMENT a (b)>"])
        case 3:
            let name = random.pick(["item", "a", "br", "Tag", "ns:x", "img", "link"])
            return "<\(name)\(attributes())/>"
        default:
            let name = random.pick(["root", "item", "a", "p", "div", "Tag", "ns:x", "title", "script", "textarea", "table", "noscript"])
            let start = "<\(name)\(attributes())>"
            var inner = ""
            for _ in 0..<random.number(0...4) { inner += xmlNode(depth + 1) }
            return start + inner + (random.chance(95) ? "</\(name)>" : "")
        }
    }

    mutating func selector() -> String {
        let tag = random.pick(Writer.inline + Writer.blocks + Writer.tables + ["a", "p", "div", "img", "body", "head", "html", "option", "input", "svg", "*", "item", "root"])
        switch random.number(0...24) {
        case 0: return tag
        case 1: return "#\(random.pick(["a", "main", "x", "1"]))"
        case 2: return ".\(random.pick(["a", "b", "c", "main"]))"
        case 3: return "\(tag)[\(random.pick(Writer.names))]"
        case 4:
            let name = random.pick(Writer.names)
            let relation = random.pick(["=", "!=", "^=", "$=", "*="])
            return "[\(name)\(relation)\(random.pick(["a", "http", "1", "png", "x", "main"]))]"
        case 5:
            let relation = random.pick([">", "+", "~", " "])
            return "\(tag) \(relation) \(random.pick(Writer.blocks))"
        case 6:
            let kind = random.pick(["eq", "lt", "gt"])
            return "\(tag):\(kind)(\(random.number(0...3)))"
        case 7: return "\(tag):has(\(random.pick(Writer.inline)))"
        case 8: return "\(tag):not(.\(random.pick(["a", "main"])))"
        case 9: return "\(tag):contains(word)"
        case 10: return "\(tag):containsOwn(a)"
        case 11: return "\(tag):matches((?i)wo.d)"
        case 12: return "\(tag):\(random.pick(["first-child", "last-child", "only-child", "first-of-type", "last-of-type", "only-of-type", "empty", "root"]))"
        case 13:
            let kind = random.pick(["nth-child", "nth-last-child", "nth-of-type", "nth-last-of-type"])
            return "\(tag):\(kind)(\(random.pick(["1", "2n", "odd", "even", "2n+1", "-n+2"])))"
        case 14: return "[^data-]"
        case 15: return "\(tag), \(random.pick(Writer.blocks))"
        case 16: return "[\(random.pick(Writer.names))~=(?i)^a]"
        case 17: return "\(tag):containsData(a)"
        case 18: return random.pick(["ns|tag", "*|x", "ns|x"])
        case 19: return random.chance(30) ? random.pick(["div[", "::", ":nth-child(x)", "a >", ">", "", ":unknown"]) : tag
        default: return tag
        }
    }

    mutating func value() -> String {
        switch random.number(0...3) {
        case 0: return random.pick(Writer.words)
        case 1: return random.pick(Writer.values)
        case 2: return random.pick(["div", "span", "p", "td", "li", "a", "x-y"])
        default: return random.pick(["<b>x</b>", "<p>a<p>b", "<div></div>", "<td>c</td>", "text &amp; <i>i</i>", "<li>l", "<!-- c -->", "<a href=x>y</a>", "<tr><td>z"])
        }
    }

    static let pieces = [
        "<", ">", "/", "</", "<!", "<!--", "-->", "=", "\"", "'", " ", "\r\n", "\r", "\n", "\0", "&", ";", "<p>", "</p>", "</br>", "<br>", "<div>", "</div>", "<a>", "</a>", "<b>",
        "</b>", "<i>", "<table>", "</table>", "<td>", "<tr>", "<select>", "<option>", "<title>", "</title>", "<textarea>", "<noscript>", "<head>", "</head>", "<body>", "<svg>", "<math>",
        "<template>", "<form>", "</form>", "<button>", "<li>", "<h1>", "<image>", "<script>", "</script>", "<style>", "<frameset>", "<plaintext>", "a=1 A=2", " />", "é",
    ]

    static func broken(_ text: String, _ random: inout Random) -> String {
        var scalars = Array(text.unicodeScalars)
        let place = random.number(0...scalars.count)
        switch random.number(0...4) {
        case 0, 1: scalars.insert(contentsOf: Array(random.pick(pieces).unicodeScalars), at: place)
        case 2: scalars.removeSubrange(place..<min(scalars.count, place + random.number(1...6)))
        case 3: scalars.removeSubrange(place...)
        default:
            let end = min(scalars.count, place + random.number(1...16))
            let moved = Array(scalars[place..<end])
            scalars.insert(contentsOf: moved, at: random.number(0...scalars.count))
        }
        var broken = String.UnicodeScalarView()
        broken.append(contentsOf: scalars)
        return String(broken)
    }
}
