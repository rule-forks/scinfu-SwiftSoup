extension Standard.Page {
    package enum Content {
        case doctype(name: String, publicID: String, systemID: String)
        case element(Element)
        case text(String)
        case comment(String)
    }
}
