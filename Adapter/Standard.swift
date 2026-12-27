@_implementationOnly import WHATWG_DOM
@_implementationOnly import WHATWG_DOM_Forest
@_implementationOnly import WHATWG_HTML
@_implementationOnly import WHATWG_HTML_Named_Character_References
@_implementationOnly import WHATWG_HTML_Tokenizer
@_implementationOnly import WHATWG_HTML_Tree

package enum Standard {}

extension Standard {
    package static func references(terminated: Bool) -> [(name: Substring, scalars: [Unicode.Scalar])] {
        WHATWG.HTML.NamedCharacterReference.names.filter { $0.hasSuffix(";") == terminated }.map { name in
            let characters = WHATWG.HTML.NamedCharacterReference.characters(named: name) ?? ""
            return (terminated ? name.dropLast() : name[...], Array(characters.unicodeScalars))
        }
    }

    package static func character(numbered code: UInt32) -> Unicode.Scalar {
        WHATWG.HTML.Tokenizer.Reference.character(numbered: code)
    }
}

extension Standard {
    package static func mode(name: String, publicID: String, systemID: String?, forceQuirks: Bool) -> Mode {
        let doctype = WHATWG.HTML.Token.Doctype(
            name: name,
            publicIdentifier: publicID,
            systemIdentifier: systemID,
            forceQuirks: forceQuirks
        )
        return switch doctype.mode {
        case .standard: .standard
        case .limited: .limited
        case .quirks: .quirks
        }
    }
}

extension Standard {
    package static func page(
        _ text: String,
        _ source: [UInt8],
        recordsFaults: Bool,
        in context: Context?
    ) -> Page {
        let parser = WHATWG.HTML.Parser(faults: recordsFaults ? .recorded : .ignored, positions: .recorded)
        guard let context else {
            let document = parser.document(text)
            var reader = Page.Reader(document.tree, document.positions, source)
            reader.read(in: document.node, forms: document.forms)
            if case .document(let properties) = document.tree.forest[document.node] {
                reader.page.mode = mode(properties.mode)
            }
            reader.page.faults = document.faults.map(fault)
            return reader.page
        }
        var tree = WHATWG.HTML.Tree()
        let document = tree.forest.create(WHATWG.DOM.Document(.html))
        let fragment: WHATWG.HTML.Fragment
        do throws(WHATWG.DOM.Error) {
            try tree.forest.set(mode(context.mode), of: document)
            let node = try place(context, in: document, of: &tree)
            fragment = try parser.fragment(text, in: node, of: &tree)
        } catch {
            return Page()
        }
        var reader = Page.Reader(tree, fragment.positions, source)
        reader.read(in: fragment.node, forms: fragment.forms)
        reader.page.mode = context.mode
        reader.page.faults = fragment.faults.map(fault)
        return reader.page
    }

    private static func place(
        _ context: Context,
        in document: WHATWG.DOM.Node,
        of tree: inout WHATWG.HTML.Tree
    ) throws(WHATWG.DOM.Error) -> WHATWG.DOM.Node {
        let namespace: WHATWG.DOM.Namespace =
            switch context.space {
            case .html: .html
            case .svg: .svg
            case .mathml: .mathml
            }
        let attributes = context.encoding.map {
            [WHATWG.DOM.Attribute(WHATWG.DOM.Name(local: "encoding"), $0)]
        }
        let node = try tree.forest.create(
            WHATWG.DOM.Name(local: context.name, namespace: namespace),
            attributes ?? [],
            in: document
        )
        guard context.isInForm else { return node }
        let form = try tree.forest.create(WHATWG.DOM.Name(local: "form", namespace: .html), in: document)
        try tree.forest.insert(node, before: nil, in: form)
        return node
    }

    private static func mode(_ mode: WHATWG.DOM.Document.Mode) -> Mode {
        switch mode {
        case .standard: .standard
        case .limited: .limited
        case .quirks: .quirks
        }
    }

    private static func mode(_ mode: Mode) -> WHATWG.DOM.Document.Mode {
        switch mode {
        case .standard: .standard
        case .limited: .limited
        case .quirks: .quirks
        }
    }

    private static func fault(_ fault: WHATWG.HTML.Fault) -> (name: String, offset: Int) {
        (fault.name.map { "\($0)" } ?? "unexpectedToken", fault.offset)
    }
}
