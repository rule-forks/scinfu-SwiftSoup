extension Standard {
    package struct Context {
        package let name: String
        package let space: Space
        package let encoding: String?
        package let mode: Mode
        package let isInForm: Bool

        package init(name: String, space: Space, encoding: String?, mode: Mode, isInForm: Bool) {
            self.name = name
            self.space = space
            self.encoding = encoding
            self.mode = mode
            self.isInForm = isInForm
        }
    }
}
