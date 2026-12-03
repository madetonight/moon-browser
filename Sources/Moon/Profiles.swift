import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import WebKit

// Profiles: whole separate browsers in one app, as in Chrome, Safari and
// Arc. A profile holds its own spaces (and so their tabs, pins and groups),
// its own cookies, sign-ins and site storage, its own history and its own
// bookmarks. A window belongs to one profile for its whole life, as in
// Chrome and Safari: its column shows that profile's spaces and nothing of
// any other's — not their dots, not ⌃1–⌃9, not ⌃Tab, not Move to Space,
// not the history the field offers.
//
// There is always one, "Personal": everything there was before profiles,
// left where it was — the same store, files and spaces — so nobody's data
// moves. Settings › Profiles manages the profiles, and the tab strip or
// sidebar header offers a switcher in regular browsing windows.
//
// Shared by every profile, on purpose: the settings, the extensions (one
// WKWebExtensionController for the app; one per profile would run each
// extension's worker once per profile), the passwords in the keychain (as
// Safari's profiles share theirs), downloads, and the icons of sites.
// Never synced anywhere.

struct Profile: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    /// Its first space, which can't be deleted while the profile lives:
    /// what a window of the profile shows with spaces off.
    var home: UUID
    var accent: Accent? = nil
    var emailAccount: ProfileEmailAccount? = nil

    enum Accent: String, CaseIterable, Codable {
        case graphite, blue, violet, teal, rose, orange

        var label: String { rawValue.capitalized }
        var color: Color {
            switch self {
            case .graphite: Palette.muted
            case .blue: Color(nsColor: .systemBlue)
            case .violet: Color(nsColor: .systemPurple)
            case .teal: Color(nsColor: .systemTeal)
            case .rose: Color(nsColor: .systemPink)
            case .orange: Color(nsColor: .systemOrange)
            }
        }
    }

    var avatarAccent: Accent { accent ?? .graphite }

    static let personalID = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1") ?? UUID()
    var isPersonal: Bool { id == Profile.personalID }
    static let personal = Profile(id: personalID, name: "Personal", home: Space.firstID)
}

struct ProfileEmailAccount: Codable, Equatable {
    enum Provider: String, CaseIterable, Codable {
        case google, outlook, microsoft365, iCloud, yahoo, other

        var title: String {
            switch self {
            case .google: "Google / Gmail"
            case .outlook: "Outlook.com"
            case .microsoft365: "Microsoft 365"
            case .iCloud: "iCloud Mail"
            case .yahoo: "Yahoo Mail"
            case .other: "Other provider"
            }
        }

        var address: String {
            switch self {
            case .google: "https://mail.google.com/"
            case .outlook: "https://outlook.live.com/"
            case .microsoft365: "https://outlook.office.com/mail/"
            case .iCloud: "https://www.icloud.com/mail/"
            case .yahoo: "https://mail.yahoo.com/"
            case .other: ""
            }
        }
    }

    let email: String
    let provider: Provider
    let customAddress: String?

    init?(email: String, provider: Provider, customAddress: String = "") {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty }), email.utf8.count <= 254,
              !email.contains(where: { $0.isWhitespace || $0.isNewline }),
              email.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        let custom = customAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        if provider == .other, Self.mailURL(custom) == nil { return nil }
        self.email = email
        self.provider = provider
        self.customAddress = provider == .other ? custom : nil
    }

    var url: URL? { Self.mailURL(provider == .other ? customAddress ?? "" : provider.address) }

    private static func mailURL(_ address: String) -> URL? {
        guard let parts = URLComponents(string: address), parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil else { return nil }
        return parts.url
    }
}

enum ProfilePhoto {
    static func file(for id: UUID) -> URL {
        Store.file("ProfileAvatars").appendingPathComponent("\(id.uuidString).png")
    }

