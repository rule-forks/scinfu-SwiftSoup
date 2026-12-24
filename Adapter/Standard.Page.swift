extension Standard {
    package struct Page {
        package internal(set) var nodes: [Node] = []
        package internal(set) var mode: Mode = .standard
        package internal(set) var controls: [(control: Int, form: Int)] = []
        package internal(set) var faults: [(name: String, offset: Int)] = []
        package internal(set) var isReordered = false
    }
}
