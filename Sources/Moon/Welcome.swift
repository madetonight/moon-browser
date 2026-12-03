import SwiftUI

enum WelcomeChapter: Int, CaseIterable, Identifiable {
    case welcome, workspace, tools, privacy, ready

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .welcome: return "Get started"
        case .workspace: return "Tabs & Spaces"
        case .tools: return "Browsing tools"
        case .privacy: return "Privacy"
        case .ready: return "Make it yours"
        }
    }

    var title: String {
        switch self {
        case .welcome: return "Welcome to Moon"
        case .workspace: return "Make room for your tabs"
        case .tools: return "Tools right where you browse"
        case .privacy: return "Browse on your terms"
        case .ready: return "Make Moon yours"
        }
    }

    var detail: String {
        switch self {
        case .welcome: return "A native Mac browser. Here are three keys to get you moving."
        case .workspace: return "Keep related pages together and separate the parts of your day."
        case .tools: return "Translate a page, see where your time goes, or ask for a hand."
        case .privacy: return "Choose what Moon keeps and what websites can access."
        case .ready: return "Bring your browsing essentials with you or open a fresh tab."
        }
    }
}

/// An optional tour. Browser discovery and protected imports begin only after
/// an explicit choice. Browsing needs no setup grant.
struct WelcomePanel: View {
    @ObservedObject var browser: Browser
    @ObservedObject var prefs: Preferences
    @ObservedObject private var shortcuts = ShortcutStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var chapter: WelcomeChapter = .welcome
    @State private var forward = true
    @FocusState private var continuesFocused: Bool

    @State private var showsImport = false
    @State private var source: ImportSource?
    @State private var wantsPasswords = false
    @State private var sources: [ImportSource] = []
    @State private var unreadable: [Chromium.Unavailable] = []
    @State private var discovered = false
    @State private var wantsHistory = true
    @State private var wantsBookmarks = true
    @State private var bringing = false
    @State private var brought: String?
    @State private var isDefault = Links.isDefault
    @State private var asked = false

    private var importsPasswords: Bool { (source ?? sources.first)?.importsPasswords ?? false }

    var body: some View {
        ZStack {
            Palette.ground.ignoresSafeArea()
            VStack(spacing: 0) {
                masthead
                Divider().overlay(Palette.hairline)
                GeometryReader { viewport in
                    let wide = viewport.size.width >= 790
                    let gutter: CGFloat = wide ? 42 : 25
                    ScrollViewReader { scroll in
                        ScrollView {
                            Color.clear.frame(height: 0).id("tour-top")
                            content(wide: wide)
                                .id(chapter)
                                .transition(reduceMotion ? .identity : chapterTransition)
                                .frame(maxWidth: 960)
                                .padding(.horizontal, gutter)
                                .padding(.vertical, wide ? 28 : 20)
                                .frame(minHeight: max(0, viewport.size.height - 8))
                                .frame(maxWidth: .infinity)
                        }
                        .onChange(of: chapter) { _, _ in scroll.scrollTo("tour-top", anchor: .top) }
                    }
                }
                Divider().overlay(Palette.hairline)
                foot
            }
        }
        .onAppear { continuesFocused = true }
        .onChange(of: chapter) { _, _ in continuesFocused = true }
        .onExitCommand { finish() }
        .transition(.opacity)
    }

    private var masthead: some View {
        HStack(spacing: 10) {
            MoonBrandIcon().frame(width: 26, height: 26)
                .accessibilityHidden(true)
            Text("Moon")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.ink)
            Spacer()
            Text(chapter.name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: 960)
        .padding(.horizontal, 26)
        .padding(.top, 38)
        .padding(.bottom, 13)
    }

    @ViewBuilder
    private func content(wide: Bool) -> some View {
        if wide {
            HStack(alignment: .center, spacing: 36) {
                copy(wide: true).frame(maxWidth: 392, alignment: .leading)
                illustration.frame(maxWidth: .infinity).frame(height: 348)
            }
        } else {
            VStack(alignment: .leading, spacing: 22) {
                illustration.frame(height: 224)
                copy(wide: false)
            }
        }
    }

    private var illustration: some View {
        WelcomeIllustration(chapter: chapter, sidebar: prefs.sidebar)
            .accessibilityHidden(true)
    }