    /// Keep only a small, centered image. Re-encoding drops the original
    /// file's metadata, including camera location and capture time.
    static func thumbnail(from url: URL) -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 512,
              ] as CFDictionary) else { return nil }
        let shorter = min(image.width, image.height)
        let crop = CGRect(x: (image.width - shorter) / 2, y: (image.height - shorter) / 2, width: shorter, height: shorter)
        let size = 128
        guard let square = image.cropping(to: crop),
              let canvas = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        canvas.interpolationQuality = .high
        canvas.draw(square, in: CGRect(x: 0, y: 0, width: size, height: size))
        let bytes = NSMutableData()
        guard let normalized = canvas.makeImage(),
              let output = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(output, normalized, nil)
        return CGImageDestinationFinalize(output) ? bytes as Data : nil
    }
}

@MainActor
final class Profiles: ObservableObject {
    static let shared = Profiles()

    /// Every profile, Personal first.
    @Published private(set) var list: [Profile]
    // Cache both loaded photos and missing files. Rendering the sidebar
    // never needs to recheck the filesystem on tab or hover updates.
    private var avatars: [UUID: NSImage?] = [:]

    private init() { list = Profiles.read() }

    /// More than one profile exists.
    var several: Bool { list.count > 1 }

    func profile(_ id: UUID) -> Profile { list.first { $0.id == id } ?? .personal }

    // MARK: - the file

    private nonisolated static var file: URL { Store.file("profiles.json") }

