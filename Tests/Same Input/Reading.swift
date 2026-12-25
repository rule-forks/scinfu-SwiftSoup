import Foundation
import SwiftSoup

/// What each operation finds out, as text.
enum Reading {
    static func node(_ node: Node, into text: inout String, _ depth: Int = 0) {
        let pad = String(repeating: " ", count: min(depth, 40))
        switch node {
        case let element as Element:
            let attributes = element.getAttributes().map { Array($0) } ?? []
            text += "\(pad)<\(element.tagName())"
            for attribute in attributes { text += " \(attribute.getKey())=\(attribute.getValue().debugDescription)" }
            text += ">\n"
        case let node as TextNode: text += "\(pad)text \(node.getWholeText().debugDescription)\n"
        case let node as DataNode: text += "\(pad)data \(node.getWholeData().debugDescription)\n"
        case let node as Comment: text += "\(pad)comment \(node.getData().debugDescription)\n"
        default: text += "\(pad)\(node.nodeName()) \(((try? node.outerHtml()) ?? "?").debugDescription)\n"
        }
        if depth < 600 { for child in node.getChildNodes() { self.node(child, into: &text, depth + 1) } }
    }

    static func tree(_ document: Document) throws -> String {
        var text = "quirks \(document.quirksMode())\n"
        node(document, into: &text)
        return text
    }

    static func text(_ document: Document) throws -> String {
        var found = [
            try document.title(), try document.text(), try document.body()?.text() ?? "no body", try document.head()?.html() ?? "no head",
            document.body()?.ownText() ?? "", document.data(),
        ]
        for element in try document.getAllElements().array().prefix(40) {
            found.append("\(element.tagName()) \(try element.text(trimAndNormaliseWhitespace: false).debugDescription) \(element.ownText().debugDescription)")
            found.append("\(element.hasText()) \(element.id()) \(try element.className()) \(try element.val()) \(element.data().debugDescription)")
        }
        return found.joined(separator: "\n")
    }

    static func position(_ element: Element) -> String {
        var path: [String] = []
        var current: Element? = element
        while let element = current, let parent = element.parent(), path.count < 60 {
            path.append("\(element.tagName()).\(parent.getChildNodes().firstIndex { $0 === element } ?? -1)")
            current = parent
        }
        return path.reversed().joined(separator: "/")
    }

    static func found(_ selectors: [String], in document: Document) throws -> String {
        var found: [String] = []
        for selector in selectors {
            do {
                let elements = try document.select(selector)
                found.append("\(selector): " + elements.array().map { position($0) }.joined(separator: " "))
                found.append(try elements.text())
                found.append(try elements.outerHtml())
                for element in elements.array().prefix(3) {
                    found.append("\(try element.cssSelector()) \(try element.iS(selector)) \(try element.attr("href")) \(try element.absUrl("href")) \(try element.absUrl("src"))")
                    found.append("\(try element.nextElementSibling().map(position) ?? "-") \(try element.elementSiblingIndex())")
                }
            } catch {
                found.append("\(selector): refused \(error)")
            }
        }
        found.append("\(try document.getElementById("main").map(position) ?? "-")")
        for elements in [try document.getElementsByTag("a"), try document.getElementsByClass("a"), try document.getElementsByAttribute("href"), try document.getElementsContainingOwnText("word")] {
            found.append(elements.array().map { position($0) }.joined(separator: " "))
        }
        return found.joined(separator: "\n")
    }

    static func written(_ output: Page.Output, _ document: Document) throws -> String {
        document.outputSettings(output.settings)
        return try [document.outerHtml(), document.html(), document.body()?.html() ?? "no body"].joined(separator: "\n\u{1}\n")
    }

    /// Whether what is written as the source has it reads as the same page again: a writer's fault shows here
    /// whatever the text looks like.
    static func again(_ page: Page) throws -> String {
        let document = try page.document()
        var first = ""
        node(document, into: &first)
        document.outputSettings(OutputSettings().prettyPrint(pretty: false))
        var second = ""
        try node(page.parser.parseInput(document.outerHtml(), "http://example.com/dir/page.html"), into: &second)
        return first == second ? "as before" : "another page"
    }

    static func edited(_ page: Page) throws -> String {
        let document = try page.document()
        var log: [String] = []
        for edit in page.edits {
            do {
                let elements = try document.select(edit.selector).array().prefix(3)
                for element in elements { try apply(edit, to: element) }
                log.append("edit \(edit.kind) \(elements.count)")
            } catch {
                log.append("edit \(edit.kind) refused \(error)")
            }
        }
        var text = log.joined(separator: "\n") + "\n"
        node(document, into: &text)
        return try text + written(page.output, document)
    }

    static func apply(_ edit: Page.Edit, to element: Element) throws {
        switch edit.kind {
        case 0: try element.attr("data-x", edit.value)
        case 1: try element.attr("class", edit.value)
        case 2: try element.removeAttr("href")
        case 3: try element.text(edit.value)
        case 4: try element.html(edit.value)
        case 5: try element.append(edit.value)
        case 6: try element.prepend(edit.value)
        case 7: if element.parent() != nil { try element.before(edit.value) }
        case 8: if element.parent() != nil { try element.after(edit.value) }
        case 9: if element.parent() != nil { try element.remove() }
        case 10: if element.parent() != nil { _ = try element.wrap(edit.value) }
        case 11: if element.parent() != nil { _ = try element.unwrap() }
        case 12: try element.tagName(edit.value)
        case 13: try element.addClass("added").removeClass("a")
        default: try element.appendElement("span").appendText(edit.value)
        }
    }

    static func fragment(_ page: Page) throws -> String {
        var text = ""
        if page.isXML {
            for node in try Parser.parseXmlFragment(page.text, "http://example.com/") { self.node(node, into: &text) }
        } else {
            let body = try SwiftSoup.parseBodyFragment(page.text, "http://example.com/")
            node(body, into: &text)
            text += try body.body()?.html() ?? "no body"
            text += "\n\u{1}\n"
            let context = Element(try Tag.valueOf(page.context), "http://example.com/")
            for node in try Parser.parseFragment(page.text, context, Array("http://example.com/".utf8)) { self.node(node, into: &text) }
        }
        return text
    }
}
