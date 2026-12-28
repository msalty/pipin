import SwiftUI
import PipCore

extension Color {
    static let purpleInk = Color(red: 0.41, green: 0.28, blue: 0.91)
    static let stroke = Color.primary.opacity(0.11)
}

struct Asset: View {
    let name: String
    init(_ name: String) { self.name = name }
    var body: some View {
        let path = Bundle.main.resourceURL!.appendingPathComponent(name + ".png")
        let local = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Assets/" + name + ".png")
        if let image = NSImage(contentsOf: path) ?? NSImage(contentsOf: local) {
            Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
        }
    }
}

struct Pill: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    var filled = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12, weight: .semibold))
            .foregroundStyle(filled ? Color.white : (scheme == .dark ? Color(red: 0.74, green: 0.68, blue: 1) : .purpleInk))
            .padding(.horizontal, 14).frame(height: filled ? 32 : 26)
            .background(filled ? Color.purpleInk : Color.purpleInk.opacity(scheme == .dark ? 0.26 : 0.10), in: Capsule())
            .opacity(!enabled ? 0.48 : configuration.isPressed ? 0.7 : 1)
    }
}

struct IconButton: View {
    let symbol, title: String
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                .frame(width: 30, height: 30).background(.primary.opacity(hover ? 0.08 : 0), in: .rect(cornerRadius: 8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(title).accessibilityLabel(title).onHover { hover = $0 }
    }
}

@main struct PipApp: App {
    @State private var store = Store()
    @State private var focus = false
    var body: some Scene {
        Window("PIP-in", id: "main") {
            Root(focus: $focus)
                .environment(store)
                .tint(.purpleInk)
                .frame(minWidth: 940, minHeight: 650)
                .task { if store.current == nil { store.discover() } }
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
        .defaultSize(width: 1120, height: 792)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Find Packages…") { focus.toggle() }.keyboardShortcut("f")
                Button("Find on PyPI…") { store.go(.discover); focus.toggle() }.keyboardShortcut("f", modifiers: [.command,.shift])
                Button("Install by Name…") { store.panel = .lookup }.keyboardShortcut("i")
                Divider()
                Button("Refresh Environments") { store.discover() }.keyboardShortcut("r").disabled(store.locked)
                Button("Check for Updates") { store.go(.updates); store.checkUpdates() }
                    .keyboardShortcut("u").disabled(store.locked || store.current?.pip == nil)
            }
        }
    }
}

struct Root: View {
    @Environment(Store.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Binding var focus: Bool
    @FocusState private var editing: Bool
    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            Sidebar().frame(width: 218)
                .background(.ultraThinMaterial)
            Divider()
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    if [.popular,.essentials,.directory].contains(model.section) {
                        IconButton(symbol: "chevron.left", title: "Back to Discover") { model.go(.discover) }
                    }
                    Text(model.section.rawValue).font(.system(size: 25, weight: .bold)).lineLimit(1).minimumScaleFactor(0.75)
                    Spacer()
                    if model.section != .activity {
                        HStack(spacing: 7) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            TextField([.discover,.directory].contains(model.section) ? "Search PyPI packages" : "Search \(model.section.rawValue.lowercased())", text: $model.query)
                                .textFieldStyle(.plain).focused($editing).onExitCommand { model.query = ""; editing = false }
                            if model.query.isEmpty {
                                Text("⌘ F").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                            } else {
                                Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 10).frame(width: 264, height: 33)
                        .background(.primary.opacity(0.048), in: .rect(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(editing ? Color.purpleInk.opacity(0.65) : Color.primary.opacity(0.08), lineWidth: editing ? 2 : 1))
                    }
                    IconButton(symbol: "arrow.clockwise", title: "Refresh environments and packages (⌘R)") { model.discover() }
                        .disabled(model.locked)
                    Button { model.panel = .lookup } label: {
                        Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 31,height: 31).background(Color.purpleInk, in: Circle())
                    }.buttonStyle(.plain).help("Install by name (⌘I)").accessibilityLabel("Install by name")
                }
                .padding(.horizontal, 28).frame(height: 76)
                .background(WindowDragArea())
                if let reason = model.current?.restriction {
                    HStack {
                        Image(systemName: "lock")
                        Text(reason).font(.callout)
                        Spacer()
                        Button("Create Environment…") { model.create() }.disabled(model.locked)
                    }.padding(.horizontal, 28).padding(.bottom, 14)
                }
                Browser()
                if model.busy != nil || model.notice != nil {
                    Divider()
                    HStack {
                        if let busy = model.busy {
                            ProgressView().controlSize(.small)
                            Text(busy + "…")
                            Spacer()
                        } else if let notice = model.notice {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            Text(notice)
                            Spacer()
                            Button("View Activity") { model.go(.activity); model.notice = nil }.buttonStyle(.link)
                            IconButton(symbol: "xmark", title: "Dismiss") { model.notice = nil }
                        }
                    }.padding(.horizontal, 24).frame(height: 43)
                }
            }
            .background(scheme == .light ? Color.white : Color(nsColor: .windowBackgroundColor))
        }
        .ignoresSafeArea()
        .onChange(of: focus) { editing = true }
        .onChange(of: model.section) { _ , page in editing = page == .activity ? false : editing }
        .task(id: model.section.rawValue + "|" + model.query) { await model.search() }
        .sheet(item: $model.panel) { panel in
            PanelView(panel: panel).environment(model).tint(.purpleInk)
        }
        .alert("PIP-in couldn’t finish", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("View Activity") { model.go(.activity) }
            Button("OK", role: .cancel) { }
        } message: { Text(String((model.error ?? "").suffix(650))) }
    }
}