    nonisolated static func read() -> [Profile] {
        let saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Profile].self, from: $0) } ?? []
        let personal = saved.first(where: \.isPersonal).map {
            Profile(id: Profile.personalID, name: $0.name, home: Space.firstID, accent: $0.accent,
                    emailAccount: $0.emailAccount)
        } ?? .personal
        return [personal] + saved.filter { !$0.isPersonal }
    }

    private func write() {
        let snapshot = list
        // A list with only Personal, named as it always was, is no file at all.
        if snapshot.count == 1, snapshot[0] == .personal {
            try? FileManager.default.removeItem(at: Profiles.file)
            return
        }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? FileManager.default.createDirectory(at: Profiles.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Profiles.file, options: .atomic)
    }

    // MARK: - what each holds

    /// Each profile's own store, made once: WebKit shares processes between
    /// views that ask for the same store object.
    private static var stores: [UUID: WKWebsiteDataStore] = [:]

    /// The cookies and sign-ins its spaces share. Personal's is the store
    /// there always was; any other's is WebKit's store under the profile's
    /// own identifier.
    static func store(_ id: UUID) -> WKWebsiteDataStore {
        if id == Profile.personalID { return Store.websites }
        if let made = stores[id] { return made }
        let made = WKWebsiteDataStore(forIdentifier: id)
        if Store.keepsSignIns { Store.followSignIns(made) } else { Store.followCookies(made) }
        stores[id] = made
        return made
    }

    /// The profile stores made so far, Personal's aside.
    static var madeStores: [WKWebsiteDataStore] { Array(stores.values) }

    private static var histories: [UUID: History] = [:]
    private static var bookmarkLists: [UUID: Bookmarks] = [:]

    /// Its history: Personal's in history.json, as always; another's in a
    /// file of its own.
    static func history(_ id: UUID) -> History {
        if let made = histories[id] { return made }
        let made = History(file: id == Profile.personalID ? "history.json" : "history-\(id.uuidString).json")
        histories[id] = made
        return made
    }

    static func bookmarks(_ id: UUID) -> Bookmarks {
        if let made = bookmarkLists[id] { return made }
        let made = Bookmarks(file: id == Profile.personalID ? "bookmarks.json" : "bookmarks-\(id.uuidString).json")
        bookmarkLists[id] = made
        return made
    }

    // MARK: - making, renaming, deleting

    /// A new profile and its first space, which shares the profile's own
    /// store: signed out of everything, with nothing in its history.
    /// `home`: the space it starts with, for one made by an import.
    @discardableResult
    func add(named name: String, home: Space? = nil) -> Profile {
        let id = UUID()
        var space = home ?? Space(id: UUID(), name: name, colour: 0, icon: "house")
        space.profile = id
        space.sharesSignIns = true
        let colors = Profile.Accent.allCases.dropFirst()
        let accent = colors[colors.index(colors.startIndex, offsetBy: (list.count - 1) % colors.count)]
        let made = Profile(id: id, name: name, home: space.id, accent: accent)
        list.append(made)
        write()
        Spaces.write(Spaces.read() + [space])
        return made
    }

    func rename(_ id: UUID, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let at = list.firstIndex(where: { $0.id == id }) else { return }
        list[at].name = name
        write()
    }

    func setAccent(_ accent: Profile.Accent, for id: UUID) {
        guard let at = list.firstIndex(where: { $0.id == id }) else { return }
        let value = accent == .graphite ? nil : accent
        guard list[at].accent != value else { return }
        list[at].accent = value
        write()
    }

    func setEmailAccount(_ account: ProfileEmailAccount?, for id: UUID) {
        guard let at = list.firstIndex(where: { $0.id == id }), list[at].emailAccount != account else { return }
        list[at].emailAccount = account
        write()
    }

    func avatar(for id: UUID) -> NSImage? {
        if let cached = avatars[id] { return cached }
        let photo = NSImage(contentsOf: ProfilePhoto.file(for: id))
        avatars[id] = .some(photo)
        return photo
    }

    func setAvatar(_ png: Data?, for id: UUID) throws {
        guard list.contains(where: { $0.id == id }) else { return }
        let file = ProfilePhoto.file(for: id)
        let files = FileManager.default
        let image: NSImage?
        if let png {
            guard let decoded = NSImage(data: png) else { throw CocoaError(.fileReadCorruptFile) }
            try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                                      attributes: [.posixPermissions: 0o700])
            try png.write(to: file, options: .atomic)
            try? files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            image = decoded
        } else {
            if files.fileExists(atPath: file.path) { try files.removeItem(at: file) }
            image = nil
        }
        objectWillChange.send()
        avatars[id] = .some(image)
    }

    /// A profile and all it holds, gone: its windows close, its spaces go
    /// with their tabs and pins, and its cookies, sign-ins, site data,
    /// history and bookmarks are erased from this Mac. Personal stays.
    func delete(_ id: UUID, eraseWebsiteStore: @MainActor (WKWebsiteDataStore?, UUID) -> Void = {
        Spaces.eraseStore($0, id: $1)
    }) {
        guard id != Profile.personalID, list.contains(where: { $0.id == id }) else { return }
        // Never left without a window: one of Personal's first, if no other
        // profile has one open.
        if Browsers.all.contains(where: { $0.profileID == id && $0.isOpen }),
           !Browsers.all.contains(where: { $0.profileID != id && $0.isOpen && !$0.isPopup && !$0.ghostWindow }) {
            Browsers.open(profile: Profile.personalID)
        }
        for browser in Browsers.all where browser.profileID == id { Browsers.discard(browser) }
        let all = Spaces.read()
        let gone = all.filter { $0.profileID == id }
        Spaces.write(all.filter { $0.profileID != id })
        for space in gone {
            Session.erase(space: space.id)
            Pins.forget(space.id)
            // A space with sign-ins of its own has a store of its own.
            if space.sharesSignIns != true { Spaces.erase(space.id) }
        }
        Pins.forgetShared(of: id)
        eraseWebsiteStore(Profiles.stores.removeValue(forKey: id), id)
        Profiles.histories.removeValue(forKey: id)?.retire()
        Profiles.bookmarkLists.removeValue(forKey: id)?.retire()
        avatars.removeValue(forKey: id)
        Disk.remove(ProfilePhoto.file(for: id), now: true)
        Orbit.shared.clear(profile: id)
        // Never opened this run: their files go all the same.
        for name in ["history-\(id.uuidString).json", "bookmarks-\(id.uuidString).json"] {
            Disk.remove(Store.file(name))
        }
        Store.settings.removeObject(forKey: "space.current.\(id.uuidString)")
        list.removeAll { $0.id == id }
        write()
    }

    /// The spaces a profile holds, for Settings.
    func spaces(of id: UUID) -> [Space] { Spaces.read(profile: id) }
}

