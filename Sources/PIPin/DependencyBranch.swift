import SwiftUI
import PipCore

struct DependencyBranch: View {
    @Environment(Store.self) private var model
    @State private var expanded = false
    let item: Item
    let path: [String]

    var body: some View {
        let children = model.graph.children[item.id] ?? []
        let parents = model.graph.parents[item.id] ?? []
        let loop = path.contains(item.id)
        let dist = model.installed[item.id]
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                if !children.isEmpty && !loop {
                    Button { expanded.toggle() } label: {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.caption.bold())
                            .frame(width: 22, height: 26).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel((expanded ? "Collapse " : "Expand ") + item.name)
                } else {
                    Image(systemName: loop ? "arrow.uturn.left" : "circle.fill")
                        .font(.system(size: loop ? 11 : 5)).foregroundStyle(.tertiary).frame(width: 22)
                }
                Button { model.panel = .details(item) } label: {
                    HStack(spacing: 10) {
                        Logo(item: item, size: path.isEmpty ? 28 : 22)
                        Text(item.name).fontWeight(.medium).lineLimit(1)
                        Text(dist?.version ?? "").foregroundStyle(.secondary).lineLimit(1)
                        Spacer(minLength: 2)
                        if loop {
                            Text("Cycle").foregroundStyle(.secondary)
                        } else {
                            if dist?.requested == true { Text("Direct").foregroundStyle(.tint) }
                            if parents.count > 1 {
                                Text("Shared by \(parents.count)").help(parents.joined(separator: ", "))
                            }
                            if !children.isEmpty {
                                Label(String(children.count), systemImage: "point.3.connected.trianglepath.dotted")
                                    .help("Immediate dependencies").foregroundStyle(.secondary)
                            }
                        }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                if path.isEmpty { QuickAction(item: item) }
            }
            .padding(.leading, CGFloat(min(12, path.count)) * 21)
            .frame(height: path.isEmpty ? 52 : 40)
            Divider()
            if expanded && !loop {
                ForEach(children, id: \.self) { id in
                    if let package = model.installed[id] {
                        AnyView(DependencyBranch(item: .named(package.name, summary: package.summary), path: path + [item.id]))
                    }
                }
            }
        }
    }
}
