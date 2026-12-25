#if canImport(XCTest) && !STANDALONE
import XCTest
@testable import TreeMap
#else
import Foundation

// Apple's standalone Command Line Tools ship without XCTest.
class XCTestCase {
    var cleanup: [() throws -> Void] = []
    func addTeardownBlock(_ block: @escaping () throws -> Void) { cleanup.append(block) }
}
func XCTAssertEqual<T: Equatable>(_ a: T, _ b: T) { precondition(a == b, "\(a) != \(b)") }
func XCTAssertEqual(_ a: CGFloat, _ b: CGFloat, accuracy: CGFloat) { precondition(abs(a-b) <= accuracy) }
func XCTAssertGreaterThan<T: Comparable>(_ a: T, _ b: T) { precondition(a > b) }
func XCTAssertTrue(_ condition: Bool) { precondition(condition) }
func XCTAssertFalse(_ condition: Bool) { precondition(!condition) }
func XCTAssertNotNil<T>(_ value: T?) { precondition(value != nil) }

@main struct Runner {
    static func main() async throws {
        let tests = TreeMapTests()
        defer { for cleanup in tests.cleanup { try? cleanup() } }
        try tests.testAllocationAndReconciliation()
        try tests.testPartialAndFailure()
        try tests.testLimitedAccessAndPartialTotals()
        tests.testLayout()
        try await tests.testSearchAndHistory()
        print("All TreeMap tests passed")
    }
}
#endif

final class TreeMapTests: XCTestCase {
    func fixture() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let folder = url.appendingPathComponent("Field Trip")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(repeating: 3, count: 8192).write(to: folder.appendingPathComponent("Coast.mov"))
        try Data(repeating: 4, count: 4096).write(to: folder.appendingPathComponent("Coast.zip"))
        try Data().write(to: url.appendingPathComponent("empty"))
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return url
    }

    func testAllocationAndReconciliation() throws {
        let url = try fixture()
        let file = url.appendingPathComponent("Field Trip/Coast.mov")
        try FileManager.default.linkItem(at: file, to: url.appendingPathComponent("duplicate"))
        try FileManager.default.createSymbolicLink(at: url.appendingPathComponent("loop"), withDestinationURL: url)
        var tree = Scanner(disk: Disk(url)) { _ in }.run()
        XCTAssertEqual(tree.items.count, 7)
        XCTAssertEqual(tree.items.filter(\.duplicate).count, 1)
        XCTAssertEqual(tree.items.filter { $0.kind == .link }.count, 1)
        XCTAssertEqual(tree.measured, tree.items.filter { !$0.folder }.reduce(0) { $0 + $1.size })
        let actual = tree.measured
        XCTAssertGreaterThan(actual, 0)
        tree.reconcile(nil)
        tree.reconcile(actual - 100)
        XCTAssertEqual(tree.items.count, 7)
        tree.reconcile(actual + 3000)
        XCTAssertEqual(tree.measured, actual)
        XCTAssertEqual(tree.items.last?.size, 3000)
        XCTAssertEqual(tree.children(0).reduce(0) { $0 + tree.items[$1].size }, actual + 3000)
    }

    func testPartialAndFailure() throws {
        let url = try fixture()
        let worker = Scanner(disk: Disk(url)) { _ in }
        worker.stop()
        let partial = worker.run()
        XCTAssertTrue(partial.stopped)
        XCTAssertEqual(partial.items[0].end, partial.items.count)
        XCTAssertNotNil(Scanner(disk: Disk(url.appendingPathComponent("missing"))) { _ in }.run().failure)
    }

    func testLimitedAccessAndPartialTotals() throws {
        let url = try fixture()
        let locked = url.appendingPathComponent("Locked")
        let manager = FileManager.default
        try manager.createDirectory(at: locked, withIntermediateDirectories: false)
        try manager.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)
        defer { try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path) }
        let tree = Scanner(disk: Disk(url)) { _ in }.run()
        if getuid() != 0 {
            XCTAssertEqual(tree.skipped.map { tree.path($0) }, [locked.path])
            XCTAssertEqual(tree.items[tree.resolve(["Locked"])].amount, "Unknown")
        }
        XCTAssertGreaterThan(tree.measured, 0)
        XCTAssertEqual(tree.resolve(["Field Trip", "missing"]), tree.resolve(["Field Trip"]))

        for i in 0..<300 {
            try Data(repeating: 1, count: 4096).write(to: url.appendingPathComponent("file-\(i)"))
        }
        var worker: Scanner!
        worker = Scanner(disk: Disk(url)) { _ in worker.stop() }
        let stopped = worker.run()
        worker = nil
        XCTAssertTrue(stopped.stopped)
        XCTAssertGreaterThan(stopped.items.count, 1)
        XCTAssertEqual(stopped.measured, stopped.items.filter { !$0.folder }.reduce(0) { $0 + $1.size })
        let complete = Scanner(disk: Disk(url)) { _ in }.run()
        XCTAssertFalse(complete.stopped)
        XCTAssertGreaterThan(complete.measured, stopped.measured)
    }

    func testLayout() {
        let rect = CGRect(x: 0, y: 0, width: 800, height: 440)
        let result = MapLayout.partition([(0,40), (1,20), (2,15), (3,5)][...], total: 80, rect: rect)
        for (id, size, box) in result {
            XCTAssertEqual(box.width * box.height, rect.width * rect.height * CGFloat(size) / 80, accuracy: 0.01)
            for (other, _, area) in result where other != id { XCTAssertFalse(box.intersects(area)) }
        }
    }

    @MainActor func testSearchAndHistory() async throws {
        let url = try fixture()
        let tree = Scanner(disk: Disk(url)) { _ in }.run()
        let model = Model()
        model.tree = tree
        model.updateRows()
        let folder = tree.resolve(["Field Trip"])
        XCTAssertEqual(model.rows.count, 2)
        XCTAssertEqual(tree.items[model.rows.last!].size, 0)
        model.pin(folder)
        model.open(folder)
        model.back()
        XCTAssertEqual(model.selected, folder)
        model.forward()
        XCTAssertEqual(model.visit.root, folder)
        model.back()
        model.search("COAST")
        while model.searching { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(model.rows.map { tree.items[$0].name }, ["Coast.mov", "Coast.zip"])
        model.move(1); model.move(1); model.enter()
        XCTAssertEqual(model.visit.root, folder)
        XCTAssertEqual(tree.path(model.selected!), url.appendingPathComponent("Field Trip/Coast.zip").path)
        model.clearSearch()
        XCTAssertEqual(model.visit.root, 0)
        XCTAssertEqual(model.selected, folder)
    }
}
