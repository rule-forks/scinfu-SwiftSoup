extension Standard.Page {
    struct Order {
        private(set) var isAscending = true
        private var starts: [Int] = []
        private var sorted: [Int] = []
        private var descents: [Int] = [0]
        private var first: [Int] = []
        private var last: [Int] = []
    }
}

extension Standard.Page.Order {
    mutating func open(_ places: [Int]) {
        first.append(starts.count)
        for place in places {
            let descends = starts.last.map { $0 >= place } ?? false
            if descends { isAscending = false }
            descents.append(descents[descents.count - 1] + (descends ? 1 : 0))
            starts.append(place)
        }
        last.append(starts.count)
    }

    mutating func finish(_ parents: [Int?]) {
        for index in parents.indices.reversed() {
            if let parent = parents[index] { last[parent] = max(last[parent], last[index]) }
        }
        sorted = isAscending ? starts : starts.sorted()
    }

    func isWhole(_ index: Int, _ range: Range<Int>) -> Bool {
        let (first, last) = (first[index], last[index])
        guard first < last else { return false }
        if isAscending {
            return starts[last - 1] < range.upperBound && (last == starts.count || starts[last] >= range.upperBound)
        }
        guard descents[last] == descents[first + 1] else { return false }
        return count(before: range.upperBound) - count(before: range.lowerBound) == last - first
            && starts[last - 1] < max(range.upperBound, range.lowerBound + 1)
    }

    private func count(before place: Int) -> Int {
        var low = 0
        var high = sorted.count
        while low < high {
            let middle = (low + high) / 2
            if sorted[middle] < place { low = middle + 1 } else { high = middle }
        }
        return low
    }
}
