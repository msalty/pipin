import Foundation

public struct Problem: LocalizedError {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public enum Project {
    public static func key(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: "[-_.]+", with: "-", options: .regularExpression)
    }

    public static func valid(_ name: String) -> Bool {
        name.utf8.count <= 200 && name.range(of: #"\A[A-Za-z0-9](?:[A-Za-z0-9._-]*[A-Za-z0-9])?\z"#, options: .regularExpression) != nil
    }
}

public struct Distribution: Decodable, Identifiable, Equatable {
    public let name, version, summary, location: String
    public let commands, requires, optional: [String]
    public let requested, automatic, complete: Bool
    let declarations: [String]

    // Removing a parent can deactivate an extra in a child without changing its installation.
    func sameInstallation(as previous: Distribution?) -> Bool {
        guard let previous else { return false }
        return name == previous.name && version == previous.version && location == previous.location &&
            declarations == previous.declarations && requested == previous.requested && automatic == previous.automatic &&
            complete && previous.complete && commands == previous.commands && summary == previous.summary
    }
    public var id: String { Project.key(name) }
}

public struct Interpreter: Decodable, Identifiable {
    public let path, version, prefix: String
    public let virtual, managed: Bool
    public let pip: String?
    let managerHint: String?
    public var id: String { path }
    public var label: String {
        if virtual { return URL(fileURLWithPath: prefix).lastPathComponent + " · " + version }
        return "Python " + version
    }
    // The provider identifies the installation. Only the existing pip policy determines access.
    public var provider: String {
        if let managerHint { return managerHint }
        if prefix.contains("/pipx/venvs/") { return "pipx" }
        if prefix.contains("/pypoetry/virtualenvs/") { return "Poetry" }
        if prefix.contains("/uv/tools/") { return "uv" }
        if prefix.contains("/.pyenv/versions/") { return "pyenv" }
        if virtual { return "Virtual environment" }
        if prefix.contains("/CommandLineTools/") { return "Apple Command Line Tools" }
        if path == "/usr/bin/python3" || prefix.contains("/Xcode.app/") { return "Apple Xcode" }
        if prefix.contains("/uv/python/") { return "uv" }
        if prefix.contains("/Cellar/python") || prefix.hasPrefix("/opt/homebrew/opt/python") || prefix.hasPrefix("/usr/local/opt/python") { return "Homebrew" }
        if prefix.hasPrefix("/Library/Frameworks/Python.framework/") || prefix.hasPrefix("/Library/Frameworks/PythonT.framework/") { return "Python.org" }
        return managed ? "External manager" : "Unknown source"
    }
    public var menuTitle: String {
        let access = restriction == nil ? "Editable" : "Read-only"
        return "\(label) — \(provider) · \(access)"
    }
    public var restriction: String? {
        if managed {
            let reason = provider == "External manager" ? "This Python is managed externally." : "\(provider) manages this Python installation."
            return reason + " Create or choose a virtual environment to make changes."
        }
        if pip == nil { return "This interpreter has no pip. Create a virtual environment or select a Python with pip." }
        return nil
    }
}

public struct Update: Decodable {
    public let name, latest_version: String
}

public enum Operation: String, Identifiable {
    case install = "Install", update = "Update", remove = "Uninstall"
    public var id: String { rawValue }

