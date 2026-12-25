import AppKit
import Observation
import UniformTypeIdentifiers

struct Visit {
    var root = 0
    var selected: Int?
    var list = false
    var group: [Int]?
}

@MainActor @Observable final class Model {
    var disks = Disk.mounted()
    var disk = Disk(URL(fileURLWithPath: "/"))
    var tree: Tree?
    var scanTime: Date?
    var scanner: Scanner?
    var progress = ProgressInfo()
    var stopping = false
    var stale = false
    var access = false
    var choose = false
    var visit = Visit()
    var backStack = [Visit]()
    var forwardStack = [Visit]()
    var query = ""
    var origin: Visit?
    var matches = [Int]()
    var hits = Set<Int>()
    var hitOrder = [Int]()
    var searching = false
    var sortName = false
    var ascending = false
    var rows = [Int]()
    var textSize: CGFloat = 13
    var hover: Int?
    var message = ""
    private var searchTask: Task<Void, Never>?
    private var generation = UUID()
    var active: Bool { origin != nil }
    var panel: Bool { active || visit.list || visit.selected != nil }
    var browsing: Bool { tree != nil && tree?.failure == nil && scanner == nil }
    var selected: Int? { visit.selected }
    var canReveal: Bool { !stale && selected.map { tree?.items[$0].kind != .gap } == true }
    func refresh() {
        disks = Disk.mounted()
        if !disks.contains(where: { $0.id == disk.id }) {
            stale = true
            scanner?.stop()
        } else if tree == nil && scanner == nil { disk = Disk(disk.url); stale = false }
    }
    func selectDisk(_ value: Disk) {
        choose = false
        guard disk.id != value.id || stale else { return }
        scanner?.stop()
        generation = UUID()
        scanner = nil
        clearSearch()
        disk = value; tree = nil; scanTime = nil; stale = false
        reset(Visit())
    }
    private func reset(_ value: Visit) {
        visit = value; backStack = []; forwardStack = []; hover = nil; message = ""
        updateRows()
    }
    func start() {
        guard scanner == nil, !stale else { return }
        clearSearch()
        let location = tree?.chain(visit.root).dropFirst().map { tree!.items[$0].name } ?? []
        let selection = selected.map { id in tree!.chain(id).dropFirst().map { tree!.items[$0].name } }
        let list = visit.list
        tree = nil; reset(Visit()); stopping = false
        progress = ProgressInfo(path: disk.url.path)
        let token = UUID()
        generation = token
        let worker = Scanner(disk: disk) { [weak self] value in
            DispatchQueue.main.async {
                if self?.generation == token { self?.progress = value }
            }
        }
        scanner = worker
        Task {
            var result = await Task.detached(priority: .userInitiated) { worker.run() }.value
            guard token == generation else { return }
            refresh()
            if !stale { disk = Disk(disk.url) }
            result.reconcile(disk.used)
            tree = result; scanner = nil; scanTime = Date()
            var root = result.resolve(location)
            if !result.items[root].folder { root = result.items[root].parent }
            var pin: Int?
            if let selection {
                let found = result.resolve(selection)
                if result.chain(found).count == selection.count + 1 { pin = found }
                else if result.items[found].folder { root = found }
            }
            reset(Visit(root: root, selected: pin, list: list))
        }
    }
    func stop() { stopping = true; scanner?.stop() }
    func go(_ next: Visit) {
        if active { clearSearch() }
        backStack.append(visit); forwardStack = []
        restore(next)
    }
    func restore(_ value: Visit) {
        visit = value; hover = nil; message = ""; updateRows()
    }
    func back() {
        if active { clearSearch(); return }
        guard let prior = backStack.popLast() else { return }
        forwardStack.append(visit); restore(prior)
    }
    func forward() {
        guard !active, let next = forwardStack.popLast() else { return }
        backStack.append(visit); restore(next)
    }
    func open(_ id: Int) {
        guard let tree, tree.items[id].folder else { return }
        go(Visit(root: id, list: visit.list && visit.group == nil))
    }
    func showInMap(_ id: Int) {
        guard let tree else { return }
        let parent = tree.items[id].parent
        if active { restore(Visit(root: parent, selected: id)) }
        else { go(Visit(root: parent, selected: id)) }
    }
    func pin(_ id: Int) {
        visit.selected = id; message = ""
        if let tree, NSWorkspace.shared.isVoiceOverEnabled, let window = NSApp?.keyWindow {
            let node = tree.items[id]
            NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [
                .announcement: "Selected, \(node.name), \(node.type), \(node.amount), \(tree.path(id))",
                .priority: NSAccessibilityPriorityLevel.high.rawValue
            ])
        }
    }
    func toggleList() {
        if active { clearSearch(); return }
        visit.list.toggle(); visit.group = nil; updateRows()
    }
    func dismiss() {
        if active { clearSearch() }
        else if selected != nil { visit.selected = nil }
        else if visit.group != nil { back() }
        else { visit.list = false }
    }
    func search(_ text: String) {
        guard text != query, let tree else { return }
        if text.isEmpty { clearSearch(); return }
        searchTask?.cancel()
        if origin == nil { origin = visit }
        query = text; searching = true; matches = []; hits = []; hitOrder = []; rows = []
        let root = origin!.root
        visit = Visit(root: root); hover = nil
        let range = (root + 1)..<tree.items[root].end
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled else { return }
            let work = Task.detached(priority: .userInitiated) { () -> ([Int], [Int], Set<Int>) in
                var found = [Int]()
                let needle = text.lowercased()
                for i in range {
                    if i % 1024 == 0 && Task.isCancelled { return ([], [], []) }
                    let item = tree.items[i]
                    if item.kind != .gap && item.name.lowercased().contains(needle) { found.append(i) }
                }
                return (found.sorted { tree.items[$0].size > tree.items[$1].size }, found, Set(found))
            }
            let found = await withTaskCancellationHandler(operation: { await work.value }, onCancel: { work.cancel() })
            guard !Task.isCancelled else { return }
            matches = found.0; hitOrder = found.1; hits = found.2; searching = false; updateRows()
        }
    }
    // Binary search the preorder index for matches inside collapsed folders.
    func containsHit(_ id: Int) -> Bool {
        if hits.contains(id) { return true }
        guard let tree, tree.items[id].folder else { return false }
        var lo = 0, hi = hitOrder.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if hitOrder[mid] < id { lo = mid + 1 } else { hi = mid }
        }
        return lo < hitOrder.count && hitOrder[lo] < tree.items[id].end
    }
    func clearSearch() {
        searchTask?.cancel(); searchTask = nil; query = ""; searching = false
        matches = []; hits = []; hitOrder = []
        if let old = origin { origin = nil; restore(old) }
    }
    func sort(byName: Bool) {
        ascending = sortName == byName ? !ascending : byName
        sortName = byName; updateRows()
    }
    func updateRows() {
        guard let tree else { rows = []; return }
        if active { rows = matches; return }
        let ids = visit.group ?? tree.children(visit.root)
        rows = ids.sorted {
            let a = tree.items[$0], b = tree.items[$1]
            if !sortName && a.size != b.size { return ascending ? a.size < b.size : a.size > b.size }
            return a.name.localizedStandardCompare(b.name) == (sortName && !ascending ? .orderedDescending : .orderedAscending)
        }
    }
    func move(_ delta: Int) {
        guard !rows.isEmpty else { return }
        let index = selected.flatMap { rows.firstIndex(of: $0) }
        pin(rows[min(rows.count - 1, max(0, index.map { $0 + delta } ?? 0))])
        if let selected, tree?.items[selected].size == 0 && !active { visit.list = true }
    }
    func enter() {
        guard let id = selected else { return }
        if active { showInMap(id) } else { open(id) }
    }
    func reveal() {
        guard canReveal, let tree, let id = selected else { return }
        let path = tree.path(id)
        var info = stat()
        guard lstat(path, &info) == 0 else { message = "Item unavailable. Rescan to update."; return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }
    func copyPath() {
        guard let tree, let id = selected, tree.items[id].kind != .gap else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(tree.path(id), forType: .string)
        message = "Path copied"
    }
}

extension Entry {
    var type: String {
        switch kind {
        case .folder: return "Folder"
        case .gap: return "Unattributed space"
        case .link: return "Symbolic link"
        case .file: return UTType(filenameExtension: (name as NSString).pathExtension)?.localizedDescription ?? "File"
        }
    }
    var icon: String { skipped ? "lock.fill" : folder ? "folder.fill" : kind == .gap ? "square.dashed" : "doc" }
    var amount: String { skipped && size == 0 ? "Unknown" : bytes(size) }
}