    private func copy(wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 19) {
            VStack(alignment: .leading, spacing: 7) {
                Text(chapter.title)
                    .font(.system(size: wide ? 38 : 32, weight: .semibold))
                    .tracking(-1.2)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(chapter.detail)
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.muted)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            switch chapter {
            case .welcome:
                guide("plus", "New tab", shortcut("file.newTab", or: "File → New Tab"))
                guide("magnifyingglass", "Open an address", shortcut("file.openAddress", or: "File → Open Address…"))
                guide("paintbrush", "Make it yours", shortcut("app.settings", or: "Moon → Settings…") + " → Appearance for light, dark, and Glass")
                Text("Built by heyjoseluna · Inspired by Office Commun")
                    .font(.system(size: 11)).foregroundStyle(Palette.muted)
            case .workspace:
                guide("rectangle.split.2x1", "Split View", shortcut("tabs.split", or: "Tabs → Split Current Page") + " adds a pane. For two open tabs, select them and right-click.")
                guide("square.on.square", "Tab groups", "⌘-click tabs, then right-click → Move Selected Tabs to Group.")
                guide("rectangle.on.rectangle", "Spaces and profiles", "Swipe left at the end of the sidebar’s Spaces to add one. " + shortcut("file.newProfile", or: "File → Profiles → New Profile") + " creates a profile with separate sign-ins.")
                HStack(spacing: 10) {
                    Text("Tab layout").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
                    Segmented(options: [(true, "Sidebar"), (false, "Top tabs")], selection: $prefs.sidebar)
                }
            case .tools:
                guide("translate", "Website translation", "Click Translate in the sidebar, then pick a language.")
                guide("sparkles", "Orbit", "Click Orbit in the sidebar to turn on local browsing activity.")
                guide("waveform", "Nebula", "Hold " + shortcut("edit.nebula", or: "⌥Space") + " to speak a browser command.")
                if AI.shipped {
                    guide("terminal", "Browser assistant", "Click the assistant icon to choose Codex or Gemini and share tabs.")
                }
                Text("The sidebar also gives you Bookmarks, Downloads, and Extensions.")
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            case .privacy:
                guide("eye.slash", "Ghost windows", shortcut("file.newPrivateTab", or: "File → New Ghost Window") + " opens a private session. " + shortcut("file.ghostPanic", or: "File → Close All Ghost Browsing") + " closes all Ghost windows.")
                guide("key", "Passwords", "Open Moon → Passwords to manage saved logins, or visit Settings → Passwords.")
                guide("hand.raised", "Site permissions", "Review website permissions in Settings → Privacy.")
            case .ready:
                setupActions
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func shortcut(_ id: String, or fallback: String) -> String {
        shortcuts.key(for: id)?.display ?? fallback
    }

    private func guide(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.ink)
                .frame(width: 30, height: 30)
                .background(Palette.wash, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.ink)
                Text(detail).font(.system(size: 12)).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var setupActions: some View {
        VStack(alignment: .leading, spacing: 15) {
            DisclosureGroup(isExpanded: $showsImport) {
                bring.padding(.top, 10)
            } label: {
                Label("Import browser data", systemImage: "tray.and.arrow.down")
                    .font(.system(size: 14, weight: .medium))
            }
            Divider()
            if isDefault {
                Label("Moon is your default browser", systemImage: "checkmark.circle")
                    .font(.system(size: 13)).foregroundStyle(Palette.ink)
            } else {
                Big("Make Moon the default") {
                    asked = true
                    Links.becomeDefault { _ in isDefault = Links.isDefault }
                }
                if asked, !isDefault {
                    Text("Confirm in the macOS dialog.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
            }
        }
    }

    private var chapterTransition: AnyTransition {
        .asymmetric(
            insertion: .offset(x: forward ? 14 : -14).combined(with: .opacity),
            removal: .offset(x: forward ? -14 : 14).combined(with: .opacity)
        )
    }

    private var foot: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(WelcomeChapter.allCases) { step in
                    Capsule()
                        .fill(step == chapter ? Palette.ink : Palette.hairline)
                        .frame(width: step == chapter ? 19 : 7, height: 5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(chapter.rawValue + 1) of \(WelcomeChapter.allCases.count)")
            Spacer()
            if chapter != .welcome {
                Big("Back") { move(by: -1) }
            }
            if chapter != .ready {
                Button("Skip tour") { finish() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.muted)
                    .font(.system(size: 13))
            }
            Big(chapter == .ready ? "Start browsing" : "Continue", filled: true) {
                if chapter == .ready { finish() } else { move(by: 1) }
            }
            .keyboardShortcut(.defaultAction)
            .focused($continuesFocused)
        }
        .frame(maxWidth: 960)
        .padding(.horizontal, 26)
        .padding(.vertical, 13)
        .disabled(bringing)
    }

    private func move(by direction: Int) {
        guard let next = WelcomeChapter(rawValue: chapter.rawValue + direction) else { return }
        forward = direction > 0
        withAnimation(reduceMotion ? nil : Motion.glide) { chapter = next }
    }

    private var bring: some View {
        VStack(alignment: .leading, spacing: 22) {
            if !discovered {
                Big("Choose a browser", filled: false) {
                    sources = ImportSource.installed()
                    unreadable = Chromium.unreadable()
                    discovered = true
                }
                Text("Moon only looks for other browser data when you ask. Passwords are optional and may require your approval in macOS.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else if sources.isEmpty {
                if unreadable.isEmpty {
                    Text("No other browser found on this Mac — nothing to bring.")
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    if sources.count > 1 {
                        Segmented(
                            options: sources.map { ($0, $0.name) },
                            selection: Binding(get: { source ?? sources[0] }, set: { source = $0 })
                        )
                    } else {
                        Text("From \(sources[0].name)")
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.muted)
                    }
                    if importsPasswords {
                        Choice("Passwords", "macOS will ask once for that browser's keychain key", on: $wantsPasswords)
                    } else {
                        Text("Passwords from \((source ?? sources[0]).name) aren't supported yet.")
                            .font(.system(size: 13)).foregroundStyle(Palette.muted)
                    }
                    Choice("Bookmarks", "Folders and all, behind the bookmark button", on: $wantsBookmarks)
                    Choice("History", "The last few thousand places, for finishing addresses", on: $wantsHistory)
                }

                HStack(spacing: 12) {
                    Big(bringing ? "Bringing…" : "Bring them in", filled: true) { bringAll() }
                        .disabled(bringing || brought != nil || !((importsPasswords && wantsPasswords) || wantsHistory || wantsBookmarks))
                    if bringing { Ring(size: 10) }
                    if let brought {
                        Text(brought)
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.muted)
                            .transition(.opacity)
                    }
                }
                .animation(Motion.settle, value: brought)
            }

            if !unreadable.isEmpty {
                Text(unreadable.map(\.message).joined(separator: "\n"))
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Safari, a browser on another Mac, one Moon can't read: what
            // it exported, bookmarks, passwords or Safari's own ZIP.
            Pill("From a file another browser exported…") { browser.importFile() }
        }
    }

    // MARK: - doing

    private func bringAll() {
        guard let source = source ?? sources.first else { return }
        // The profile used most recently, without asking: the sheet in
        // Settings › Passwords is where another is chosen.
        let profile = source.usual
        bringing = true
        var lines: [String] = []
        let group = DispatchGroup()
        if wantsPasswords && source.importsPasswords {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                let outcome = Result { try source.read(profile: profile) }
                DispatchQueue.main.async {
                    switch outcome {
                    case .success(let found):
                        let kept = browser.keep(found)
                        ImportRecords.note(source.name, passwords: kept)
                        lines.append("\(kept) passwords" + (found.undecrypted > 0 ? " (\(found.undecrypted) couldn't be decrypted)" : ""))
                    case .failure(Chromium.Trouble.noPassphrase):
                        lines.append("passwords: macOS didn't hand over the key — allow it and try again")
                    case .failure(Mozilla.Trouble.primaryPassword):
                        lines.append("passwords: \(source.name) has a primary password — export them from it and bring in the CSV")
                    case .failure:
                        lines.append("passwords: nothing readable")
                    }
                    group.leave()
                }
            }
        }
        if wantsBookmarks {
            lines.append("\(browser.takeBookmarks(from: source, profile: profile).added) bookmarks")
        }
        if wantsHistory {
            group.enter()
            browser.takePlaces(from: source, profile: profile) { count in
                lines.append("\(count) places")
                group.leave()
            }
        }
        group.notify(queue: .main) {
            bringing = false
            brought = lines.joined(separator: " · ")
            browser.relist()
        }
    }

    private func finish() {
        guard !bringing else { return }
        prefs.welcomed = true
        withAnimation(Motion.settle) { browser.welcoming = false }
    }

    // MARK: - pieces

    private struct Big: View {
        let title: String
        var filled = false
        let act: () -> Void
        @State private var hovering = false

        init(_ title: String, filled: Bool = false, act: @escaping () -> Void) {
            self.title = title
            self.filled = filled
            self.act = act
        }

        var body: some View {
            Button(action: act) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(filled ? Palette.ground : Palette.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(filled ? Palette.ink : (hovering ? Palette.hover : Palette.wash), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
        }
    }

    private struct Choice: View {
        let title: String
        let detail: String
        @Binding var on: Bool

        init(_ title: String, _ detail: String, on: Binding<Bool>) {
            self.title = title
            self.detail = detail
            _on = on
        }

        var body: some View {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13.5)).foregroundStyle(Palette.ink)
                    Text(detail).font(.system(size: 11.5)).foregroundStyle(Palette.faint)
                }
                Spacer()
                Switch(on: $on)
            }
        }
    }

}
