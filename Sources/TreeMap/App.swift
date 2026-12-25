import SwiftUI

@main
struct TreeMapApp: App {
    @State private var model = Model()
    @State private var focusSearch = false
    var body: some Scene {
        Window("TreeMap", id: "disk") {
            Content(model: model, focusSearch: $focusSearch)
                .frame(minWidth: 670, minHeight: 490)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1040, height: 680)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Choose Disk…") { model.refresh(); model.choose = true }.keyboardShortcut("d")
                Button(model.scanner == nil ? "Scan Disk" : "Stop Scan") {
                    if model.scanner == nil { model.start() } else { model.stop() }
                }.keyboardShortcut("r").disabled(model.stale)
            }
            CommandMenu("Explore") {
                Button("Back") { model.back() }.keyboardShortcut("[").disabled(!model.active && model.backStack.isEmpty)
                Button("Forward") { model.forward() }.keyboardShortcut("]").disabled(model.active || model.forwardStack.isEmpty)
                Button("Enclosing Folder") {
                    if let tree = model.tree, model.visit.root > 0 { model.open(tree.items[model.visit.root].parent) }
                }.keyboardShortcut(.upArrow).disabled(model.visit.root == 0)
                Divider()
                Group {
                    Button("Search") { focusSearch.toggle() }.keyboardShortcut("f")
                    Button("Toggle List") { model.toggleList() }.keyboardShortcut("l")
                    Button("Sort by Name") { model.sort(byName: true) }.keyboardShortcut("1")
                    Button("Sort by Size") { model.sort(byName: false) }.keyboardShortcut("2")
                    Button("Show in Map") { if let id = model.selected { model.showInMap(id) } }.keyboardShortcut("m", modifiers: [.command, .shift]).disabled(model.selected == nil)
                    Button("Reveal in Finder") { model.reveal() }.keyboardShortcut("r", modifiers: [.command, .shift]).disabled(!model.canReveal)
                    Button("Copy Path") { model.copyPath() }.keyboardShortcut("c", modifiers: [.command, .option]).disabled(!model.canReveal)
                    Button("Review Access…") { model.access = true }.disabled(model.tree?.skipped.isEmpty != false)
                }.disabled(!model.browsing)
                Divider()
                Button("Larger Text") { model.textSize = min(20, model.textSize + 1) }.keyboardShortcut("+")
                Button("Smaller Text") { model.textSize = max(11, model.textSize - 1) }.keyboardShortcut("-")
                Button("Actual Size") { model.textSize = 13 }.keyboardShortcut("0")
            }
        }
    }
}

