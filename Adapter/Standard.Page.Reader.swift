@_implementationOnly import WHATWG_DOM
@_implementationOnly import WHATWG_DOM_Forest
@_implementationOnly import WHATWG_HTML
@_implementationOnly import WHATWG_HTML_Tokenizer
@_implementationOnly import WHATWG_HTML_Tree

extension Standard.Page {
    @_implementationOnly struct Reader {
        let tree: WHATWG.HTML.Tree
        let positions: WHATWG.DOM.Node.Table<WHATWG.HTML.Position>
        let source: [UInt8]
        var page = Standard.Page()
        var places: [WHATWG.DOM.Node: Int] = [:]
        var order = Order()
    }
}

extension Standard.Page.Reader {
    init(_ tree: WHATWG.HTML.Tree, _ positions: WHATWG.DOM.Node.Table<WHATWG.HTML.Position>, _ source: [UInt8]) {
        self.tree = tree
        self.positions = positions
        self.source = source
    }

    mutating func read(in root: WHATWG.DOM.Node, forms: [WHATWG.DOM.Node: WHATWG.DOM.Node]) {
        page.nodes.reserveCapacity(positions.count)
        var pending: [(node: WHATWG.DOM.Node, parent: Int?)] = []
        if let first = tree.forest.first(in: root) { pending.append((first, nil)) }
        while let (node, parent) = pending.popLast() {
            if let next = tree.forest.next(after: node) { pending.append((next, parent)) }
            guard let content = content(of: node) else { continue }
            let index = page.nodes.count
            if case .text(let text) = content, case .text(let pieces)? = positions[node], isDivided(pieces) {
                append(text, pieces, in: parent)
                continue
            }
            append(content, positions[node], in: parent)
            if !forms.isEmpty { places[node] = index }
            if let first = tree.forest.first(in: tree.contents(of: node) ?? node) { pending.append((first, index)) }
        }
        order.finish(page.nodes.map(\.parent))
        if !order.isAscending { page.isReordered = true }
        for index in page.nodes.indices {
            if let range = page.nodes[index].source, !order.isWhole(index, range) {
                page.nodes[index].source = nil
            }
        }
        dropUnclosed()
        page.controls = forms.compactMap { control, form in
            guard let control = places[control], let form = places[form] else { return nil }
            return (control, form)
        }.sorted { $0.control < $1.control }
    }

    private mutating func dropUnclosed() {
        var leaks: Set<Int> = []
        for index in page.nodes.indices.reversed() {
            guard case .element(let element) = page.nodes[index].content, element.space == .html else { continue }
            if page.nodes[index].source != nil {
                guard leaks.contains(index), element.name != "table" else { continue }
                page.nodes[index].source = nil
                page.isReordered = true
            } else if let parent = page.nodes[index].parent, page.nodes[index].opening != nil,
                leaks.contains(index) || !Self.optional.contains(element.name) || isStrict(page.nodes[parent].content)
            {
                leaks.insert(parent)
            }
        }
    }

    private func isStrict(_ content: Standard.Page.Content) -> Bool {
        guard case .element(let element) = content, element.space == .html else { return false }
        return Self.strict.contains(element.name)
    }

    private static let optional: Set<String> = [
        "html", "head", "body", "p", "li", "dd", "dt", "option", "optgroup", "rb", "rp", "rt", "rtc", "caption",
        "colgroup", "thead", "tbody", "tfoot", "tr", "td", "th",
    ]

    private static let strict: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6", "select"]

    private mutating func append(
        _ content: Standard.Page.Content,
        _ position: WHATWG.HTML.Position?,
        in parent: Int?
    ) {
        var opening: Range<Int>?
        var whole: Range<Int>?
        var extent: Range<Int>?
        var isBogus = false
        switch position {
        case .tags(let tags)?:
            opening = tags.opening
            order.open([tags.opening.lowerBound])
            if !tags.repeated.isEmpty { page.isReordered = true }
            if case .element(let element) = content, tags.repeated.isEmpty {
                if let closing = tags.closing {
                    whole = tags.opening.lowerBound..<closing.upperBound
                } else if closesItself(element, tags.opening) {
                    whole = tags.opening
                }
            }

        case .text(let pieces)?:
            order.open(pieces.map(\.range.lowerBound))
            whole = pieces.count == 1 && isReusable(pieces[0].range, in: parent) ? pieces[0].range : nil

        case .whole(let range)?:
            order.open([range.lowerBound])
            extent = range
            if case .comment = content { isBogus = !source[range].starts(with: "<!--".utf8) }
            whole = !isBogus && isFinished(range) ? range : nil

        case nil:
            order.open([])
            if case .element(let element) = content {
                if !element.attributes.isEmpty { page.isReordered = true }
                if element.name == "br" || element.name == "p", let parent { page.nodes[parent].source = nil }
            }
        }
        let depth = (parent.map { page.nodes[$0].depth } ?? 0) + 1
        page.nodes.append(
            Standard.Page.Node(
                parent: parent,
                depth: depth,
                content: content,
                opening: opening,
                extent: extent,
                isBogus: isBogus,
                source: whole
            )
        )
    }

