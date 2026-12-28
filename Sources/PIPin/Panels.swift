import SwiftUI
import PipCore

struct PanelView: View {
    @Environment(Store.self) private var model
    @State private var mode: Panel
    @State private var input = ""
    @State private var version = ""
    @State private var cleanup = false
    @State private var info: Details?
    @State private var problem: String?
    init(panel: Panel) { _mode = State(initialValue: panel) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch mode {
            case .lookup: lookup
            case .details(let item): details(item)
            case .action(let item, let op): confirmation(item, op)
            case .log(let event):
                Text(event.title).font(.title2.bold())
                Text(event.path).foregroundStyle(.secondary).textSelection(.enabled)
                ScrollView {
                    Text(event.output).font(.system(.callout,design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity,alignment: .leading)
                }.frame(height: 300)
                HStack { Spacer(); close("Done") }
            }
        }.padding(24).frame(width: 520)
    }
    func close(_ label: String) -> some View {
        Button(label) { model.panel = nil }.keyboardShortcut(.cancelAction)
    }

    var lookup: some View {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading,spacing: 16) {
            Text("Install by name").font(.title2.bold())
            Text("Enter the project name as it appears on PyPI. You can choose a version before installing.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Package name, e.g. requests",text: $input).textFieldStyle(.roundedBorder).controlSize(.large)
            HStack {
                Spacer()
                close("Cancel")
                Button("Look Up") { mode = .details(Item.named(name)) }
                    .keyboardShortcut(.defaultAction).disabled(!Project.valid(name))
            }
        }
    }

    func header(_ item: Item) -> some View {
        HStack(spacing: 14) {
            Logo(item: item, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(.title.bold()).lineLimit(2).textSelection(.enabled)
                Text(item.id).font(.system(.body,design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Spacer()
            Star(item: item)
        }
    }

    func field(_ label: String, _ value: String?) -> some View {
        Group {
            if let value, !value.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(label).foregroundStyle(.secondary).frame(width: 102,alignment: .leading)
                    Text(value).textSelection(.enabled).fixedSize(horizontal: false,vertical: true)
                }
            }
        }
    }

    private func dependents(_ item: Item) -> String {
        (model.graph.parents[item.id] ?? []).joined(separator: ", ")
    }

    @ViewBuilder func details(_ item: Item) -> some View {
        let dist = model.installed[item.id]
        header(item)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(info?.summary ?? dist?.summary ?? item.summary).fixedSize(horizontal: false,vertical: true).textSelection(.enabled)
                if let dist {
                    field("Installed", dist.version)
                    field("Update", model.updates[item.id])
                    field("Location", dist.location)
                    field("Commands", dist.commands.joined(separator: ", "))
                    if model.graph.children[item.id]?.isEmpty == false {
                        Button("View dependency tree") {
                            model.panel = nil
                            model.go(.installed)
                            model.selectedFilter = 2
                            model.query = item.id
                        }.buttonStyle(.link)
                    }
                    field("Dependencies", dist.requires.joined(separator: ", "))
                    field("Required by", dependents(item))
                } else if let info {
                    field("Latest on PyPI", info.version)
                    field("Python", info.requires_python)
                    field("Author", info.author)
                    field("License", info.license_expression ?? info.license.map { String($0.prefix(100)) })
                    field("Requirements", info.requires_dist?.filter { !$0.contains("extra ==") }.joined(separator: "\n"))
                } else if let problem {
                    Text(problem).foregroundStyle(.secondary)
                } else {
                    HStack { ProgressView().controlSize(.small); Text("Reading PyPI metadata…") }
                }
                if let reason = model.current?.restriction { Text(reason).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity,alignment: .leading)
        }.frame(height: 230)
            .task(id: item.id) {
                guard dist == nil else { return }
                do { info = try await PyPI.details(item.id) }
                catch { problem = error.localizedDescription }
            }
        Divider()
        HStack {
            if Project.valid(item.id), let url = URL(string: "https://pypi.org/project/\(item.id)/") {
                Link(destination: url) { Label("PyPI",systemImage: "arrow.up.right.square") }
            }
            Spacer()
            close("Done")
            if dist != nil {
                if item.id != "pip" {
                    Button("Uninstall…",role: .destructive) { mode = .action(item, .remove) }.disabled(!model.canChange)
                }
                Button("Update…") { mode = .action(item, .update) }.disabled(!model.canChange)
            } else {
                Button("Install…") { mode = .action(item, .install) }.disabled(!model.canChange || !Project.valid(item.id))
            }
        }
    }

    @ViewBuilder func confirmation(_ item: Item, _ op: PipCore.Operation) -> some View {
        let pin = version.trimmingCharacters(in: .whitespacesAndNewlines)
        let args = try? op.arguments(name: item.id, version: pin)
        let unused = op == .remove ? model.graph.orphans(removing: item.id) : []
        let removingExtras = cleanup && !unused.isEmpty
        Text(op.rawValue + " " + item.id + "?").font(.title2.bold()).lineLimit(3)
        VStack(alignment: .leading, spacing: 9) {
            field("Environment", model.current?.label)
            field("Interpreter", model.current?.path)
            field("Installed",model.installed[item.id]?.version)
            if op != .remove {
                HStack {
                    Text("Version").foregroundStyle(.secondary).frame(width: 102,alignment: .leading)
                    TextField("Latest compatible release", text: $version).textFieldStyle(.roundedBorder)
                }
            }
        }
        if op == .remove {
            let parents = dependents(item)
            if !parents.isEmpty {
                Label("Removing this package may break " + String(parents.prefix(170)) + ".", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if unused.isEmpty {
                Text(model.graph.complete ? "No unused dependencies were identified. Only this package and its commands will be removed." :
                        "Incomplete dependency metadata. Only this package and its commands will be removed.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Also remove unused dependencies (\(unused.count))", isOn: $cleanup).fontWeight(.semibold)
                    Text("Shared and directly installed packages are kept. Check the list for packages you use in your own scripts.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(unused, id: \.self) { id in
                                HStack {
                                    Text(id)
                                    Spacer()
                                    Text(model.installed[id]?.version ?? "").foregroundStyle(.secondary)
                                }
                            }
                        }.padding(10)
                    }.frame(height: min(136, CGFloat(unused.count * 23 + 20)))
                        .background(.primary.opacity(0.04), in: .rect(cornerRadius: 8))
                }
            }
        } else {
            Text("Only install packages you trust. pip may run build code and change dependencies in this environment.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false,vertical: true)
        }
        Text(removingExtras ? "Uninstall " + item.id + ", then remove the \(unused.count) listed dependencies." :
                (args.map { "python -m pip " + $0.joined(separator: " ") } ?? "Check the package name and version."))
            .font(.system(.callout, design: .monospaced)).textSelection(.enabled)
            .frame(maxWidth: .infinity,alignment: .leading).padding(12)
            .background(.primary.opacity(0.05),in: .rect(cornerRadius: 8))
        HStack {
            Spacer()
            close("Cancel")
            Button(removingExtras ? "Uninstall \(unused.count + 1) Packages" : op.rawValue, role: op == .remove ? .destructive : nil) {
                model.change(item, op, version: pin, cleanup: removingExtras)
            }
                .buttonStyle(.borderedProminent).tint(op == .remove ? .red : .purpleInk)
                .disabled(!model.canChange || args == nil)
        }
    }
}
