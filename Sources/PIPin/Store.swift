import SwiftUI
import PipCore

struct Event: Identifiable {
    let id = UUID()
    let date = Date()
    let title, path, output: String
    let failed: Bool
}

enum Panel: Identifiable {
    case details(Item), action(Item, PipCore.Operation), lookup, log(Event)
    var id: String {
        switch self {
        case .details(let i): "details" + i.id
        case .action(let i, let op): op.id + i.id
        case .lookup: "lookup"
        case .log(let event): event.id.uuidString
        }
    }
}

@MainActor @Observable final class Store {
    var section = SectionID.discover
    var query = ""
    var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var panel: Panel?
    var environments: [Interpreter] = []
    var current: Interpreter?
    var graph = DependencyGraph([:])
    var installed: [String: Distribution] { graph.packages }
    var updates: [String: String] = [:]
    var checked: Date?
    var busy: String?
    var notice: String?
    var error: String?
    var events: [Event] = []
    var favorites = Set(UserDefaults.standard.stringArray(forKey: "favorites") ?? [])
    var selectedFilter = 0
    var results: [Item] = []
    var searching = false
    var searchError: String?
    private var custom: [String] {
        get { UserDefaults.standard.stringArray(forKey: "interpreters") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "interpreters") }
    }
    var remoteSearch: Bool { section == .discover && !term.isEmpty }
    var locked: Bool { busy != nil }
    var canChange: Bool { !locked && current != nil && current?.restriction == nil }
    func go(_ page: SectionID) {
        query = ""
        section = page
        selectedFilter = 0
    }

    func favorite(_ item: Item) {
        if favorites.contains(item.id) { favorites.remove(item.id) }
        else { favorites.insert(item.id) }
        UserDefaults.standard.set(Array(favorites), forKey: "favorites")
    }

    func localItems() -> [Item] {
        let list: [Item]
        switch section {
        case .installed, .updates:
            list = installed.values.filter {
                if section == .updates { return updates[$0.id] != nil }
                if selectedFilter == 2 && term.isEmpty { return graph.roots.contains($0.id) }
                if selectedFilter == 1 { return !$0.commands.isEmpty }
                return true
            }.sorted { $0.id < $1.id }.map { Item.named($0.name, summary: $0.summary) }
        case .favorites: list = favorites.sorted().map { Item.named($0) }
        default: list = Item.items(section)
        }
        return list.filter { item in
            term.isEmpty || [item.name, item.id, item.summary, installed[item.id]?.commands.joined(separator: " ") ?? ""].contains { $0.localizedCaseInsensitiveContains(term) }
        }
    }

    func search() async {
        searchError = nil
        results = []
        searching = false
        guard remoteSearch else { return }
        let text = term
        let key = Project.key(text)
        let curated = Item.catalog.filter { $0.id.contains(key) || $0.name.localizedCaseInsensitiveContains(text) || $0.summary.localizedCaseInsensitiveContains(text) }
        results = curated
        guard text.utf8.count >= 2 else { return }
        searching = true
        do {
            try await Task.sleep(for: .milliseconds(260))
            let names = try await SearchIndex.shared.matches(text)
            try Task.checkCancellation()
            guard remoteSearch, term == text else { return }
            var seen = Set<String>()
            let exact = names.first == key ? [Item.named(key)] : []
            results = (exact + curated + names.map { Item.named($0) }).filter { seen.insert($0.id).inserted }
        } catch {
            guard !Task.isCancelled, term == text else { return }
            searchError = error.localizedDescription
        }
        searching = false
    }

    func job(_ title: String, log: Bool = false, _ work: @escaping () async throws -> String) {
        guard !locked else { return }
        busy = title
        notice = nil
        let path = current?.path ?? ""
        Task {
            defer { busy = nil }
            do {
                let output = try await work()
                if log {
                    events.insert(Event(title: title, path: path, output: output, failed: false), at: 0)
                    notice = title + " completed"
                }
            } catch {
                self.error = error.localizedDescription
                events.insert(Event(title: title, path: path, output: error.localizedDescription, failed: true), at: 0)
            }
        }
    }

    func discover() {
        job("Finding Python environments") {
            let preferred = UserDefaults.standard.string(forKey: "active")
            let paths = Python.candidates(custom: self.custom)
            var found: [Interpreter] = []
            await withTaskGroup(of: Interpreter?.self) { group in
                var candidates = paths.makeIterator()
                func next() {
                    if let path = candidates.next() { group.addTask { try? await Python.inspect(path) } }
                }
                for _ in 0..<4 { next() }
                for await env in group {
                    if let env { found.append(env) }
                    next()
                }
            }
            self.environments = paths.compactMap { path in found.first { $0.path == path } }
            guard let env = self.environments.first(where: { $0.path == preferred }) ?? self.environments.first(where: { $0.restriction == nil }) ?? self.environments.first else {
                self.current = nil
                self.graph = DependencyGraph([:])
                self.updates = [:]
                throw Problem("No Python 3.8 or newer found. Choose a Python executable or environment from the menu in the sidebar.")
            }
            try await self.activate(env)
            return ""
        }
    }

    private func activate(_ env: Interpreter) async throws {
        if let index = environments.firstIndex(where: { $0.path == env.path }) { environments[index] = env }
        current = env
        graph = DependencyGraph([:])
        checked = nil
        updates = [:]
        let packages = try await Python.packages(env)
        graph = DependencyGraph(Dictionary(packages.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }))
        UserDefaults.standard.set(env.path, forKey: "active")
    }

    func select(_ env: Interpreter) {
        job("Reading packages") {
            try await self.activate(Python.inspect(env.path))
            return ""
        }
    }

    func checkUpdates() {
        guard let env = current else { return }
        job("Checking for updates") {
            let list = try await Python.outdated(env)
            self.updates = Dictionary(list.map { (Project.key($0.name), $0.latest_version) }, uniquingKeysWith: { first, _ in first })
            self.checked = Date()
            return ""
        }
    }

    func change(_ item: Item, _ operation: PipCore.Operation, version: String, cleanup: Bool = false) {
        guard let env = current, canChange else { return }
        panel = nil
        job(operation.rawValue + " " + item.id, log: true) {
            let output: String
            do {
                if operation == .remove && cleanup {
                    output = try await Python.removeWithDependencies(env, root: item.id, snapshot: self.installed)
                } else {
                    output = try await Python.change(env, operation, name: item.id, version: version)
                }
            }
            catch {
                try? await self.activate(Python.inspect(env.path))
                throw error
            }
            let oldUpdates = self.updates
            let oldPackages = self.installed
            let fresh = try await Python.inspect(env.path)
            try await self.activate(fresh)
            self.updates = oldUpdates.filter { key, _ in self.installed[key]?.version == oldPackages[key]?.version }
            return output
        }
    }

    private func remember(_ env: Interpreter) async throws {
        if !custom.contains(env.path) { custom.append(env.path) }
        if !environments.contains(where: { $0.path == env.path }) { environments.append(env) }
        try await activate(env)
    }

    func choose() {
        let chooser = NSOpenPanel()
        chooser.canChooseDirectories = true
        chooser.showsHiddenFiles = true
        chooser.resolvesAliases = false
        chooser.message = "Choose a trusted Python executable or virtual environment folder. PIP-in will run Python to read its packages."
        chooser.prompt = "Use Python"
        guard chooser.runModal() == .OK, let url = chooser.url else { return }
        let path = url.hasDirectoryPath ? url.appendingPathComponent("bin/python").path : url.path
        job("Opening environment") {
            try await self.remember(Python.inspect(path))
            return ""
        }
    }

    func create() {
        guard let env = current else { return }
        let chooser = NSSavePanel()
        chooser.title = "Create Virtual Environment"
        chooser.prompt = "Create"
        chooser.message = "Choose a new folder for an isolated environment using Python \(env.version)."
        chooser.nameFieldStringValue = "venv"
        guard chooser.runModal() == .OK, let folder = chooser.url else { return }
        job("Create virtual environment", log: true) {
            try await self.remember(Python.create(env, folder: folder))
            return "Created " + folder.path
        }
    }
}
