@_implementationOnly import WHATWG_DOM
@_implementationOnly import WHATWG_DOM_Forest
@_implementationOnly import WHATWG_HTML
@_implementationOnly import WHATWG_HTML_Tokenizer
@_implementationOnly import WHATWG_HTML_Tree

package enum Standard {}

extension Standard {
    package static func references(terminated: Bool) -> [(name: Substring, scalars: [Unicode.Scalar])] {
        WHATWG.HTML.Tokenizer.Reference.names.filter { $0.hasSuffix(";") == terminated }.map { name in
            let characters = WHATWG.HTML.Tokenizer.Reference.characters(named: name) ?? ""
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
    package static func element(_ name: String, in vocabulary: Vocabulary) -> String {
        WHATWG.HTML.Parser.Foreign.element(name, in: namespace(of: vocabulary))
    }

    package static func attribute(_ name: String, in vocabulary: Vocabulary) -> String {
        let attribute = WHATWG.HTML.Token.Attribute(name: name)
        return WHATWG.HTML.Parser.Foreign.attribute(attribute, in: namespace(of: vocabulary)).name.qualified
    }

    private static func namespace(of vocabulary: Vocabulary) -> WHATWG.DOM.Namespace {
        switch vocabulary {
        case .svg: .svg
        case .mathml: .mathml
        }
    }
}
