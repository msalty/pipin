import XCTest
@testable import PipCore

final class DependencyTests: XCTestCase {
    private func package(_ id: String, _ deps: [String] = [], optional: [String] = [], requested: Bool = false,
                         automatic: Bool = true, complete: Bool = true) -> Distribution {
        Distribution(name: id, version: "1", summary: "", location: "", commands: [], requires: deps,
                     optional: optional, requested: requested, automatic: automatic, complete: complete, declarations: deps)
    }

    private func graph(_ packages: Distribution...) -> DependencyGraph {
        DependencyGraph(Dictionary(uniqueKeysWithValues: packages.map { ($0.id, $0) }))
    }

    func testSharedAndExplicitDependenciesStay() {
        let g = graph(package("app", ["a", "b", "d", "e", "f", "pip", "wheel"], requested: true),
                      package("a", ["deep", "b"]), package("deep"), package("b", ["c"]), package("c"),
                      package("d", ["saved"], requested: true), package("saved"), package("e", automatic: false),
                      package("f"), package("other", ["b"], optional: ["f"]), package("pip"), package("wheel"), package("unrelated"))
        XCTAssertEqual(g.orphans(removing: "app"), ["a", "deep"])
        XCTAssertEqual(g.parents["b"], ["a","app","other"])
        XCTAssertEqual(g.roots, ["app","d","other","unrelated"])
    }

    func testCyclesAndIncompleteMetadata() {
        let g = graph(package("app", ["b"]), package("b", ["c"]), package("c", ["b"]), package("x", ["y"]), package("y", ["x"]))
        XCTAssertEqual(g.orphans(removing: "app"), ["b", "c"])
        XCTAssertEqual(g.roots, ["app", "x"])
        XCTAssertEqual(graph(package("app", ["b"]), package("b", complete: false)).orphans(removing: "app"), [])
    }

    func testLiveCleanup() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE_TEST"] == "1")
        let path = try XCTUnwrap(Python.candidates(custom: []).first)
        let base = try await Python.inspect(path)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pip-cleanup-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let env = try await Python.create(base, folder: folder)
        guard env.virtual, URL(fileURLWithPath: env.prefix).resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path else {
            return XCTFail("Expected an isolated virtual environment")
        }
        _ = try await Python.change(env, .install, name: "idna", version: "3.10")
        _ = try await Python.change(env, .install, name: "requests", version: "2.32.5")
        let before = try await Python.packages(env)
        let snapshot = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) })
        XCTAssertEqual(DependencyGraph(snapshot).orphans(removing: "requests"), ["certifi","charset-normalizer","urllib3"])
        var stale = snapshot
        stale.removeValue(forKey: "pip")
        do {
            _ = try await Python.removeWithDependencies(env, root: "requests", snapshot: stale)
            XCTFail("Stale plan should fail")
        } catch { XCTAssertTrue(error.localizedDescription.contains("environment changed")) }
        _ = try await Python.removeWithDependencies(env, root: "requests", snapshot: snapshot)
        let after = try await Python.packages(env)
        XCTAssertTrue(after.contains { $0.id == "idna" })
        XCTAssertTrue(after.contains { $0.id == "pip" })
        XCTAssertTrue(Set(after.map(\.id)).isDisjoint(with: ["requests","certifi","charset-normalizer","urllib3"]))
    }
}