extension Browsers {
    /// A window of this profile: the one already open in front, or a new
    /// one at the space it was last in, its tabs read back from the
    /// profile's own files when no window of it is open.
    @discardableResult
    static func open(profile id: UUID) -> Browser {
        func matches(_ browser: Browser) -> Bool {
            browser.profileID == id && browser.isOpen && !browser.isPopup && !browser.ghostWindow
        }
        let ordered = NSApp.orderedWindows.lazy.compactMap { Browsers.browser(for: $0) }
        if let open = ordered.first(where: matches) ?? all.last(where: matches) {
            if open.window?.isMiniaturized == true { open.window?.deminiaturize(nil) }
            show(open)
            return open
        }
        let space = Store.settings.string(forKey: "space.current.\(id.uuidString)").flatMap(UUID.init)
            .flatMap { last in Spaces.read(profile: id).first { $0.id == last }?.id }
            ?? Profiles.shared.profile(id).home
        let browser = Browser(record: WindowRecord(space: space))
        open(browser, frame: nil)
        return browser
    }

    static func openProfileMail(_ id: UUID) {
        guard let profile = Profiles.shared.list.first(where: { $0.id == id }),
              let address = profile.emailAccount?.url else { return }
        let browser = open(profile: id)
        // A separately signed-in space must not receive the profile's account.
        if browser.space.sharesSignIns != true { browser.enter(profile.home) }
        if let existing = browser.tabs.first(where: { !$0.shy && !$0.bench && ($0.pending ?? $0.address) == address }) {
            browser.select(existing)
            return
        }
        browser.open(address, foreground: true)
    }
}

// MARK: - the switcher

extension Browser {
    var showsProfileBadge: Bool { !ghostWindow && !isPopup }
}

/// The profile of this window. Choosing another profile brings its window forward.
struct ProfileBadge: View {
    @Environment(\.greys) private var greys
    let browser: Browser
    var showsName = false
    @ObservedObject private var profiles = Profiles.shared
    @State private var hovering = false