struct Content: View {
    @Bindable var model: Model
    @Binding var focusSearch: Bool
    @FocusState var exploring: Bool
    var body: some View {
        VStack(spacing: 0) {
            Capacity(model: model)
            if model.stale {
                HStack {
                    Label("Disk disconnected. Results are stale.", systemImage: "eject.fill")
                    Spacer()
                    Button("Choose Disk") { model.refresh(); model.choose = true }
                }.padding(.bottom, 8)
            }
            if let tree = model.tree, let error = tree.failure {
                Notice(icon: "externaldrive.badge.exclamationmark", title: "Couldn’t scan this disk", detail: error, action: "Retry") { model.start() }
            } else if let tree = model.tree {
                PathBar(model: model, tree: tree)
                HStack(spacing: 12) {
                    if tree.items[model.visit.root].size > 0 {
                        MapView(model: model, tree: tree)
                    } else {
                        let node = tree.items[model.visit.root]
                        let empty = node.end == model.visit.root + 1
                        Notice(icon: node.skipped ? "lock" : "folder", title: node.skipped ? "Access limited" : tree.stopped && empty ? "Scan stopped" : empty ? "No items in this folder" : "No measurable local size",
                               detail: node.skipped ? "This folder could not be read." : "",
                               action: empty ? (model.visit.root == 0 ? "Rescan" : "Go Back") : "Show List") {
                            if !empty { model.visit.list = true }
                            else if model.visit.root == 0 { model.start() }
                            else { model.open(node.parent) }
                        }
                    }
                    if model.panel { SidePanel(model: model, tree: tree).frame(width: 270) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .focusable().focusEffectDisabled().focused($exploring)
                .onAppear { exploring = true }
                .onMoveCommand { direction in model.move(direction == .left || direction == .up ? -1 : 1) }
                .onKeyPress(.return) { model.enter(); return .handled }
                .onExitCommand { model.dismiss() }
                .simultaneousGesture(TapGesture().onEnded { exploring = true })
            } else if model.scanner != nil {
                VStack(spacing: 15) {
                    ProgressView().controlSize(.large)
                    Text(model.stopping ? "Stopping scan…" : "Scanning \(model.disk.name)").font(.title2.bold())
                    Text(model.progress.path).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                    Text("\(model.progress.count.formatted()) items  ·  \(bytes(model.progress.size)) mapped  ·  Provisional")
                        .monospacedDigit()
                    Button("Stop") { model.stop() }.disabled(model.stopping).controlSize(.large)
                }.padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else { Welcome(model: model) }
            Footer(model: model)
        }
        .font(.system(size: model.textSize))
        .padding(.horizontal, 20)
        .background(Color(nsColor: .controlBackgroundColor))
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button("Back", systemImage: "chevron.left") { model.back() }.disabled(!model.active && model.backStack.isEmpty)
                Button("Forward", systemImage: "chevron.right") { model.forward() }.disabled(model.active || model.forwardStack.isEmpty)
            }
            ToolbarItem(placement: .navigation) {
                Menu {
                    ForEach(model.disks) { disk in
                        Button { model.selectDisk(disk) } label: {
                            if disk.id == model.disk.id { Label(disk.name, systemImage: "checkmark") }
                            else { Text(disk.name) }
                        }
                    }
                } label: { Text(model.disk.name).fontWeight(.semibold).lineLimit(1) }
            }
            #if compiler(>=6.2)
            if #available(macOS 26, *) {
                ToolbarSpacer(.flexible, placement: .primaryAction)
            }
            #endif
            ToolbarItem(placement: .primaryAction) {
                SearchField(model: model, focusRequest: focusSearch) { exploring = true }
                    .frame(width: 162)
            }
            ToolbarItem(placement: .primaryAction) {
                Button { model.toggleList(); exploring = true } label: { Label("List", systemImage: "list.bullet").labelStyle(.titleAndIcon) }
                    .disabled(!model.browsing).help("Toggle List (⌘L)")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { model.start() } label: {
                    Label(model.tree == nil ? "Scan Disk" : "Rescan", systemImage: "arrow.clockwise").labelStyle(.titleAndIcon)
                }.disabled(model.scanner != nil || model.stale)
            }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in model.refresh() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in model.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.refresh() }
        .sheet(isPresented: $model.choose) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Choose Disk").font(.title2.bold())
                ForEach(model.disks) { disk in
                    Button { model.selectDisk(disk) } label: {
                        HStack {
                            Label(disk.name, systemImage: "internaldrive")
                            Spacer()
                            Text(disk.total.map(bytes) ?? "Unknown capacity")
                        }.padding(6)
                    }
                }
                Button("Cancel") { model.choose = false }.keyboardShortcut(.cancelAction)
            }.padding(24).frame(width: 400)
        }
        .sheet(isPresented: $model.access) {
            if let tree = model.tree {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Limited access").font(.title2.bold())
                    Text("These locations couldn’t be read. Permissions or changes during the scan may be responsible. You can continue exploring or review Full Disk Access and rescan.")
                    List(tree.skipped, id: \.self) { id in Text(tree.path(id)).textSelection(.enabled) }
                    HStack {
                        Button("Open Privacy Settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                        }
                        Spacer()
                        Button("Done") { model.access = false }.keyboardShortcut(.defaultAction)
                    }
                }.padding(24).frame(width: 500, height: 400)
            }
        }
    }
}
