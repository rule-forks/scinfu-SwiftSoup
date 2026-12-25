//
//  HtmlTreeBuilder.swift
//  SwiftSoup
//
//  Created by Nabil Chatbi on 24/10/16.
//


import Foundation
internal import SwiftSoupAdapter

class HtmlTreeBuilder: TreeBuilder {

    private var source: [UInt8] = []
    private var storage: ByteStorage = ByteSlice.emptyStorage
    private var skipped: Int = 0
    private var given: String?
    private var contextElement: Element?
    private var fragmentParsing: Bool = false

    override public init() {
        super.init()
    }

    override public func defaultSettings() -> ParseSettings {
        return ParseSettings.htmlDefault
    }

    override func initialiseParse(_ input: [UInt8], _ baseUri: [UInt8], _ errors: ParseErrorList, _ settings: ParseSettings) {
        super.initialiseParse(input, baseUri, errors, settings)
        start(input)
    }

    override func initialiseParse(_ input: UnsafeBufferPointer<UInt8>, owner: AnyObject?, _ baseUri: [UInt8], _ errors: ParseErrorList, _ settings: ParseSettings) {
        unsafe super.initialiseParse(input, owner: owner, baseUri, errors, settings)
        start(unsafe Array(input))
    }

    @discardableResult
    override public func process(_ token: Token) throws -> Bool {
        throw Exception.Error(
            type: .IllegalArgumentException,
            Message: "The HTML parser reads its input as a whole and takes no single tokens"
        )
    }

    override public func runParser() throws {
        let text =
            if let given, skipped == 0 { given } else { String(decoding: source.dropFirst(skipped), as: UTF8.self) }
        given = nil
        if text.utf8.count != source.count - skipped {
            source = Array(text.utf8)
            skipped = 0
            if tracksSourceRanges { doc.sourceBuffer = SourceBuffer(source, parsedAsXml: false) }
        }
        storage = doc.sourceBuffer?.storage ?? ByteStorage(array: source)
        let bytes = skipped == 0 ? source : Array(source.dropFirst(skipped))
        let page = Standard.page(text, bytes, recordsFaults: tracksErrors, in: context())
        for fault in page.faults where errors.canAddError() {
            errors.add(ParseError(fault.offset + skipped, fault.name))
        }
        try build(page)
    }
}

extension HtmlTreeBuilder {
    private static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    private func start(_ input: [UInt8]) {
        source = input
        skipped = input.starts(with: Self.byteOrderMark) ? Self.byteOrderMark.count : 0
        contextElement = nil
        fragmentParsing = false
        currentToken = nil
    }

    func parse(_ text: String, _ baseUri: [UInt8], _ errors: ParseErrorList, _ settings: ParseSettings) throws -> Document {
        given = text
        return try parse(text.utf8Array, baseUri, errors, settings)
    }

    func isFragmentParsing() -> Bool {
        return fragmentParsing
    }

    func getBaseUri() -> [UInt8] {
        return baseUri
    }

    func parseFragment(_ inputFragment: [UInt8], _ context: Element?, _ baseUri: [UInt8], _ errors: ParseErrorList, _ settings: ParseSettings, forMutation: Bool = false) throws -> Array<Node> {
        initialiseParse(inputFragment, baseUri, errors, settings)
        doc.hasExplicitBaseUri = forMutation
        contextElement = context
        fragmentParsing = true
        skipped = 0
        try runParser()
        return context == nil ? doc.getChildNodes() : doc.childNodes[0].getChildNodes()
    }

    private func context() -> Standard.Context? {
        guard let contextElement else { return nil }
        var ancestor: Element? = contextElement
        while let element = ancestor, !element.isHTMLFormOrTemplate { ancestor = element.parent() }
        let space: Standard.Space =
            switch contextElement.namespace() {
            case .svg: .svg
            case .mathml: .mathml
            case .html, .other: .html
            }
        let mode: Standard.Mode =
            switch contextElement.ownerDocument()?.quirksMode() ?? .noQuirks {
            case .noQuirks: .standard
            case .limitedQuirks: .limited
            case .quirks: .quirks
            }
        return Standard.Context(
            name: space == .svg ? contextElement.tagName() : contextElement.tagNameNormal(),
            space: space,
            encoding: space == .mathml ? try? contextElement.attr("encoding") : nil,
            mode: mode,
            isInForm: ancestor is FormElement
        )
    }

