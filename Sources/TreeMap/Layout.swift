import Foundation

struct Tile: Identifiable {
    let id: Int
    var rect: CGRect
    let family: Int
    let depth: Int
    let group: [Int]
    let buckets: [Int64]
    let size: Int64
    let band: Bool
}

struct MapLayout {
    var tiles = [Tile]()
    let tree: Tree
    let font: CGFloat
    init(tree: Tree, root: Int, bounds: CGRect, font: CGFloat) {
        self.tree = tree
        self.font = font
        place(root, in: bounds, depth: 0, family: tree.chain(root).dropFirst().first)
    }
    private mutating func place(_ parent: Int, in rect: CGRect, depth: Int, family: Int?) {
        let children = tree.children(parent).filter { tree.items[$0].size > 0 }
        let area = rect.width * rect.height
        let total = tree.items[parent].size
        guard area > 0, total > 0 else { return }
        let threshold = max(1050, area / 180)
        var entries = [(Int, Int64)](), tiny = [Int](), smallSize: Int64 = 0
        for id in children {
            let node = tree.items[id]
            if node.kind != .gap && area * CGFloat(node.size) / CGFloat(total) < threshold {
                tiny.append(id); smallSize += node.size
            } else { entries.append((id, node.size)) }
        }
        if let first = tiny.first { entries.append((first, smallSize)) }
        entries.sort { $0.1 > $1.1 }
        for (id, size, box) in Self.partition(entries[...], total: total, rect: rect) {
            let group = tiny.count > 1 && id == tiny.first ? tiny : []
            let node = tree.items[id]
            let hue = family ?? id
            let frame = box.insetBy(dx: node.folder ? 1.4 : 0.75, dy: node.folder ? 1.4 : 0.75)
            guard frame.width > 2, frame.height > 2 else { continue }
            let band = group.isEmpty && node.folder && depth < 2 && frame.width > font * 9 && frame.height > font * 7 && frame.width * frame.height > 24000
            var buckets = [Int64](repeating: 0, count: min(80, group.count))
            for (index, member) in group.enumerated() {
                buckets[index % buckets.count] += tree.items[member].size
            }
            tiles.append(Tile(id: id, rect: frame, family: hue, depth: depth, group: group, buckets: buckets, size: size, band: band))
            if band {
                let inset = frame.insetBy(dx: 2, dy: 2)
                let header = font + 14
                place(id, in: CGRect(x: inset.minX, y: inset.minY + header, width: inset.width, height: inset.height - header), depth: depth + 1, family: hue)
            }
        }
    }

    // Split along the longer side, balancing each half by allocated bytes.
    static func partition(_ items: ArraySlice<(Int, Int64)>, total: Int64, rect: CGRect) -> [(Int, Int64, CGRect)] {
        guard let first = items.first else { return [] }
        if items.count == 1 { return [(first.0, first.1, rect)] }
        var sum = first.1, index = items.startIndex + 1
        while index < items.endIndex - 1 && sum < total / 2 {
            let next = sum + items[index].1
            if abs(next - total / 2) > abs(sum - total / 2) { break }
            sum = next; index += 1
        }
        let vertical = rect.width >= rect.height
        let length = (vertical ? rect.width : rect.height) * CGFloat(sum) / CGFloat(total)
        let parts = rect.divided(atDistance: length, from: vertical ? .minXEdge : .minYEdge)
        return partition(items[..<index], total: sum, rect: parts.slice)
            + partition(items[index...], total: total - sum, rect: parts.remainder)
    }
}
