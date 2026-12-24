extension Standard.Page {
    package struct Node {
        package let parent: Int?
        package let depth: Int
        package let content: Content
        package let opening: Range<Int>?
        package internal(set) var source: Range<Int>?
    }
}
