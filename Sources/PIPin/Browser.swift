import SwiftUI
import PipCore

struct Browser: View {
    @Environment(Store.self) private var model
    @State private var picks = Array(Item.additional.shuffled().prefix(6))
    var body: some View {
        VStack(spacing: 0) {
            switch model.section {
            case .discover:
                if model.remoteSearch {
                    search
                } else {
                    scrolling {
                        Feature()
                        heading(.popular)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 14) {
                            ForEach(Item.items(.popular).prefix(6)) { item in Card(item: item) }
                        }
                        HStack {
                            Text("More to explore").font(.system(size: 19, weight: .bold))
                            Spacer()
                            Button { picks = Array(Item.additional.shuffled().prefix(6)) } label: {
                                Label("Shuffle", systemImage: "shuffle")
                            }.buttonStyle(.plain).foregroundStyle(.tint)
                        }.padding(.top, 24).padding(.bottom, 12)
                        ForEach(picks) { item in
                            PackageRow(item: item)
                            Divider()
                        }
                        ForEach(SectionID.categories) { category in
                            heading(category)
                            rows(Array(Item.items(category).filter { !Item.catalog.prefix(6).contains($0) }.prefix(5)))
                        }
                    }
                }
            case .directory: DirectoryView()
            case .activity:
                if model.events.isEmpty {
                    ContentUnavailableView("No activity yet", systemImage: "clock.arrow.circlepath", description: Text("Package changes and errors from this session will appear here."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    scrolling { activity }
                }
            default: local
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // Empty states get the full remaining pane. Only populated lists need a scroll view.
    private func scrolling<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, content: content)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 28).padding(.bottom, 28)
        }
        .id(model.section.rawValue + "|" + model.query)
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity,maxHeight: .infinity)
    }

    func heading(_ page: SectionID) -> some View {
        HStack {
            Text(page.rawValue).font(.system(size: 19,weight: .bold))
            Spacer()
            Button { model.go(page) } label: {
                HStack(spacing: 4) {
                    Text("See all \(Item.items(page).count)").font(.system(size: 13, weight: .medium))
                    Image(systemName: "chevron.right").font(.caption.bold())
                }
            }.buttonStyle(.plain).foregroundStyle(.tint)
        }.padding(.top, 24).padding(.bottom, 14)
    }

    @ViewBuilder var search: some View {
        HStack {
            Text("Search results").font(.title3.bold())
            Spacer()
            if model.searching {
                Text("Searching PyPI…").foregroundStyle(.secondary)
                ProgressView().controlSize(.small)
            }
        }.padding(.vertical, 10).padding(.horizontal, 28)
        if model.results.isEmpty {
            if model.searching {
                Spacer()
            } else {
                ContentUnavailableView {
                    Label(model.searchError != nil ? "PyPI search unavailable" : model.term.count < 2 ? "Keep typing" : "No matching packages", systemImage: "magnifyingglass")
                } description: {
                    Text(model.searchError ?? (model.term.count < 2 ? "Type at least two characters to search the PyPI index." : "Check the package name or try a shorter search."))
                } actions: {
                    directLookup
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            scrolling {
                if let error = model.searchError {
                    Text("PyPI search unavailable. " + error).foregroundStyle(.secondary)
                }
                rows(model.results)
                Button("Browse all results on PyPI") { model.section = .directory }
                    .buttonStyle(.link).padding(.top, 14)
                directLookup
            }
        }
    }

    @ViewBuilder var directLookup: some View {
        if Project.valid(model.term) && !model.results.contains(where: { $0.id == Project.key(model.term) }) {
            Button("Look up “\(model.term)” directly on PyPI") { model.panel = .details(.named(model.term)) }
                .buttonStyle(.link).padding(.vertical)
        }
    }

    @ViewBuilder var local: some View {
        @Bindable var model = model
        let items = model.localItems()
        HStack {
            if model.section == .installed {
                Picker("", selection: $model.selectedFilter) {
                    Text("All packages").tag(0)
                    Text("Apps & commands").tag(1)
                    Text("Dependency trees").tag(2)
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
                Spacer()
                if model.selectedFilter == 2 && model.term.isEmpty {
                    Text("\(items.count) top level · \(model.installed.count) total").foregroundStyle(.secondary)
                } else {
                    Text("\(items.count) \(items.count == 1 ? "package" : "packages")").foregroundStyle(.secondary)
                }
            } else if model.section == .updates {
                if let date = model.checked { Text("Last checked " + date.formatted(date: .omitted, time: .shortened)).foregroundStyle(.secondary) }
                Spacer()
                Button("Check for Updates") { model.checkUpdates() }.buttonStyle(Pill(filled: true)).disabled(model.locked || model.current?.pip == nil)
            }
        }.padding(.horizontal, 28).padding(.bottom, model.section == .installed || model.section == .updates ? 8 : 0)
        if items.isEmpty {
            if !model.term.isEmpty {
                ContentUnavailableView {
                    Label("No matches here", systemImage: "magnifyingglass")
                } actions: {
                    Button("Search PyPI") { model.section = .discover }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.section == .updates {
                ContentUnavailableView(model.checked == nil ? "Check for package updates" : "Packages are up to date",
                    systemImage: "arrow.triangle.2.circlepath", description: Text(model.checked == nil ? "Check the selected Python environment for compatible releases." : "No updates were found in this environment."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.section == .favorites {
                ContentUnavailableView("No favorites yet", systemImage: "star", description: Text("Click the star on a package to save it here."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("No packages found", systemImage: "shippingbox", description: Text("Try another environment or filter."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            scrolling {
                if model.section == .installed && model.selectedFilter == 2 {
                    Text(model.term.isEmpty ? "Expand a package to see its installed dependencies. Direct installs also appear at the top level." : "Showing matches with their installed dependencies.")
                        .foregroundStyle(.secondary).padding(.vertical, 10)
                    if !model.graph.complete {
                        Label("Some dependency metadata is incomplete. Cleanup is unavailable.", systemImage: "exclamationmark.triangle").padding(.vertical, 8)
                    }
                    ForEach(items) { item in DependencyBranch(item: item, path: []) }
                } else {
                    rows(items)
                }
            }.id(model.selectedFilter)
        }
    }

    @ViewBuilder var activity: some View {
        ForEach(model.events) { event in
            Button { model.panel = .log(event) } label: {
                HStack(spacing: 12) {
                    Image(systemName: event.failed ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                        .font(.title2).foregroundStyle(event.failed ? .red : .green)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title).font(.headline)
                        Text(event.path).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer()
                    Text(event.date, style: .time).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }.padding(.vertical, 14).contentShape(Rectangle())
            }.buttonStyle(.plain)
            Divider()
        }
    }

    func rows(_ items: [Item]) -> some View {
        ForEach(items) { item in
            PackageRow(item: item)
            Divider()
        }
    }
}

struct Feature: View {
    @Environment(Store.self) private var model
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        ZStack(alignment: .leading) {
            LinearGradient(colors: dark ? [Color(red: 0.19, green: 0.15, blue: 0.33), Color(red: 0.33, green: 0.26, blue: 0.56)] :
                            [Color(red: 0.95, green: 0.94, blue: 1), Color(red: 0.88, green: 0.85, blue: 1), Color(red: 0.79, green: 0.77, blue: 1)], startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack(spacing: 0) {
                Spacer(minLength: 285)
                Asset("Feature").frame(maxWidth: 408, maxHeight: 192)
            }.padding(.trailing, 8)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles").font(.system(size: 13, weight: .bold))
                    Text("FEATURED COLLECTION").font(.system(size: 10.5, weight: .bold)).tracking(1.1)
                }.foregroundStyle(dark ? Color(red: 0.8,green: 0.74,blue: 1) : .purpleInk)
                Text("Python essentials").font(.system(size: 30, weight: .bold)).padding(.top, 7)
                Text("A toolkit for everyday Python projects.").font(.system(size: 14)).foregroundStyle(.primary.opacity(0.68)).padding(.top, 5)
                HStack(spacing: 10) {
                    Button { model.go(.essentials) } label: {
                        HStack(spacing: 7) { Text("View collection"); Image(systemName: "arrow.right") }
                    }.buttonStyle(Pill(filled: true))
                    Button { model.go(.directory) } label: {
                        Label("Browse all PyPI", systemImage: "books.vertical")
                    }.buttonStyle(Pill())
                }.padding(.top, 18)
            }.padding(.leading, 27)
        }.frame(height: 182).clipShape(.rect(cornerRadius: 17))
    }
}

struct Logo: View {
    let item: Item
    var size: CGFloat = 37
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        if let logo = item.logo {
            Asset("Logos/" + logo).padding(scheme == .dark ? 4 : 0).frame(width: size,height: size)
                .background(scheme == .dark ? .white : .clear, in: .rect(cornerRadius: 9))
        } else {
            let palette: [Color] = [.purpleInk,.orange,.teal,.blue,.indigo,.pink]
            let color = palette[item.id.utf8.reduce(0) { $0 + Int($1) } % palette.count]
            Image(systemName: item.category?.symbol ?? "shippingbox").font(.system(size: size * 0.49, weight: .medium))
                .foregroundStyle(color).frame(width: size,height: size).background(color.opacity(0.11), in: .rect(cornerRadius: size / 4))
        }
    }
}

struct Star: View {
    @Environment(Store.self) private var model
    let item: Item
    var body: some View {
        let saved = model.favorites.contains(item.id)
        Button { model.favorite(item) } label: {
            Image(systemName: saved ? "star.fill" : "star").font(.system(size: 14,weight: .medium))
                .foregroundStyle(saved ? Color.orange : Color.secondary.opacity(0.7)).frame(width: 24, height: 25)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(saved ? "Remove from Favorites" : "Add to Favorites")
            .accessibilityLabel(saved ? "Remove \(item.name) from Favorites" : "Add \(item.name) to Favorites")
    }
}

struct QuickAction: View {
    @Environment(Store.self) private var model
    let item: Item
    var body: some View {
        if model.installed[item.id] != nil && model.updates[item.id] == nil {
            if model.section == .installed && item.id != "pip" {
                Button("Uninstall") { model.panel = .action(item, .remove) }.buttonStyle(Pill()).disabled(!model.canChange)
            } else {
                Button { model.panel = .details(item) } label: { Label("Installed",systemImage: "checkmark") }
                    .buttonStyle(.plain).font(.callout.weight(.medium)).foregroundStyle(.secondary)
            }
        } else {
            let update = model.installed[item.id] != nil
            Button(update ? "Update" : "Install") {
                model.panel = .action(item, update ? .update : .install)
            }.buttonStyle(Pill()).disabled(!model.canChange || !Project.valid(item.id))
        }
    }
}

struct Card: View {
    @Environment(Store.self) private var model
    @State private var hover = false
    let item: Item
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Logo(item: item, size: 36)
                Text(item.name).font(.system(size: 16,weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                Star(item: item)
            }
            Text(item.summary).font(.system(size: 13)).foregroundStyle(.secondary).lineSpacing(2)
                .lineLimit(2, reservesSpace: true).padding(.top, 11)
            Spacer(minLength: 7)
            HStack {
                if let category = item.category {
                    Text(category.rawValue).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 1)
                QuickAction(item: item)
            }
        }
        .padding(16).frame(height: 154)
        .background(Color(nsColor: .controlBackgroundColor),in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(hover ? Color.purpleInk.opacity(0.45) : Color.stroke))
        .shadow(color: Color.black.opacity(0.035),radius: 4,y: 2)
        .contentShape(Rectangle())
        .onHover { hover = $0 }.onTapGesture { model.panel = .details(item) }
        .accessibilityAction(named: "Show details") { model.panel = .details(item) }
    }
}

struct PackageRow: View {
    @Environment(Store.self) private var model
    let item: Item
    var body: some View {
        let dist = model.installed[item.id]
        HStack(spacing: 15) {
            Button { model.panel = .details(item) } label: {
                HStack(spacing: 13) {
                    Logo(item: item, size: 34)
                    VStack(alignment: .leading,spacing: 4) {
                        HStack {
                            Text(item.name).font(.system(size: 15,weight: .semibold)).lineLimit(1)
                            if let dist {
                                Text(dist.version).foregroundStyle(.secondary)
                                if let update = model.updates[item.id] { Text("→ " + update).foregroundStyle(.tint) }
                            }
                        }
                        let commands = dist?.commands.joined(separator: ", ") ?? ""
                        let subtitle = model.section == .installed && !commands.isEmpty ? commands : item.summary
                        Text(subtitle.isEmpty ? "View package details on PyPI" : subtitle)
                            .lineLimit(1).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Star(item: item)
            QuickAction(item: item)
        }.frame(height: 68)
    }
}