    public func arguments(name: String, version: String = "") throws -> [String] {
        guard Project.valid(name) else { throw Problem("Enter a valid PyPI project name.") }
        if self == .remove {
            guard Project.key(name) != "pip" else { throw Problem("PIP-in needs pip to manage this environment.") }
            return ["uninstall", "--yes", name]
        }
        guard version.isEmpty || (version.utf8.count <= 128 && version.range(of: #"\A[0-9][a-zA-Z0-9._+!-]*\z"#, options: .regularExpression) != nil)
        else { throw Problem("Enter a version such as 2.1.0 or leave it blank.") }
        let target = version.isEmpty ? name : name + "==" + version
        return ["install"] + (self == .update ? ["--upgrade"] : []) + [target]
    }
}

public enum Python {
    private static let probe = #"""
    import sys, sysconfig, os, platform, json
    from importlib import metadata as md
    v = sys.prefix != sys.base_prefix
    marker = os.path.join(sysconfig.get_path("stdlib"), "EXTERNALLY-MANAGED")
    managed = not v and (os.path.isfile(marker) or sys.executable == "/usr/bin/python3" or "/Xcode.app/" in sys.prefix or "/CommandLineTools/" in sys.prefix)
    hint = None
    if os.path.isfile(os.path.join(sys.prefix, "conda-meta", "history")):
        hint = "Conda"
    elif managed and os.path.isfile(marker):
        try:
            with open(marker, encoding="utf-8", errors="replace") as f:
                message = f.read(8192).lower()
            if "managed by uv" in message: hint = "uv"
            elif "brew install" in message: hint = "Homebrew"
        except OSError: pass
    try: pip = md.version("pip")
    except md.PackageNotFoundError: pip = None
    print(json.dumps(dict(version=platform.python_version(), path=sys.argv[1], prefix=sys.prefix, virtual=v, managed=managed, pip=pip, managerHint=hint)))
    """#

    public static func candidates(custom: [String]) -> [String] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        func children(_ root: String) -> [String] {
            ((try? fm.contentsOfDirectory(atPath: root)) ?? []).filter { !$0.hasPrefix(".") }
                .sorted { $0.localizedStandardCompare($1) == .orderedDescending }.map { root + "/" + $0 }
        }
        var paths = custom
        if let active = ProcessInfo.processInfo.environment["VIRTUAL_ENV"] { paths.append(active + "/bin/python") }
        paths += children("/Library/Frameworks/Python.framework/Versions").filter { !$0.hasSuffix("/Current") }.map { $0 + "/bin/python3" }
        for dir in ["/opt/homebrew/bin", "/usr/local/bin"] {
            paths += children(dir).filter { $0.range(of: #"/python3(?:\.\d+)?$"#, options: .regularExpression) != nil }
        }
        for root in [".virtualenvs", ".pyenv/versions", ".local/share/uv/python", ".local/share/pipx/venvs", ".local/pipx/venvs", ".local/share/uv/tools", "Library/Caches/pypoetry/virtualenvs", "miniconda3/envs", "anaconda3/envs"] {
            paths += children(home + "/" + root).map { $0 + "/bin/python" }
        }
        paths += [home + "/miniconda3/bin/python", home + "/anaconda3/bin/python", "/opt/anaconda3/bin/python", "/usr/bin/python3"]
        var seen = Set<String>()
        return paths.filter { path in
            guard fm.isExecutableFile(atPath: path) else { return false }
            let url = URL(fileURLWithPath: path)
            // Different virtual environments can share the same symlink target.
            let parent = url.deletingLastPathComponent().deletingLastPathComponent()
            let venv = fm.fileExists(atPath: parent.appendingPathComponent("pyvenv.cfg").path)
            return seen.insert((venv ? parent : url).resolvingSymlinksInPath().path).inserted
        }
    }

    public static func inspect(_ path: String) async throws -> Interpreter {
        try await decode(path, ["-c", probe, path])
    }

    public static func packages(_ env: Interpreter) async throws -> [Distribution] {
        let result: [Distribution] = try await decode(env.path, ["-c", inventory], timeout: 60)
        return result.sorted { $0.id < $1.id }
    }

    private static let pipFlags = ["-m", "pip", "--disable-pip-version-check", "--no-input", "--no-color"]
    public static func outdated(_ env: Interpreter) async throws -> [Update] {
        guard env.pip != nil else { throw Problem("This interpreter has no pip.") }
        return try await decode(env.path, pipFlags + ["list", "--local", "--outdated", "--format=json", "--retries", "1"], timeout: 300, checkWarnings: true)
    }

    public static func change(_ env: Interpreter, _ operation: Operation, name: String, version: String = "") async throws -> String {
        if let reason = env.restriction { throw Problem(reason) }
        let args = try operation.arguments(name: name, version: version)
        let result = try await run(env.path, pipFlags + args, timeout: 1200)
        return String(decoding: result.0, as: UTF8.self) + result.1
    }

    public static func removeWithDependencies(_ env: Interpreter, root: String, snapshot: [String: Distribution]) async throws -> String {
        if let reason = env.restriction { throw Problem(reason) }
        let ids = DependencyGraph(snapshot).orphans(removing: root)
        guard !ids.isEmpty else { throw Problem("No unused dependencies were found. Refresh and try again.") }
        let fresh = try await inspect(env.path)
        let current = try await packages(fresh)
        guard fresh.prefix == env.prefix, fresh.version == env.version, fresh.restriction == nil,
              current.count == snapshot.count, current.allSatisfy({ snapshot[$0.id] == $0 }) else {
            throw Problem("This environment changed. Review the updated package list before uninstalling.")
        }
        let output = try await change(fresh, .remove, name: root)
        let remaining = try await packages(fresh)
        guard remaining.count == snapshot.count - 1, remaining.allSatisfy({ $0.id != root && $0.sameInstallation(as: snapshot[$0.id]) }) else {
            throw Problem("The package list changed during uninstall. Cleanup stopped before removing any dependencies.\n" + output)
        }
        let result = try await run(fresh.path, pipFlags + ["uninstall", "--yes"] + ids, timeout: 1200)
        let log = output + String(decoding: result.0, as: UTF8.self) + result.1
        let leftover = Set(try await packages(fresh).map(\.id)).intersection(ids)
        guard leftover.isEmpty else {
            throw Problem("Cleanup was incomplete. Still installed: " + leftover.sorted().joined(separator: ", ") + "\n" + log)
        }
        return log
    }

    public static func create(_ base: Interpreter, folder: URL) async throws -> Interpreter {
        guard !FileManager.default.fileExists(atPath: folder.path) else { throw Problem("Choose a new folder name.") }
        _ = try await run(base.path, ["-m", "venv", folder.path], timeout: 120)
        return try await inspect(folder.appendingPathComponent("bin/python").path)
    }

    private static func decode<T: Decodable>(_ path: String, _ args: [String], timeout: Double = 12, checkWarnings: Bool = false) async throws -> T {
        let (data, warnings) = try await run(path, args, timeout: timeout)
        if checkWarnings && !warnings.isEmpty { throw Problem(warnings) }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw Problem("Could not read Python output. " + warnings + "\n" + String(decoding: data.prefix(350), as: UTF8.self)) }
    }

    // Separate files prevent pip's diagnostic output from polluting JSON or blocking on a full pipe.
    private static func run(_ path: String, _ args: [String], timeout: Double) async throws -> (Data, String) {
        try await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try fm.createDirectory(at: temp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? fm.removeItem(at: temp) }
            let output = temp.appendingPathComponent("out"), error = temp.appendingPathComponent("err")
            try Data().write(to: output)
            try Data().write(to: error)
            let out = try FileHandle(forWritingTo: output), err = try FileHandle(forWritingTo: error)
            defer { try? out.close(); try? err.close() }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.currentDirectoryURL = URL(fileURLWithPath: "/")
            p.arguments = ["-B"] + args
            p.standardInput = FileHandle.nullDevice
            p.standardOutput = out
            p.standardError = err
            var vars = ProcessInfo.processInfo.environment
            for key in ["PYTHONPATH", "PYTHONHOME", "PIP_TARGET", "PIP_PREFIX", "PIP_USER", "VIRTUAL_ENV"] { vars.removeValue(forKey: key) }
            vars["PATH"] = URL(fileURLWithPath: path).deletingLastPathComponent().path + ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
            vars["PYTHONIOENCODING"] = "utf-8"
            vars["PIP_NO_CACHE_DIR"] = "1"
            p.environment = vars
            try p.run()
            let deadline = Date().addingTimeInterval(timeout)
            while p.isRunning {
                if Date() > deadline {
                    p.terminate()
                    throw Problem("Python timed out. Check the environment and network, then refresh.")
                }
                try await Task.sleep(for: .milliseconds(40))
            }
            let data = try Data(contentsOf: output)
            let warnings = String(decoding: try Data(contentsOf: error), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard p.terminationStatus == 0 else {
                throw Problem(warnings.isEmpty ? String(decoding: data.suffix(5000), as: UTF8.self) : String(warnings.suffix(5000)))
            }
            return (data, warnings)
        }.value
    }
}