    private func isDivided(_ pieces: [WHATWG.HTML.Position.Piece]) -> Bool {
        zip(pieces, pieces.dropFirst()).contains { left, right in
            left.range.upperBound > right.range.lowerBound
                || source[left.range.upperBound..<right.range.lowerBound].contains { $0 != 0 }
        }
    }

    private mutating func append(_ text: String, _ pieces: [WHATWG.HTML.Position.Piece], in parent: Int?) {
        var rest = text.utf8[...]
        for piece in pieces {
            let part = String(decoding: rest.prefix(piece.count), as: UTF8.self)
            rest = rest.dropFirst(piece.count)
            append(.text(part), .text([piece]), in: parent)
        }
    }

    private func isReusable(_ range: Range<Int>, in parent: Int?) -> Bool {
        if range.upperBound == source.count,
            source[range].contains(where: { $0 == UInt8(ascii: "<") || $0 == UInt8(ascii: "&") })
        {
            return false
        }
        guard let parent, case .element(let element) = page.nodes[parent].content, element.space != .html else {
            return true
        }
        return !holdsSection(range)
    }

    private func isFinished(_ range: Range<Int>) -> Bool {
        let text = source[range]
        guard range.upperBound == source.count, text.starts(with: "<!--".utf8) else {
            return text.last == UInt8(ascii: ">")
        }
        return text.dropFirst(2).reversed().starts(with: ">--".utf8) || text.reversed().starts(with: ">!--".utf8)
    }

    private func holdsSection(_ range: Range<Int>) -> Bool {
        let mark = Array("<![CDATA[".utf8)
        let start = max(0, range.lowerBound - mark.count)
        return source[start..<range.lowerBound].elementsEqual(mark) || source[range].firstRange(of: mark) != nil
    }

    private func closesItself(_ element: Standard.Page.Element, _ opening: Range<Int>) -> Bool {
        switch element.space {
        case .html: Self.voids.contains(element.name)
        case .svg, .mathml: opening.count > 2 && source[opening.upperBound - 2] == UInt8(ascii: "/")
        }
    }

    private static let voids: Set<String> = [
        "area", "base", "basefont", "bgsound", "br", "col", "embed", "frame", "hr", "img", "input", "keygen", "link",
        "meta", "param", "source", "track", "wbr",
    ]

    private func content(of node: WHATWG.DOM.Node) -> Standard.Page.Content? {
        switch tree.forest[node] {
        case .doctype(let doctype):
            .doctype(name: doctype.name, publicID: doctype.publicID, systemID: doctype.systemID)

        case .element(let element): .element(read(element, positions[node]))
        case .text(let text), .section(let text): .text(text)
        case .comment(let data): .comment(data)
        case .instruction: .comment(instruction(at: positions[node]))
        case .document, .fragment, nil: nil
        }
    }

    private func instruction(at position: WHATWG.HTML.Position?) -> String {
        guard case .whole(let range)? = position else { return "" }
        let text = source[range].dropFirst()
        return String(decoding: text.last == UInt8(ascii: ">") ? text.dropLast() : text, as: UTF8.self)
    }

    private func read(_ element: WHATWG.DOM.Element, _ position: WHATWG.HTML.Position?) -> Standard.Page.Element {
        var places: [WHATWG.HTML.Token.Attribute.Position] = []
        if case .tags(let tags)? = position { places = tags.attributes }
        let attributes = element.attributes.enumerated().map { index, attribute in
            let place = index < places.count ? places[index] : nil
            return Standard.Page.Attribute(
                name: attribute.name.qualified,
                value: place != nil && place?.value == nil ? nil : attribute.value,
                spelling: place?.name,
                place: place?.value
            )
        }
        let space: Standard.Space =
            switch element.name.namespace {
            case .html?: .html
            case .svg?: .svg
            case .mathml?: .mathml
            default: .html
            }
        return Standard.Page.Element(name: element.name.local, space: space, attributes: attributes)
    }
}
