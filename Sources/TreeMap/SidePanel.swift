import SwiftUI

struct SidePanel: View {
    let model: Model
    let tree: Tree
    var listed: Bool { model.active || model.visit.list }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if model.active {
                    Text(model.searching ? "Searching…" : "\(model.matches.count.formatted()) matches").bold()
                    Spacer()
                    Button("Clear Search") { model.clearSearch() }.buttonStyle(.link)
                } else {
                    Text(listed ? "\(model.rows.count.formatted()) items" : "Selection").bold()
                    Spacer()
                    Button("Close", systemImage: "xmark.circle.fill") {
                        model.visit.selected = nil; model.visit.list = false; model.visit.group = nil
                        model.updateRows()
                    }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            if listed {
                if !model.active {
                    HStack {
                        sortButton("Name", byName: true)
                        Spacer()
                        sortButton("On disk", byName: false)
                    }.font(.system(size: model.textSize - 1)).foregroundStyle(.secondary)
                }
                Divider()
                if model.rows.isEmpty {
                    Text(model.searching ? "Looking for items…" : model.active ? "No matching items" : "No items to list")
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollViewReader { reader in
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(model.rows, id: \.self) { id in
                                    row(id).id(id)
                                }
                            }
                        }
                        .onChange(of: model.selected, initial: true) { if let id = model.selected { reader.scrollTo(id, anchor: .center) } }
                    }
                }
            }
            if let id = model.selected {
                if listed { Divider() }
                Inspector(model: model, tree: tree, id: id)
                    .frame(maxHeight: listed ? 218 : .infinity)
            }
        }.padding(14).background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 11))
    }

    func sortButton(_ text: String, byName: Bool) -> some View {
        Button { model.sort(byName: byName) } label: {
            HStack(spacing: 3) {
                Text(text)
                if model.sortName == byName { Image(systemName: model.ascending ? "chevron.up" : "chevron.down").font(.caption2) }
            }
        }.buttonStyle(.plain)
    }

    func row(_ id: Int) -> some View {
        let node = tree.items[id]
        let selected = model.selected == id
        return HStack(alignment: .top, spacing: 7) {
            Image(systemName: node.icon).foregroundStyle(selected ? Color.white : Color.secondary).frame(width: 15)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(node.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 4)
                    Text(node.amount).fixedSize().monospacedDigit()
                }
                if model.active {
                    Text(tree.path(node.parent)).lineLimit(1).truncationMode(.middle).font(.system(size: model.textSize - 2)).opacity(0.8)
                }
            }
        }.padding(7).contentShape(Rectangle())
        .background(selected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .foregroundStyle(selected ? Color.white : .primary)
        .onTapGesture(count: 2) { model.pin(id); model.enter() }
        .simultaneousGesture(TapGesture().onEnded { model.pin(id) })
        .help(tree.path(id) + " · " + node.amount)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(node.name), \(node.type), \(node.amount), \(tree.path(id))")
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction { model.pin(id) }
    }
}

struct Inspector: View {
    let model: Model
    let tree: Tree
    let id: Int
    var node: Entry { tree.items[id] }
    var share: String {
        let total = tree.items[model.visit.root].size
        guard total > 0, !node.skipped || node.size > 0 else { return "Unknown" }
        if node.size > 0 && Double(node.size) / Double(total) < 0.001 { return "<0.1%" }
        return (Double(node.size) / Double(total)).formatted(.percent.precision(.fractionLength(0...1)))
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Label(node.name, systemImage: node.icon).font(.system(size: model.textSize + 2, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(node.type).foregroundStyle(.secondary)
                Divider()
                LabeledContent("On disk", value: node.amount)
                LabeledContent("Of " + tree.items[model.visit.root].name, value: share)
                if node.kind == .gap {
                    Text("The disk reports more used space than the scan could identify. Skipped files, snapshots, filesystem data, or an unfinished scan can contribute to this gap.")
                } else {
                    Text("Location").foregroundStyle(.secondary)
                    Text(tree.path(id)).textSelection(.enabled).font(.system(size: model.textSize - 1))
                    if node.skipped { Text("Couldn’t read this location. Its size may be incomplete.") }
                    if node.duplicate { Text("Hard link. Its storage is counted at another path.") }
                    if model.active || model.visit.group != nil {
                        Button { model.showInMap(id) } label: { Text("Show in Map").frame(maxWidth: .infinity) }
                    }
                    if node.folder {
                        Button { model.open(id) } label: { Text("Open Folder").frame(maxWidth: .infinity) }
                    }
                    Button { model.reveal() } label: { Text("Reveal in Finder").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).disabled(!model.canReveal)
                    Button { model.copyPath() } label: { Text("Copy Path").frame(maxWidth: .infinity) }
                    if !model.message.isEmpty { Text(model.message).foregroundStyle(.secondary) }
                    Text("Allocated sizes are estimates. Shared blocks may appear in multiple files.")
                        .font(.system(size: model.textSize - 2)).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 2).padding(.vertical, 4)
        }.controlSize(.large).id(id)
    }
}