struct WindowDragArea: NSViewRepresentable {
    class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct Sidebar: View {
    @Environment(Store.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var hover: SectionID?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Asset("Mark").frame(width: 35, height: 35).shadow(color: .purpleInk.opacity(0.16),radius: 3,y: 2)
                Text("PIP-in").font(.system(size: 22, weight: .bold, design: .rounded))
            }.padding(.leading, 10).padding(.top, 42).padding(.bottom, 22)
                .frame(maxWidth: .infinity, alignment: .leading).background(WindowDragArea())
            group("Library", SectionID.library)
            Spacer().frame(height: 21)
            group("Categories", SectionID.categories)
            Spacer(minLength: 8)
            Divider().padding(.horizontal, 6)
            Menu {
                ForEach(model.environments) { env in
                    Button {
                        model.select(env)
                    } label: {
                        Label(env.menuTitle, systemImage: model.current?.id == env.id ? "checkmark" :
                                (env.restriction == nil ? "terminal" : "lock.fill"))
                        Text((env.path as NSString).abbreviatingWithTildeInPath)
                    }
                }
                Divider()
                Button("Choose Python or Environment…") { model.choose() }
                Button("Create Virtual Environment…") { model.create() }.disabled(model.current == nil)
                Button("Rescan Environments") { model.discover() }
            } label: {
                HStack(spacing: 10) {
                    Asset("Logos/python").frame(width: 26, height: 26)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(model.current?.label ?? "Choose Python").fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                            if model.current?.restriction != nil {
                                Image(systemName: "lock.fill").font(.caption).accessibilityLabel("Read-only")
                            }
                        }
                        if let env = model.current {
                            Text(env.pip.map { "pip " + $0 } ?? "No pip").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.caption.bold()).foregroundStyle(.secondary)
                }.contentShape(Rectangle())
            }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                .disabled(model.locked).help(model.current.map { $0.menuTitle + "\n" + $0.path } ?? "Select Python")
                .padding(.horizontal, 8).frame(height: 72)
        }
        .padding(.horizontal, 13)
        .background(Color.purpleInk.opacity(scheme == .light ? 0.026 : 0.05))
    }

    func group(_ name: String, _ sections: [SectionID]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 11).padding(.bottom, 4)
            ForEach(sections) { page in
                let active = model.section == page || (page == .discover && [.popular,.essentials,.directory].contains(model.section))
                let count = page == .installed ? model.installed.count : page == .updates ? model.updates.count : page == .favorites ? model.favorites.count : 0
                Button { model.go(page) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: page.symbol).font(.system(size: 15, weight: .medium))
                            .foregroundStyle(active ? Color.white : page.tint).frame(width: 20)
                        Text(page.rawValue).font(.system(size: 14, weight: active ? .semibold : .regular)).lineLimit(1)
                        Spacer(minLength: 0)
                        if count > 0 {
                            Text("\(count)").font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 18)
                                .background(.primary.opacity(0.08), in: Capsule())
                        }
                    }
                    .padding(.horizontal, 10).frame(height: 35)
                    .background(active ? Color.purpleInk : Color.primary.opacity(hover == page ? 0.06 : 0), in: .rect(cornerRadius: 9))
                    .foregroundStyle(active ? Color.white : Color.primary).contentShape(Rectangle())
                }.buttonStyle(.plain).onHover { hover = $0 ? page : nil }
            }
        }
    }
}
