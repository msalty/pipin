import XCTest
@testable import PipCore

final class PipTests: XCTestCase {
    func testMenuShowsProviderAndActualAccess() {
        func interpreter(_ prefix: String, managed: Bool = false, virtual: Bool = false,
                         pip: String? = "25", hint: String? = nil) -> Interpreter {
            Interpreter(path: prefix + "/bin/python3", version: "3.13", prefix: prefix,
                        virtual: virtual, managed: managed, pip: pip, managerHint: hint)
        }
        XCTAssertEqual(interpreter("/Library/Frameworks/Python.framework/Versions/3.13").menuTitle,
                       "Python 3.13 — Python.org · Editable")
        XCTAssertEqual(interpreter("/custom/python", managed: true, hint: "uv").menuTitle,
                       "Python 3.13 — uv · Read-only")
        XCTAssertEqual(interpreter("/opt/homebrew/Cellar/python@3.13/3.13", managed: true).provider, "Homebrew")
        XCTAssertEqual(interpreter("/custom/python", pip: nil).menuTitle, "Python 3.13 — Unknown source · Read-only")
        XCTAssertEqual(interpreter("/project/.venv", virtual: true).menuTitle, ".venv · 3.13 — Virtual environment · Editable")
        XCTAssertEqual(interpreter("/Applications/Xcode.app/Contents/Developer", managed: true).provider, "Apple Xcode")
        XCTAssertEqual(interpreter("/custom/python", managed: true).provider, "External manager")
        XCTAssertEqual(interpreter("/custom/env", hint: "Conda").provider, "Conda")
    }

    func testNamesAndArguments() throws {
        for bad in ["-r", "foo/bar", "foo;id", "abc\n", ".env", "file:foo", "a==b", ""] {
            XCTAssertThrowsError(try Operation.install.arguments(name: bad))
        }
        XCTAssertThrowsError(try Operation.install.arguments(name: "ok", version: "1 --user"))
        XCTAssertThrowsError(try Operation.remove.arguments(name: "PIP"))
        XCTAssertEqual(try Operation.update.arguments(name: "my_project", version: "2.0rc1"), ["install", "--upgrade", "my_project==2.0rc1"])
        XCTAssertEqual(Project.key("My_..pkg"), "my-pkg")
        XCTAssertEqual(SearchIndex.normalize("My_..pkg"), "my-pkg")
        XCTAssertEqual(try SearchIndex.rank(["abc-py", "pytest", "py", "py-x"], query: "PY", limit: 3), ["py", "py-x", "pytest"])
    }

    func testDiscovery() async throws {
        let paths = Python.candidates(custom: [])
        XCTAssertFalse(paths.isEmpty)
        for path in paths {
            let env = try await Python.inspect(path)
            let list = try await Python.packages(env)
            print(env.menuTitle, env.path, list.count)
            if env.pip != nil { XCTAssertTrue(list.contains { $0.id == "pip" }) }
            if path == "/usr/bin/python3" { XCTAssertNotNil(env.restriction) }
        }
    }

    func testLiveLifecycle() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE_TEST"] == "1")
        let paths = Python.candidates(custom: [])
        let base = try await Python.inspect(XCTUnwrap(paths.first))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pip test " + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let env = try await Python.create(base, folder: folder)
        guard env.virtual, URL(fileURLWithPath: env.prefix).resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path else {
            return XCTFail("Test must be isolated")
        }
        let name = "packaging"
        let info = try await PyPI.details(name)
        XCTAssertEqual(info.name, name)
        _ = try await Python.change(env, .install, name: name, version: "23.2")
        let installed = try await Python.packages(env)
        XCTAssertEqual(installed.first { $0.id == name }?.version, "23.2")
        let updates = try await Python.outdated(env)
        XCTAssertTrue(updates.contains { $0.name == name })
        _ = try await Python.change(env, .update, name: name)
        let after = try await Python.packages(env)
        XCTAssertNotEqual(after.first { $0.id == name }?.version, "23.2")
        _ = try await Python.change(env, .remove, name: name)
        let final = try await Python.packages(env)
        XCTAssertFalse(final.contains { $0.id == name })
    }

    func testLiveSearch() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE_TEST"] == "1")
        let list = try await SearchIndex.shared.matches("numpy")
        print(list.prefix(6))
        XCTAssertEqual(list.first, "numpy")
        XCTAssertGreaterThan(list.count, 10)
        let first = try await SearchIndex.shared.browse(letter: "J", query: "", page: 0, size: 25)
        let next = try await SearchIndex.shared.browse(letter: "J", query: "", page: 1, size: 25)
        XCTAssertTrue(first.names.allSatisfy { $0.hasPrefix("j") })
        XCTAssertEqual(first.count, next.count)
        XCTAssertEqual(next.names.count, 25)
        XCTAssertTrue(Set(first.names).isDisjoint(with: next.names))
        let search = try await SearchIndex.shared.browse(letter: "", query: "numpy", page: 0, size: 25)
        XCTAssertEqual(search.names.first, "numpy")
    }
}