    private func build(_ page: Standard.Page) throws {
        switch page.mode {
        case .standard: doc.quirksMode(.noQuirks)
        case .limited: doc.quirksMode(.limitedQuirks)
        case .quirks: doc.quirksMode(.quirks)
        }
        var root: Element = doc
        if contextElement != nil {
            root = try Element(Tag.valueOf(UTF8Arrays.html, settings), baseUri)
            attach(root, to: doc)
        }
        let limit = Self.maximumOpenElementCount - (contextElement == nil ? 0 : 1)
        var nodes: [Node] = []
        nodes.reserveCapacity(page.nodes.count)
        var base: Element?
        for found in page.nodes {
            let parent = found.parent.map { nodes[$0] } ?? root
            if case .element = found.content, found.depth > limit { throw Self.tooDeep() }
            if !tracksSourceRanges, case .text(let text) = found.content, let last = parent.childNodes.last as? TextNode {
                last.appendSlice(ByteSlice.fromArray(Array(text.utf8)))
                nodes.append(last)
                continue
            }
            let node = try make(found, in: parent)
            if tracksSourceRanges { place(node, as: found) }
            attach(node, to: parent)
            if !isBulkBuilding { (node as? Element)?.markQueryIndexesDirty(mayChangeBase: false) }
            nodes.append(node)
            if !tracksSourceRanges { node.attributes?.ensureMaterialized() }
            if base == nil, let element = node as? Element, element.isHTMLBase, element.hasAttr(UTF8Arrays.href),
                !element.isInsideHTMLTemplate
            {
                base = element
            }
        }
        stack = openElements(root)
        if page.isReordered {
            doc.sourceRangeDirty = true
            doc.registerDirtySourceRoot(doc)
        }
        for (control, form) in page.controls {
            guard let control = nodes[control] as? Element else { continue }
            (nodes[form] as? FormElement)?.addParsedControl(control)
        }
        if let base, !doc.hasExplicitBaseUri {
            baseUri = doc.resolvedHTMLBase(base)
            doc.applyHTMLBase(baseUri)
        }
    }

    private func openElements(_ root: Element) -> [Element] {
        var open: [Element] = root === doc ? [] : [root]
        var last = root.childNodes.last { $0 is Element } as? Element
        while let element = last, element.sourceRange == nil || !element.sourceRangeIsComplete {
            open.append(element)
            last = element.childNodes.last as? Element
        }
        return open
    }

    private func attach(_ node: Node, to parent: Node) {
        node.setParentNodeBulk(parent)
        parent.childNodes.append(node)
        node.setSiblingIndex(parent.childNodes.count - 1)
    }

    private func place(_ node: Node, as found: Standard.Page.Node) {
        if let range = found.source {
            node.setSourceRange(SourceRange(start: range.lowerBound + skipped, end: range.upperBound + skipped), complete: true)
        } else if found.opening == nil, !found.isBogus {
            node.sourceRangeDirty = true
        }
        if fragmentParsing, !(node is Element) { node.sourceRangeDirty = true }
    }

    private func make(_ found: Standard.Page.Node, in parent: Node) throws -> Node {
        switch found.content {
        case .element(let element):
            return try make(element, found.opening)

        case .text(let text):
            let slice = slice(text, at: found.source)
            if let element = parent as? Element, element.namespace() == .html,
                element._tag.tagId == .script || element._tag.tagId == .style
            {
                return DataNode(slice: slice, baseUri: baseUri)
            }
            return TextNode(slice: slice, baseUri: baseUri)

        case .comment(let data):
            return Comment(Array(data.utf8), baseUri)

        case .doctype(let name, let publicID, let systemID):
            let key = found.extent.flatMap { keyword(in: $0, after: name) }
            return DocumentType(settings.normalizeTag(Array(name.utf8)), key, Array(publicID.utf8), Array(systemID.utf8), baseUri)
        }
    }

