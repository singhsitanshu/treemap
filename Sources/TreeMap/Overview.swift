import SwiftUI

struct Capacity: View {
    var model: Model
    var body: some View {
        let disk = model.disk
        let measured = model.tree?.failure == nil ? model.tree?.measured : nil
        let total = CGFloat(max(1, disk.total ?? 1))
        let used = CGFloat(disk.used ?? 0)
        let mapped = min(used, CGFloat(measured ?? disk.used ?? 0))
        VStack(spacing: 9) {
            HStack {
                Text(disk.used.map { bytes($0) + " used" } ?? "Used space unknown").fontWeight(.semibold)
                Spacer()
                Text(disk.free.map { bytes($0) + " available" } ?? "Available space unknown")
                Text("/").foregroundStyle(.tertiary).padding(.horizontal, 4)
                Text(disk.total.map { bytes($0) + " total" } ?? "Capacity unknown")
            }
            GeometryReader { geo in
                HStack(spacing: 0) {
                    Color.blue.frame(width: geo.size.width * mapped / total)
                    Hatch().frame(width: geo.size.width * (used - mapped) / total)
                    Color.secondary.opacity(0.21)
                }.clipShape(Capsule())
            }.frame(height: 8)
            if let measured {
                HStack(spacing: 7) {
                    Color.blue.frame(width: 9, height: 9).clipShape(RoundedRectangle(cornerRadius: 2))
                    Text("\(bytes(measured)) mapped")
                    if let used = disk.used, used >= measured {
                        Hatch().frame(width: 11, height: 11).padding(.leading, 8)
                        Text("\(bytes(used - measured)) unattributed")
                    } else {
                        Text(disk.used == nil ? "· Unattributed size unknown" : "· Estimated sizes exceed disk usage by \(bytes(measured - disk.used!))")
                    }
                    Spacer()
                    if model.tree?.stopped == true { Text("Stopped · Partial").bold() }
                    if let count = model.tree?.skipped.count, count > 0 {
                        Text("\(count.formatted()) skipped")
                        Button("Review Access") { model.access = true }.buttonStyle(.link)
                    }
                }.font(.system(size: model.textSize - 1)).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 15).monospacedDigit()
    }
}

struct PathBar: View {
    var model: Model
    var tree: Tree
    var body: some View {
        let root = model.visit.root
        HStack {
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 9) {
                        ForEach(tree.chain(root), id: \.self) { id in
                            if id != 0 { Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary) }
                            Button(tree.items[id].name) { model.open(id) }
                                .buttonStyle(.plain).fontWeight(id == root ? .bold : .medium)
                                .foregroundStyle(id == root ? .primary : .secondary).id(id)
                        }
                    }
                }.scrollIndicators(.hidden).onChange(of: root, initial: true) { reader.scrollTo(root, anchor: .trailing) }
            }
            Spacer()
            Text(root == 0 ? (model.disk.used == nil || tree.measured > (model.disk.used ?? 0) ? "Mapped  ·  \(tree.items[root].amount)" : "Used space  ·  \(tree.items[root].amount)") : "\(tree.items[root].amount) in \(tree.items[root].name)")
                .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
        }.padding(.bottom, 10)
    }
}

struct Footer: View {
    var model: Model
    var body: some View {
        HStack {
            if let tree = model.tree, let hover = model.hover, tree.items.indices.contains(hover) {
                Text(tree.path(hover) + "  ·  " + tree.items[hover].amount).truncationMode(.middle)
            } else {
                Text("Larger rectangles use more space. Color follows the folder.")
            }
            Spacer()
            if let date = model.scanTime, model.scanner == nil {
                Text("Last scan \(date.formatted(date: .abbreviated, time: .shortened))").fixedSize()
            } else if model.scanner == nil { Text("Not yet scanned") }
        }.font(.system(size: model.textSize - 1)).foregroundStyle(.secondary).lineLimit(1).padding(.vertical, 12)
    }
}

struct Notice: View {
    var icon: String
    var title: String
    var detail: String
    var action: String
    var perform: () -> Void
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 40)).foregroundStyle(.secondary)
            Text(title).font(.title2.bold())
            if !detail.isEmpty { Text(detail).foregroundStyle(.secondary) }
            Button(action, action: perform).controlSize(.large)
        }.multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Welcome: View {
    let model: Model
    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > 770
            HStack(spacing: wide ? 50 : 28) {
                Illustration().frame(width: min(390, proxy.size.width * 0.42))
                VStack(alignment: .leading, spacing: 15) {
                    Label(model.disk.name, systemImage: "internaldrive.fill")
                        .foregroundStyle(.secondary).fontWeight(.semibold).lineLimit(1)
                    Text("Where did the\nspace go?").font(.system(size: wide ? 38 : 31, weight: .bold, design: .rounded))
                    Text("Scan this disk to see which files and folders use the most space. TreeMap needs access to read their names and sizes.")
                        .font(.system(size: model.textSize + 1)).lineSpacing(3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button { model.start() } label: {
                        Label("Scan Disk", systemImage: "magnifyingglass").fontWeight(.semibold).padding(.horizontal, 18)
                    }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction).disabled(model.stale)
                    Label("Read-only. File details stay on this Mac.", systemImage: "lock.fill")
                        .font(.system(size: model.textSize - 1)).foregroundStyle(.secondary)
                }.frame(maxWidth: 326, alignment: .leading)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct Illustration: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            HStack(spacing: 4) {
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        block(0.58, 0.57, "folder.fill")
                        VStack(spacing: 4) {
                            block(0.57, 0.35, "photo.fill")
                            Mosaic(hue: 0.575, count: 12)
                        }.frame(width: w * 0.23)
                    }
                    HStack(spacing: 4) {
                        block(0.475, 0.52, "doc.fill")
                        block(0.47, 0.32, "")
                        Mosaic(hue: 0.48, count: 8)
                    }.frame(height: h * 0.28)
                }.frame(width: w * 0.59)
                VStack(spacing: 4) {
                    block(0.725, 0.45, "square.grid.2x2.fill")
                    Mosaic(hue: 0.72, count: 10).frame(height: h * 0.21)
                    HStack(spacing: 4) {
                        block(0.088, 0.52, "")
                        block(0.105, 0.35, "")
                    }.frame(height: h * 0.28)
                }
            }.clipShape(RoundedRectangle(cornerRadius: 16))
        }.aspectRatio(1.28, contentMode: .fit).accessibilityHidden(true)
    }
    func block(_ hue: Double, _ saturation: Double, _ symbol: String) -> some View {
        RoundedRectangle(cornerRadius: 5).fill(Color(hue: hue, saturation: saturation, brightness: 0.94))
            .overlay { if !symbol.isEmpty { Image(systemName: symbol).font(.system(size: 24)).foregroundStyle(.white.opacity(0.92)) } }
    }
}
