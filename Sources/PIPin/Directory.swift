import SwiftUI
import PipCore

struct DirectoryView: View {
    @Environment(Store.self) private var model
    @State private var letter = ""
    @State private var page = 0
    @State private var items: [Item] = []
    @State private var count = 0
    @State private var busy = true
    @State private var problem: String?
    @State private var retry = 0
    private let size = 50
    private var last: Int { max(0, (count - 1) / size) }
    private var request: String { "\(letter)|\(page)|\(retry)|\(model.term)" }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                ForEach([""] + "#ABCDEFGHIJKLMNOPQRSTUVWXYZ".map(String.init), id: \.self) { key in
                    Button {
                        letter = key
                        page = 0
                    } label: {
                        Text(key.isEmpty ? "All" : key).font(.system(size: 12, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 26)
                            .foregroundStyle(letter == key ? Color.white : Color.primary)
                            .background(letter == key ? Color.purpleInk : .clear, in: .rect(cornerRadius: 6))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.padding(4).background(.primary.opacity(0.045), in: .rect(cornerRadius: 9))
            if let problem {
                ContentUnavailableView {
                    Label("PyPI index unavailable", systemImage: "wifi.exclamationmark")
                } description: { Text(problem) } actions: { Button("Retry") { retry += 1 } }
                    .frame(maxHeight: .infinity)
            } else if busy {
                ProgressView("Reading the PyPI index…").frame(maxHeight: .infinity)
            } else if items.isEmpty {
                ContentUnavailableView("No matches", systemImage: "magnifyingglass", description: Text("Try a different initial or a shorter search."))
                    .frame(maxHeight: .infinity)
            } else {
                HStack {
                    Text("\((page * size + 1).formatted())–\(min((page + 1) * size, count).formatted()) of \(count.formatted()) projects")
                        .foregroundStyle(.secondary).monospacedDigit()
                    Spacer()
                    Button { page = 0 } label: { Image(systemName: "backward.end") }.help("First page").disabled(page == 0)
                    Button { page -= 1 } label: { Image(systemName: "chevron.left") }.help("Previous page").disabled(page == 0)
                    Text("Page \(page + 1) of \(last + 1)").monospacedDigit()
                    Button { page += 1 } label: { Image(systemName: "chevron.right") }.help("Next page").disabled(page == last)
                    Button { page = last } label: { Image(systemName: "forward.end") }.help("Last page").disabled(page == last)
                }
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in
                            PackageRow(item: item)
                            Divider()
                        }
                    }
                }.id(request)
            }
        }.padding(.horizontal, 28)
        .onChange(of: model.term) { _, _ in page = 0 }
        .task(id: request) {
            busy = true
            problem = nil
            do {
                if !model.term.isEmpty { try await Task.sleep(for: .milliseconds(230)) }
                let data = try await SearchIndex.shared.browse(letter: letter, query: model.term, page: page, size: size)
                try Task.checkCancellation()
                items = data.names.map { Item.named($0) }
                count = data.count
            } catch {
                if Task.isCancelled { return }
                problem = error.localizedDescription
            }
            busy = false
        }
    }
}