    var body: some View {
        let profile = profiles.profile(browser.profileID)
        let creating = !profiles.several
        let title = creating ? "New Profile" : "Switch profiles"
        Button {
            if creating { ProfileMenu.askNew(in: browser) }
            else { ProfileMenu.show(for: browser) }
        } label: {
            Group {
                if creating {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(hovering ? greys.ink : greys.secondary)
                } else {
                    HStack(spacing: 6) {
                        ProfileAvatar(profile: profile, photo: profiles.avatar(for: profile.id), size: 19)
                        if showsName {
                            Text(profile.name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(greys.ink)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(greys.secondary)
                        }
                    }
                    .padding(.horizontal, showsName ? 6 : 0)
                }
            }
            .frame(minWidth: 26, minHeight: 26)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(hovering ? greys.hover : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(title)
        .accessibilityLabel(title)
        .accessibilityValue(creating ? "" : profile.name)
        .accessibilityIdentifier(creating ? "profile.create" : "profile.switcher")
        .animation(Motion.quick, value: hovering)
    }
}

private struct ProfileAvatar: View {
    let profile: Profile
    let photo: NSImage?
    let size: CGFloat

    var body: some View {
        let color = profile.avatarAccent.color
        Group {
            if let photo {
                Image(nsImage: photo).resizable().scaledToFill()
            } else {
                Text(String(profile.name.prefix(1)).uppercased())
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(Palette.ink)
            }
        }
        .frame(width: size, height: size)
        .background(color.opacity(0.20), in: Circle())
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(color.opacity(0.48), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

@MainActor
enum ProfileMenu {
    private final class ActionItem: NSMenuItem {
        let run: () -> Void
        init(_ title: String, run: @escaping () -> Void) {
            self.run = run
            super.init(title: title, action: nil, keyEquivalent: "")
            target = self
            action = #selector(fire)
        }
        required init(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
        @objc func fire() { run() }
    }

    private static func item(_ title: String, checked: Bool = false, _ run: @escaping () -> Void) -> NSMenuItem {
        let item = ActionItem(title, run: run)
        item.state = checked ? .on : .off
        return item
    }

    /// Its items, for the badge's menu and the dot's.
    static func items(for browser: Browser) -> [NSMenuItem] {
        var items: [NSMenuItem] = []
        for profile in Profiles.shared.list {
            let current = profile.id == browser.profileID
            items.append(item(profile.name, checked: current) {
                if !current { Browsers.open(profile: profile.id) }
            })
        }
        items.append(.separator())
        if Profiles.shared.profile(browser.profileID).emailAccount != nil, !browser.ghostWindow {
            let id = browser.profileID
            items.append(item("Open Linked Mail") { Browsers.openProfileMail(id) })
        }
        items.append(item("Manage Profiles…") { [weak browser] in
            if let browser { manage(in: browser) }
        })
        items.append(item("New Profile…") { [weak browser] in
            if let browser { askNew(in: browser) }
        })
        return items
    }

    static func show(for browser: Browser) {
        let menu = NSMenu()
        for entry in items(for: browser) { menu.addItem(entry) }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    static func manage(in browser: Browser) {
        let destination = browser.isPopup || browser.ghostWindow ? Browsers.open(profile: Profile.personalID) : browser
        destination.show(InternalPage(.settings, SettingsPanel.Page.profiles.rawValue))
    }

    static func chooseAvatar(for id: UUID, in browser: Browser) {
        guard let window = browser.window, window.attachedSheet == nil else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.prompt = "Choose Photo"
        panel.beginSheetModal(for: window) { [weak browser] result in
            guard result == .OK, let url = panel.url else { return }
            Task { @MainActor in
                guard let png = await Task.detached(priority: .userInitiated, operation: {
                    ProfilePhoto.thumbnail(from: url)
                }).value else {
                    browser?.announce("Moon couldn’t read that image")
                    return
                }
                do { try Profiles.shared.setAvatar(png, for: id) }
                catch { browser?.announce("Moon couldn’t save the profile photo") }
            }
        }
    }

    static func removeAvatar(for id: UUID, in browser: Browser) {
        do { try Profiles.shared.setAvatar(nil, for: id) }
        catch { browser.announce("Moon couldn’t remove the profile photo") }
    }

    /// Its name, then a window of its own.
    static func askNew(in browser: Browser) {
        guard browser.window?.attachedSheet == nil else { return }
        Ask.name("New Profile", detail: "A separate set of spaces with its own sign-ins, history and bookmarks, in a window of its own.",
                 placeholder: "Work", confirm: "Create", window: browser.window) { name in
            let made = Profiles.shared.add(named: name)
            Browsers.open(profile: made.id)
        }
    }
}

// MARK: - Settings

struct ProfileList: View {
    let browser: Browser
    @ObservedObject private var profiles = Profiles.shared
    @State private var editingAccount: Profile?

    var body: some View {
        if profiles.several || profiles.profile(Profile.personalID).emailAccount != nil
            || profiles.avatar(for: Profile.personalID) != nil {
            VStack(spacing: 0) {
                ForEach(profiles.list) { profile in
                    Rule(inset: 14)
                    ProfileRow(profile: profile, photo: profiles.avatar(for: profile.id), browser: browser) {
                        editingAccount = profile
                    }
                }
            }
            .sheet(item: $editingAccount) { profile in
                ProfileEmailEditor(profile: profile)
            }
        }
    }
}

private struct ProfileRow: View {
    let profile: Profile
    let photo: NSImage?
    let browser: Browser
    let editAccount: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ProfileAvatar(profile: profile, photo: photo, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.name).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                if let account = profile.emailAccount {
                    Text(account.email).font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Button("Link email…", action: editAccount)
                        .buttonStyle(.link)
                        .font(.system(size: 11))
                        .accessibilityLabel("Link email to \(profile.name)")
                }
            }
            Spacer(minLength: 4)
            if profile.id != browser.profileID {
                Pill("Switch") { Browsers.open(profile: profile.id) }
                    .accessibilityLabel("Switch to \(profile.name)")
            }
            Menu {
                if profile.emailAccount != nil {
                    Button("Open Linked Mail") { Browsers.openProfileMail(profile.id) }
                    Button("Edit Linked Email…", action: editAccount)
                    Button("Unlink Email") { Profiles.shared.setEmailAccount(nil, for: profile.id) }
                    Divider()
                }
                Button("Rename…") {
                    Ask.name("Rename Profile", placeholder: profile.name, initial: profile.name, confirm: "Rename") {
                        Profiles.shared.rename(profile.id, to: $0)
                    }
                }
                Button(photo == nil ? "Choose Avatar Photo…" : "Change Avatar Photo…") {
                    ProfileMenu.chooseAvatar(for: profile.id, in: browser)
                }
                if photo != nil {
                    Button("Remove Avatar Photo") { ProfileMenu.removeAvatar(for: profile.id, in: browser) }
                }
                Menu("Avatar Color") {
                    ForEach(Profile.Accent.allCases, id: \.self) { accent in
                        Button {
                            Profiles.shared.setAccent(accent, for: profile.id)
                        } label: {
                            if profile.avatarAccent == accent { Label(accent.label, systemImage: "checkmark") }
                            else { Text(accent.label) }
                        }
                    }
                }
                if !profile.isPersonal {
                    Divider()
                    Button("Delete Profile…", role: .destructive) {
                        Ask.sure("Delete “\(profile.name)”?",
                                 detail: "Its windows close, and its tabs, site data, history and bookmarks are erased from this Mac.",
                                 confirm: "Delete", returnCancels: true) {
                            Profiles.shared.delete(profile.id)
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 22, height: 26)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Edit \(profile.name)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

private struct ProfileEmailEditor: View {
    let profile: Profile
    @Environment(\.dismiss) private var dismiss
    @State private var email: String
    @State private var provider: ProfileEmailAccount.Provider
    @State private var customAddress: String
    @FocusState private var emailFocused: Bool

    init(profile: Profile) {
        self.profile = profile
        _email = State(initialValue: profile.emailAccount?.email ?? "")
        _provider = State(initialValue: profile.emailAccount?.provider ?? .google)
        _customAddress = State(initialValue: profile.emailAccount?.customAddress ?? "")
    }

    var body: some View {
        let account = ProfileEmailAccount(email: email, provider: provider, customAddress: customAddress)
        VStack(alignment: .leading, spacing: 14) {
            Text("Link Email to \(profile.name)")
                .font(.headline)
                .lineLimit(1)
            Text("Choose an email provider. Moon will open its website in this profile so you can sign in with the email below.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Email address", text: $email, prompt: Text("name@example.com"))
                .textFieldStyle(.roundedBorder)
                .focused($emailFocused)
            Picker("Provider", selection: $provider) {
                ForEach(ProfileEmailAccount.Provider.allCases, id: \.self) { provider in
                    Text(provider.title).tag(provider)
                }
            }
            if provider == .other {
                TextField("Webmail URL", text: $customAddress, prompt: Text("https://mail.example.com/"))
                    .textFieldStyle(.roundedBorder)
                Text("Use the HTTPS webmail address provided by your email service.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Link and Open Mail") {
                    guard let account else { return }
                    Profiles.shared.setEmailAccount(account, for: profile.id)
                    dismiss()
                    Browsers.openProfileMail(profile.id)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(account == nil)
            }
        }
        .padding(22)
        .frame(width: 410)
        .onAppear { emailFocused = true }
    }
}
