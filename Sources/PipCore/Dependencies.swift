import Foundation

public struct DependencyGraph {
    public let packages: [String: Distribution]
    public let children: [String: [String]]
    public let parents: [String: [String]]
    public let roots: [String]
    public let complete: Bool

    public init(_ packages: [String: Distribution]) {
        self.packages = packages
        complete = packages.values.allSatisfy(\.complete)
        var down = [String: [String]](), up = [String: [String]]()
        for id in packages.keys.sorted() {
            let dependencies = Set(packages[id]!.requires.map(Project.key)).filter { packages[$0] != nil }.sorted()
            down[id] = dependencies
            for dep in dependencies { up[dep, default: []].append(id) }
        }
        children = down
        parents = up
        var top = packages.keys.filter { up[$0] == nil || packages[$0]!.requested }.sorted()
        var covered = Self.reachable(top, edges: down)
        // A disconnected cycle may have no package with zero incoming edges.
        for id in packages.keys.sorted() where !covered.contains(id) {
            top.append(id)
            covered.formUnion(Self.reachable([id], edges: down))
        }
        roots = top
    }

    private static func reachable(_ start: [String], edges: [String: [String]]) -> Set<String> {
        var pending = start
        var visited = Set<String>()
        while let id = pending.popLast() {
            if visited.insert(id).inserted { pending += edges[id] ?? [] }
        }
        return visited
    }

    public func orphans(removing root: String) -> [String] {
        guard complete, packages[root] != nil, root != "pip" else { return [] }
        let protected: Set<String> = ["pip", "wheel", "setuptools", "distribute", "pipx", "uv", "virtualenv"]
        let descendants = Self.reachable([root], edges: children).subtracting([root])
        let candidates = descendants.filter { id in
            guard let pkg = packages[id] else { return false }
            return pkg.automatic && !pkg.requested && !protected.contains(id) && Project.valid(id)
        }
        // Follow even optional edges from every survivor. They can protect a whole subtree.
        var edges = children
        edges[root] = []
        for (id, pkg) in packages where id != root {
            edges[id, default: []] += pkg.optional.map(Project.key).filter { packages[$0] != nil }
        }
        let survivors = packages.keys.filter { $0 != root && !candidates.contains($0) }
        return candidates.subtracting(Self.reachable(survivors, edges: edges)).sorted()
    }
}

extension Python {
    // Read metadata without importing any of the target applications. A missing parser or
    // unparseable requirement permits inspection but disables bulk removal.
    static let inventory = #"""
    import re, json, os, sys
    from importlib import metadata
    try:
        from pip._vendor.packaging.requirements import Requirement
    except ImportError:
        try: from packaging.requirements import Requirement
        except ImportError: Requirement = None

    def key(name): return re.sub("[-_.]+", "-", name.lower())
    result, requirements, extras = {}, {}, {}
    complete = Requirement is not None
    for d in metadata.distributions():
        m = d.metadata
        name = m.get("Name")
        if not name or not d.version:
            complete = False
            continue
        location = os.path.abspath(str(d.locate_file("")))
        if sys.prefix != sys.base_prefix and not location.startswith(sys.prefix + os.sep): continue
        ident = key(name)
        if ident in result:
            if result[ident]["location"] != location or result[ident]["version"] != d.version: complete = False
            continue
        try: commands = sorted(set(e.name for e in d.entry_points if e.group in ("gui_scripts", "console_scripts")))
        except (ValueError, TypeError, AttributeError): commands = []
        requested, automatic = False, False
        try:
            requested = d.read_text("REQUESTED") is not None
            automatic = (not requested and (d.read_text("INSTALLER") or "").strip() == "pip"
                         and d.read_text("direct_url.json") is None and bool(d.read_text("RECORD")))
        except (OSError, ValueError): complete = False
        result[ident] = dict(name=name, version=d.version, summary=str(m.get("Summary") or ""), location=location,
            commands=commands, requires=set(), optional=set(), requested=requested, automatic=automatic,
            declarations=m.get_all("Requires-Dist", []))
        requirements[ident] = []
        extras[ident] = set()
        for raw in result[ident]["declarations"]:
            try:
                req = Requirement(raw)
                requirements[ident].append(req)
            except Exception:
                complete = False
                match = re.match(r"\s*([a-zA-Z0-9_.-]+)", raw)
                if match and "extra ==" not in raw: result[ident]["requires"].add(key(match.group(1)))

    # Propagate dependency extras such as foo[http] through the installed graph.
    pending = [(ident, "") for ident in result]
    while pending:
        ident, extra = pending.pop()
        for req in requirements[ident]:
            dep = key(req.name)
            try: active = not req.marker or req.marker.evaluate({"extra":extra})
            except Exception:
                complete = False
                continue
            if not active:
                if "extra" in str(req.marker): result[ident]["optional"].add(dep)
                continue
            result[ident]["requires"].add(dep)
            if dep in result:
                for feature in req.extras - extras[dep]:
                    extras[dep].add(feature)
                    pending.append((dep, feature))
    # Without any REQUESTED markers this may be a legacy install with unknown ownership.
    complete = complete and any(pkg["requested"] for pkg in result.values())
    for pkg in result.values():
        pkg["complete"] = complete
        pkg["optional"] = sorted(pkg["optional"] - pkg["requires"])
        pkg["requires"] = sorted(pkg["requires"])
    print(json.dumps(list(result.values())))
    """#
}
