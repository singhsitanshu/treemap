import SwiftUI

struct Hatch: View {
    @Environment(\.colorScheme) var scheme
    var body: some View {
        Canvas { context, size in
            var path = Path()
            for x in stride(from: -size.height, through: size.width, by: 7) {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
            }
            context.stroke(path, with: .color(.secondary.opacity(0.36)), lineWidth: 1)
        }.background(scheme == .dark ? Color(white: 0.24) : Color(red: 0.91, green: 0.925, blue: 0.95))
    }
}

struct Mosaic: View {
    var hue: Double
    var count: Int
    var sizes: [Int64] = []
    var body: some View {
        Canvas { context, size in
            let n = min(count, 80)
            var weights = [(Int, Int64)]()
            for i in 0..<n {
                let weight = sizes.isEmpty ? Int64(1 + (i * 43 % 7)) : sizes[i]
                weights.append((i, weight))
            }
            weights.sort { $0.1 > $1.1 }
            for (i, _, box) in MapLayout.partition(weights[...], total: weights.reduce(0) { $0 + $1.1 }, rect: CGRect(origin: .zero, size: size)) {
                let color = Color(hue: hue, saturation: 0.27 + Double(i % 5) * 0.07, brightness: 0.98 - Double(i % 3) * 0.045)
                context.fill(Path(roundedRect: box.insetBy(dx: 0.8, dy: 0.8), cornerRadius: 2), with: .color(color))
            }
        }
    }
}

struct MapView: View {
    let model: Model
    let tree: Tree
    @State private var tiles = [Tile]()
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                ForEach(tiles) { tile in
                    Cell(model: model, tree: tree, tile: tile)
                        .frame(width: tile.rect.width, height: tile.rect.height)
                        .offset(x: tile.rect.minX, y: tile.rect.minY)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .onChange(of: [geo.size.width, geo.size.height, model.textSize, CGFloat(model.visit.root)], initial: true) {
                // Use the full content width for partitioning in both modes.
                let width = geo.size.width + (model.panel ? 282 : 0)
                let bounds = CGRect(x: 0, y: 0, width: width, height: geo.size.height)
                let scale = geo.size.width / max(1, width)
                tiles = MapLayout(tree: tree, root: model.visit.root, bounds: bounds, font: model.textSize).tiles.map { tile in
                    var result = tile
                    result.rect = tile.rect.applying(CGAffineTransform(scaleX: scale, y: 1))
                    return result
                }
            }
        }.onDisappear { model.hover = nil }
    }
}

struct Cell: View {
    let model: Model
    let tree: Tree
    let tile: Tile
    @Environment(\.colorScheme) var scheme
    @Environment(\.colorSchemeContrast) var contrast
    @State private var hovering = false
    var node: Entry { tree.items[tile.id] }
    var grouped: Bool { !tile.group.isEmpty }
    var name: String { grouped ? "\(tile.group.count.formatted()) smaller items" : node.name }
    var dark: Bool { scheme == .dark }
    var hue: Double {
        switch tree.items[tile.family].name {
        case "Users": return 0.577
        case "Applications": return 0.719
        case "System": return 0.085
        case "Library": return 0.478
        default: return Double((tile.family &* 137) % 360) / 360
        }
    }
    var fill: Color {
        let shift = Double(tile.id % 5) * 0.045
        if tile.band {
            return Color(hue: hue, saturation: 0.68, brightness: (dark ? 0.42 : 0.57) + Double(tile.depth) * 0.08)
        }
        return Color(hue: hue, saturation: dark ? 0.66 : 0.24 + shift, brightness: dark ? 0.37 + shift : 0.98 - shift * 0.29)
    }
    func activate() {
        if grouped { model.go(Visit(root: node.parent, list: true, group: tile.group)) }
        else { model.pin(tile.id) }
    }
    var body: some View {
        let selected = model.selected.map { grouped ? tile.group.contains($0) : $0 == tile.id } ?? false
        let match = model.active && (grouped ? tile.group.contains(where: model.containsHit) : (tile.band ? model.hits.contains(tile.id) : model.containsHit(tile.id)))
        let font = model.textSize
        let w = tile.rect.width, h = tile.rect.height
        let showSize = h >= font * 3.6 && w >= font * 5
        let info = name + " · " + bytes(tile.size) + "\n" + tree.path(grouped ? node.parent : tile.id)
        ZStack(alignment: .topLeading) {
            if node.kind == .gap && !grouped { Hatch() }
            else if grouped {
                Mosaic(hue: hue, count: tile.group.count, sizes: tile.buckets).opacity(dark ? 0.53 : 1)
                    .background(dark ? Color.black : Color.white)
            } else { fill }
            if w > font * 3 && h > font * 1.7 {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        if node.folder && !grouped && w > 72 { Image(systemName: node.icon) }
                        Text(name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                        if tile.band && w > font * 12 {
                            Spacer(minLength: 2)
                            Text(bytes(tile.size)).fixedSize()
                        }
                        if selected { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                    }
                    if showSize && !tile.band { Text(bytes(tile.size)).lineLimit(1) }
                }
                .font(.system(size: font))
                .padding(.horizontal, 9).padding(.vertical, tile.band ? 6 : 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(grouped ? fill : .clear)
                .foregroundStyle(dark || tile.band ? .white : Color(red: 0.06, green: 0.13, blue: 0.21))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .opacity(model.active && !match && !selected && !tile.band ? 0.28 : 1)
        .overlay {
            RoundedRectangle(cornerRadius: 4).strokeBorder(
                selected ? (dark ? Color.cyan : Color.blue) : match ? .blue : hovering ? .primary.opacity(0.7) : .primary.opacity(contrast == .increased ? 0.65 : 0.04),
                lineWidth: selected ? 3.5 : match ? 2.5 : hovering ? 2 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { if grouped { activate() } else { model.pin(tile.id); model.open(tile.id) } }
        .onTapGesture { activate() }
        .onHover { over in
            hovering = over
            if over { model.hover = grouped ? nil : tile.id }
            else if model.hover == tile.id { model.hover = nil }
        }
        .help(info)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(info + (grouped ? "" : ", " + node.type))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { activate() }
        .accessibilityActions {
            if node.folder && !grouped { Button("Open Folder") { model.open(tile.id) } }
        }
    }
}