    private func slice(_ text: String, at place: Range<Int>?) -> ByteSlice {
        if let place, !place.isEmpty, place.count == text.utf8.count {
            let slice = ByteSlice(storage: storage, start: place.lowerBound + skipped, end: place.upperBound + skipped)
            let isSame = unsafe slice.withUnsafeBytes { left in
                text.utf8.span.withUnsafeBytes { right in
                    guard let left = left.baseAddress, let right = right.baseAddress else { return false }
                    return unsafe memcmp(left, right, place.count) == 0
                }
            }
            if isSame { return slice }
        }
        return ByteSlice.fromArray(Array(text.utf8))
    }

    private func keyword(in range: Range<Int>, after name: String) -> [UInt8]? {
        let words = source[(range.lowerBound + skipped + "<!doctype".utf8.count)..<(range.upperBound + skipped)]
            .drop { $0.isWhitespace }
            .dropFirst(name.utf8.count)
            .drop { $0.isWhitespace }
        let word = Array(words.prefix(DocumentType.PUBLIC_KEY.count))
        return word.equalsIgnoreCase(string: DocumentType.PUBLIC_KEY) || word.equalsIgnoreCase(string: DocumentType.SYSTEM_KEY)
            ? word : nil
    }

    private func make(_ element: Standard.Page.Element, _ opening: Range<Int>?) throws -> Element {
        let attributes = settings.tracksAttributes() ? try make(element.attributes, in: element.space) : nil
        let tag: Tag
        switch element.space {
        case .html:
            tag = try makeTag(element.name, opening)

        case .svg, .mathml:
            tag = try Tag.valueOf(Array(element.name.utf8), ParseSettings.preserveCase)
        }
        if element.space == .html, element.name == "form" {
            return attributes.map { FormElement(tag, baseUri, $0, skipChildReserve: true) }
                ?? FormElement(tag, baseUri, skipChildReserve: true)
        }
        let made =
            attributes.map { Element(tag, baseUri, $0, skipChildReserve: true) }
            ?? Element(tag, baseUri, skipChildReserve: true)
        switch element.space {
        case .html: break
        case .svg: made.elementNamespace = .svg
        case .mathml: made.elementNamespace = .mathml
        }
        return made
    }

    private var usesOwnSettings: Bool { type(of: settings) != ParseSettings.self }

    private func makeTag(_ name: String, _ opening: Range<Int>?) throws -> Tag {
        let name = Array(name.utf8)
        guard usesOwnSettings || settings.preservesTagCase() else { return try Tag.valueOfNormalized(name) }
        var spelled = name
        if let opening {
            let start = opening.lowerBound + skipped + 1
            let end = min(start + name.count, source.count)
            let found = Array(source[start..<end])
            if found.lowercased() == name { spelled = found }
        }
        return try Tag.valueOf(spelled, settings)
    }

    private func make(_ attributes: [Standard.Page.Attribute], in space: Standard.Space) throws -> Attributes? {
        guard !attributes.isEmpty else { return nil }
        let keepsSpelling = usesOwnSettings || settings.preservesAttributeCase()
        let made = Attributes(
            pendingAttributes: attributes.map { attribute in
                var name = slice(attribute.name, at: attribute.spelling)
                if keepsSpelling, space == .html, let spelling = attribute.spelling {
                    name = ByteSlice(storage: storage, start: spelling.lowerBound + skipped, end: spelling.upperBound + skipped)
                }
                return Attributes.PendingAttribute(
                    nameSlice: name,
                    nameBytes: nil,
                    hasUppercase: name.contains { $0 >= 65 && $0 <= 90 },
                    value: attribute.value.map { $0.isEmpty ? .empty : .slice(slice($0, at: attribute.place)) } ?? .none
                )
            }
        )
        return space == .html && usesOwnSettings ? try settings.normalizeAttributes(made) : made
    }
}
