import Foundation
import SwiftSoup

/// Each whitelist of the library, and what it lets through: a tag, an attribute or an address it does not allow is said by name.
enum Cleaning {
    struct Allowed {
        let tags: Set<String>
        let attributes: Set<String>
        let addresses: [String: [String]]
    }

    static let text = Set(["b", "em", "i", "strong", "u"])
    static let basic = text.union(["a", "blockquote", "br", "cite", "code", "dd", "dl", "dt", "li", "ol", "p", "pre", "q", "small", "span", "strike", "sub", "sup", "ul"])
    static let relaxed = basic.union(["caption", "col", "colgroup", "div", "h1", "h2", "h3", "h4", "h5", "h6", "img", "table", "tbody", "td", "tfoot", "th", "thead", "tr"])
    static let web = ["http:", "https:"]
    static let links = ["ftp:", "http:", "https:", "mailto:"]
    static let image = Set(["img align", "img alt", "img height", "img src", "img title", "img width"])
    static let quoted = Set(["a href", "a rel", "blockquote cite", "q cite"])

    static func lists() throws -> [(name: String, list: Whitelist, allowed: Allowed?)] {
        let basicAllowed = Allowed(tags: basic, attributes: quoted, addresses: ["a href": links, "blockquote cite": web])
        return [
            ("none", Whitelist.none(), Allowed(tags: [], attributes: [], addresses: [:])),
            ("simple text", try Whitelist.simpleText(), Allowed(tags: text, attributes: [], addresses: [:])),
            ("basic", try Whitelist.basic(), basicAllowed),
            ("images", try Whitelist.basicWithImages(), Allowed(tags: basic.union(["img"]), attributes: quoted.union(image), addresses: ["a href": links, "blockquote cite": web, "img src": web])),
            (
                "relaxed", try Whitelist.relaxed(),
                Allowed(
                    tags: relaxed,
                    attributes: quoted.union(image).union([
                        "a title", "col span", "col width", "colgroup span", "colgroup width", "ol start", "ol type", "table summary", "table width", "td abbr", "td axis",
                        "td colspan", "td rowspan", "td width", "th abbr", "th axis", "th colspan", "th rowspan", "th scope", "th width", "ul type",
                    ]),
                    addresses: ["a href": links, "blockquote cite": web, "img src": web, "q cite": web]
                )
            ),
            ("relative", try Whitelist.basic().preserveRelativeLinks(true).urlWhitespace(.strict), basicAllowed),
            (
                "own", try Whitelist.relaxed().addTags("script", "style", "title", "textarea", "noscript", "select", "option", "iframe", "svg", "math", "template").addAttributes(":all", "class", "style")
                    .addCSSProperties(":all", "color").removeTags("table"),
                nil
            ),
        ]
    }

    static func beyond(_ allowed: Allowed, _ element: Element, into found: inout [String], _ depth: Int = 0) {
        for child in element.children().array() {
            let tag = child.tagName()
            if !allowed.tags.contains(tag) { found.append("tag \(tag)") }
            for attribute in child.getAttributes().map({ Array($0) }) ?? [] {
                let name = "\(tag) \(attribute.getKey())"
                if !allowed.attributes.contains(name) { found.append("attribute \(name)") }
                if let starts = allowed.addresses[name] {
                    let value = attribute.getValue().lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                    let isRelative = !value.prefix { !"/?#".contains($0) }.contains(":")
                    if !starts.contains(where: value.hasPrefix), !isRelative { found.append("address \(name) \(value.debugDescription)") }
                }
            }
            if depth < 600 { beyond(allowed, child, into: &found, depth + 1) }
        }
    }

    static func all(_ page: Page) throws -> String {
        guard !page.isXML else { return "" }
        var said: [String] = []
        for (name, list, allowed) in try lists() {
            let cleaned = try SwiftSoup.clean(page.text, "http://example.com/dir/", list, page.output.settings) ?? "no body"
            said.append("\(name) \(try SwiftSoup.isValid(page.text, list))\n\(cleaned)")
            guard let allowed else { continue }
            var found: [String] = []
            for markup in [try SwiftSoup.clean(page.text, "http://example.com/dir/", list) ?? "", cleaned] {
                if let body = try SwiftSoup.parseBodyFragment(markup, "http://example.com/dir/").body() { beyond(allowed, body, into: &found) }
            }
            if !found.isEmpty { said.append("\(name) LETS THROUGH \(found)") }
        }
        let document = try page.document()
        let both = Cleaner(headWhitelist: try Whitelist.relaxed().addTags("title", "meta", "base"), bodyWhitelist: try Whitelist.basic())
        said.append(try both.clean(document).outerHtml())
        said.append("\(try both.isValid(document))")
        return said.joined(separator: "\n\u{1}\n")
    }
}
