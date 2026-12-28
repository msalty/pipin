import Foundation

public struct Details: Decodable {
    public let name, version: String
    public let summary, requires_python, license_expression, license, author: String?
    public let requires_dist: [String]?
}

public enum PyPI {
    private struct Response: Decodable { let info: Details }
    public static func details(_ name: String) async throws -> Details {
        guard Project.valid(name) else { throw Problem("Enter a PyPI package name.") }
        let url = URL(string: "https://pypi.org/pypi/\(Project.key(name))/json")!
        let data = try await get(url)
        let info = try JSONDecoder().decode(Response.self, from: data).info
        guard Project.key(info.name) == Project.key(name) else { throw Problem("The returned project name did not match.") }
        return info
    }

    static func get(_ url: URL, index: Bool = false) async throws -> Data {
        var req = URLRequest(url: url, timeoutInterval: index ? 90 : 15)
        req.setValue("PIP-in/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        req.setValue(index ? "application/vnd.pypi.simple.v1+json" : "application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 404 { throw Problem("No project with this name was found on PyPI.") }
        guard status == 200 else { throw Problem("PyPI could not complete the request (HTTP \(status ?? 0)).") }
        return data
    }
}

public actor SearchIndex {
    public static let shared = SearchIndex()
    private var names: [String] = []
    private var loading: Task<[String], Error>?
    private struct Index: Decodable {
        struct Entry: Decodable { let name: String }
        let projects: [Entry]
    }

    private static func load() async throws -> [String] {
        let fm = FileManager.default
        let folder = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("PIP-in")
        let url = folder.appendingPathComponent("names.txt")
        let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        func cached() -> [String]? {
            (try? String(contentsOf: url, encoding: .utf8))?.split(separator: "\n").map(String.init)
        }
        if let date, date.timeIntervalSinceNow > -86400, let list = cached(), !list.isEmpty { return list }
        do {
            let data = try await PyPI.get(URL(string: "https://pypi.org/simple/")!, index: true)
            let projects = try JSONDecoder().decode(Index.self, from: data).projects
            let list = projects.map { normalize($0.name) }
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try? list.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            return list
        } catch {
            if let list = cached(), !list.isEmpty { return list }
            throw error
        }
    }

    // Avoid a regular expression for every entry in the project directory.
    static func normalize(_ name: String) -> String {
        var bytes = [UInt8]()
        bytes.reserveCapacity(name.utf8.count)
        for c in name.utf8 {
            switch c {
            case 65...90: bytes.append(c + 32)
            case 45, 46, 95: if bytes.last != 45 { bytes.append(45) }
            default: bytes.append(c)
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    private func prepare() async throws {
        if names.isEmpty {
            if loading == nil { loading = Task.detached { try await Self.load() } }
            defer { loading = nil }
            names = try await loading!.value
        }
        try Task.checkCancellation()
    }

    public func matches(_ query: String, limit: Int = 100) async throws -> [String] {
        try await prepare()
        return try Self.rank(names, query: query, limit: limit)
    }

    private var sorted = false
    private var lastFilter: String?
    private var filtered: [String] = []

    public func browse(letter: String, query: String, page: Int, size: Int) async throws -> (names: [String], count: Int) {
        try await prepare()
        if !sorted {
            names.sort()
            sorted = true
        }
        let term = Project.key(query)
        let filter = letter + "|" + term
        if lastFilter != filter {
            var result: [String] = []
            let bytes = Array(term.utf8)
            let first = letter.lowercased().utf8.first
            for (i, name) in names.enumerated() {
                if i % 8192 == 0 { try Task.checkCancellation() }
                if let first, first != 35 && name.utf8.first != first { continue }
                if first == 35 && (name.utf8.first ?? 0) > 57 { continue }
                if bytes.isEmpty || name.utf8.contains(bytes) { result.append(name) }
            }
            if let index = result.firstIndex(of: term), index > 0 {
                result.remove(at: index)
                result.insert(term, at: 0)
            }
            filtered = result
            lastFilter = filter
        }
        return (Array(filtered.dropFirst(page * size).prefix(size)), filtered.count)
    }

    static func rank(_ names: [String], query: String, limit: Int) throws -> [String] {
        let term = Project.key(query)
        let needle = Array(term.utf8)
        guard !needle.isEmpty else { return [] }
        var prefix = [String](), other = [String]()
        for (i, name) in names.enumerated() {
            if i % 8192 == 0 { try Task.checkCancellation() }
            let bytes = name.utf8
            if bytes.starts(with: needle) { prefix.append(name) }
            else if other.count < limit && bytes.contains(needle) { other.append(name) }
        }
        prefix.sort { $0.utf8.count == $1.utf8.count ? $0 < $1 : $0.utf8.count < $1.utf8.count }
        return Array((prefix + other).prefix(limit))
    }
}
