import Foundation
import Darwin

func bytes(_ value: Int64) -> String {
    if value == 0 { return "0 bytes" }
    return ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
}

struct Disk: Identifiable, Equatable {
    let url: URL
    let name: String
    let uuid: String?
    let total: Int64?
    let free: Int64?
    var used: Int64? { guard let total, let free, total >= free else { return nil }; return total - free }
    var id: String { (uuid ?? "") + ":" + url.path }

    init(_ url: URL) {
        self.url = url
        let info = try? url.resourceValues(forKeys: [.volumeNameKey, .volumeUUIDStringKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey])
        name = info?.volumeName ?? (url.path == "/" ? "Startup Disk" : url.lastPathComponent)
        uuid = info?.volumeUUIDString
        total = info?.volumeTotalCapacity.map(Int64.init)
        free = info?.volumeAvailableCapacity.map(Int64.init)
    }

    static func mounted() -> [Disk] {
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsLocalKey], options: .skipHiddenVolumes) ?? []
        return [Disk(URL(fileURLWithPath: "/"))] + volumes.filter {
            $0.path != "/" && (try? $0.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) == true
        }.map(Disk.init)
    }
}

struct Entry {
    enum Kind { case folder, file, link, gap }
    let name: String
    let parent: Int
    var size: Int64
    var end: Int
    let kind: Kind
    var skipped = false
    var duplicate = false
    var folder: Bool { kind == .folder }
}

// Entries are in preorder. A subtree is a contiguous range, so even a
// multi-million-file search needs neither a path index nor a recursive walk.
struct Tree {
    var items: [Entry]
    var base: String
    var skipped: [Int] = []
    var stopped = false
    var failure: String?
    var measured: Int64 { items[0].size - (items.last?.kind == .gap ? items.last!.size : 0) }
    func children(_ id: Int) -> [Int] {
        var result = [Int]()
        var i = id + 1
        while i < items[id].end {
            result.append(i)
            i = items[i].end
        }
        return result
    }
    func chain(_ id: Int) -> [Int] {
        var i = id, result = [Int]()
        while i >= 0 { result.append(i); i = items[i].parent }
        return result.reversed()
    }
    func path(_ id: Int) -> String {
        if items[id].kind == .gap { return items[0].name }
        return chain(id).dropFirst().reduce(base) { ($0 as NSString).appendingPathComponent(items[$1].name) }
    }
    func resolve(_ components: [String]) -> Int {
        var id = 0
        for name in components {
            guard let next = children(id).first(where: { items[$0].name == name }) else { break }
            id = next
        }
        return id
    }
    mutating func reconcile(_ used: Int64?) {
        guard let used, used > measured, items.last?.kind != .gap, failure == nil else { return }
        items.append(Entry(name: "Unattributed", parent: 0, size: used - measured, end: items.count + 1, kind: .gap))
        items[0].size = used
        items[0].end = items.count
    }
}

struct ProgressInfo {
    var count = 0
    var size: Int64 = 0
    var path = ""
}

final class Scanner {
    private var tree: Tree
    private var device: dev_t = 0
    private var links = Set<ino_t>()
    private var status = ProgressInfo()
    private var last = Date.distantPast
    private let progress: (ProgressInfo) -> Void
    private let lock = NSLock()
    private var cancelled = false
    func stop() { lock.withLock { cancelled = true } }
    init(disk: Disk, progress: @escaping (ProgressInfo) -> Void) {
        tree = Tree(items: [Entry(name: disk.name, parent: -1, size: 0, end: 1, kind: .folder)], base: disk.url.path)
        self.progress = progress
    }

    func run() -> Tree {
        var info = stat()
        guard lstat(tree.base, &info) == 0 else { tree.failure = String(cString: strerror(errno)); return tree }
        device = info.st_dev
        scan(0, tree.base)
        // Transfer ownership so appending a gap doesn't copy the whole scan.
        let result = tree
        tree.items = []
        return result
    }

    private func skip(_ id: Int, _ error: Int32) {
        tree.items[id].skipped = true
        tree.skipped.append(id)
        if id == 0 { tree.failure = String(cString: strerror(error)) }
    }

    private func scan(_ id: Int, _ path: String) {
        guard let dir = opendir(path) else { skip(id, errno); return }
        defer { closedir(dir); tree.items[id].end = tree.items.count }
        var sum: Int64 = 0
        while !tree.stopped {
            errno = 0
            guard let pointer = readdir(dir) else {
                if errno != 0 { skip(id, errno) }
                break
            }
            if lock.withLock({ cancelled }) { tree.stopped = true; break }
            let name = withUnsafePointer(to: &pointer.pointee.d_name) {
                String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self))
            }
            if name == "." || name == ".." { continue }
            let full = path == "/" ? "/" + name : path + "/" + name
            // macOS already exposes the Data volume via firmlinks at /.
            if full == "/System/Volumes/Data" { continue }
            var info = stat()
            let failed = lstat(full, &info) != 0
            let error = errno
            if !failed && info.st_dev != device { continue }
            let mode = info.st_mode & S_IFMT
            let folder = failed ? pointer.pointee.d_type == DT_DIR : mode == S_IFDIR
            let duplicate = !folder && info.st_nlink > 1 && !links.insert(info.st_ino).inserted
            let size = folder || duplicate ? 0 : max(0, info.st_blocks * 512)
            let child = tree.items.count
            tree.items.append(Entry(name: name, parent: id, size: size, end: child + 1,
                                    kind: folder ? .folder : mode == S_IFLNK ? .link : .file, duplicate: duplicate))
            status.count += 1
            status.size += size
            if status.count % 256 == 1 && last.timeIntervalSinceNow < -0.15 {
                last = Date(); status.path = path; progress(status)
            }
            if failed { skip(child, error) }
            else if folder { scan(child, full) }
            sum += tree.items[child].size
        }
        tree.items[id].size = sum
    }
}
