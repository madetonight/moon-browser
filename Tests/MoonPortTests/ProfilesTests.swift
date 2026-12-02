import AppKit
import ImageIO
import XCTest
@testable import Moon

/// Profiles (Profiles.swift): what each keeps apart in its files — its
/// spaces, its pins every space shows, its history — and what an older
/// Search finds there. WebKit stores are left to Tests/profiles.py, which
/// runs a hidden probe: made here they would land in xctest's own container.
@MainActor
final class ProfilesTests: XCTestCase {
    private static var world: String?

    override class func setUp() {
        super.setUp()
        let name = "profiles-tests-\(UUID().uuidString.lowercased().prefix(8))"
        world = name
        setenv("MOON_PROBE", name, 1)
    }

    override class func tearDown() {
        Disk.drain()
        if let world, Store.world == world {
            try? FileManager.default.removeItem(at: Store.folder)
            UserDefaults(suiteName: "org.moonbrowser.Moon.test.\(world)")?.removePersistentDomain(forName: "org.moonbrowser.Moon.test.\(world)")
        }
        unsetenv("MOON_PROBE")
        super.tearDown()
    }

    private func def(_ letter: String) -> PinDef {
        PinDef(id: UUID(), letter: letter, home: "https://\(letter.lowercased()).example/", title: letter)
    }

    private func deleteFixture(_ id: UUID) {
        Profiles.shared.delete(id, eraseWebsiteStore: { _, _ in })
    }

    func testSharedPinsKeepEachProfileApartAndPersonalWhereItWas() throws {
        let other = UUID()
        let mine = [def("A")], theirs = [def("B")]
        let data = try XCTUnwrap(Pins.encode(bySpace: [:], shared: mine, others: [other: theirs]))
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        // Personal's under "shared", as 1.0.4 to 1.0.6 wrote and read them.
        XCTAssertNotNil(raw["shared"])
        XCTAssertNotNil(raw["shared:\(other.uuidString)"])
        let lists = Pins.sharedLists(data)
        XCTAssertEqual(lists[Profile.personalID], mine)
        XCTAssertEqual(lists[other], theirs)
        // An older reader takes the other profile's key for no space.
        XCTAssertEqual(Pins.decode(data)?.shared, mine)
        XCTAssertEqual(Pins.decode(data)?.bySpace.isEmpty, true)
    }

    func testSpacesFromBeforeProfilesAreAllPersonal() throws {
        let work = Space(id: UUID(), name: "Work", colour: 0, sharesSignIns: false)
        Spaces.write([Space(id: Space.firstID, name: "Personal", colour: 0), work])
        XCTAssertEqual(Spaces.read(profile: Profile.personalID).map(\.id), [Space.firstID, work.id])
        // A space with sign-ins of its own keeps them, inside Personal.
        XCTAssertEqual(Spaces.known[work.id]?.sharesSignIns, false)
        XCTAssertEqual(Spaces.profile(of: work.id), Profile.personalID)
        // Nothing written about profiles until there is a second one.
        XCTAssertFalse(FileManager.default.fileExists(atPath: Store.file("profiles.json").path))
        XCTAssertEqual(Profiles.read().map(\.id), [Profile.personalID])
    }

    func testANewProfileHasItsOwnSpacesHistoryAndBookmarks() throws {
        let made = Profiles.shared.add(named: "Raycast")
        defer { deleteFixture(made.id) }
        XCTAssertTrue(Profiles.shared.several)
        let theirs = Spaces.read(profile: made.id)
        XCTAssertEqual(theirs.map(\.id), [made.home])
        XCTAssertEqual(theirs.first?.sharesSignIns, true)
        XCTAssertFalse(Spaces.read(profile: Profile.personalID).contains { $0.id == made.home })
        XCTAssertEqual(Spaces.profile(of: made.home), made.id)

        let url = try XCTUnwrap(URL(string: "https://only-raycast.example/"))
        Profiles.history(made.id).record(url, title: "Raycast only")
        XCTAssertTrue(Profiles.history(made.id).everything().contains { $0.url == url })
        XCTAssertFalse(Profiles.history(Profile.personalID).everything().contains { $0.url == url })
        XCTAssertFalse(Profiles.history(Profile.personalID).suggestions(for: "only-ray").contains { $0.url == url })
        XCTAssertFalse(Profiles.bookmarks(made.id) === Profiles.bookmarks(Profile.personalID))
    }

    func testDeletingAProfileTakesItsSpacesAndFiles() throws {
        let made = Profiles.shared.add(named: "Gone")
        let url = try XCTUnwrap(URL(string: "https://gone.example/"))
        Profiles.history(made.id).record(url, title: "Gone")
        Profiles.history(made.id).settle()
        deleteFixture(made.id)
        Disk.drain()
        // The save waits a moment (History.save); it must not bring the file back.
        let pause = expectation(description: "save window")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { pause.fulfill() }
        wait(for: [pause], timeout: 4)
        Disk.drain()
        XCTAssertFalse(Profiles.shared.list.contains { $0.id == made.id })
        XCTAssertTrue(Spaces.read(profile: made.id).isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: Store.file("history-\(made.id.uuidString).json").path))
        XCTAssertFalse(Profiles.history(made.id).everything().contains { $0.url == url }, "a deleted profile's history is not read back")
    }

    func testDeletingASpaceRetiresPendingSessionWrites() {
        let space = UUID()
        let file = Store.file("session-\(space.uuidString).json")
        let encodingStarted = DispatchSemaphore(value: 0)
        let finishEncoding = DispatchSemaphore(value: 0)
        Disk.write(file) {
            encodingStarted.signal()
            _ = finishEncoding.wait(timeout: .now() + 4)
            return Data(#"{"tabs":[],"active":0}"#.utf8)
        }
        XCTAssertEqual(encodingStarted.wait(timeout: .now() + 2), .success)
        Session.erase(space: space)
        finishEncoding.signal()
        Disk.drain()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testProfileEditsPersistWithoutChangingItsIdentity() throws {
        let legacy = try JSONSerialization.data(withJSONObject: [
            "id": Profile.personalID.uuidString,
            "name": "Personal",
            "home": Space.firstID.uuidString,
        ])
        XCTAssertEqual(try JSONDecoder().decode(Profile.self, from: legacy).avatarAccent, .graphite)
        XCTAssertNil(try JSONDecoder().decode(Profile.self, from: legacy).emailAccount)

        let profiles = Profiles.shared
        let work = profiles.add(named: "Work")
        defer { deleteFixture(work.id) }
        profiles.rename(work.id, to: " Studio ")
        profiles.setAccent(.violet, for: work.id)
        let saved = try XCTUnwrap(Profiles.read().first { $0.id == work.id })
        XCTAssertEqual(saved.name, "Studio")
        XCTAssertEqual(saved.home, work.home)
        XCTAssertEqual(saved.avatarAccent, .violet)
        XCTAssertEqual(Spaces.profile(of: saved.home), saved.id)
    }

    func testProfileAndPrintDefaultsHaveSeparateShortcuts() {
        XCTAssertEqual(Command.named("file.newProfile")?.defaultKey, KeyCombo("p"))
        XCTAssertEqual(Command.named("file.print")?.defaultKey, KeyCombo("p", option: true))
    }

    func testProfileAvatarIsLocalToItsProfileAndCanBeReplacedOrRemoved() throws {
        let profiles = Profiles.shared
        let work = profiles.add(named: "Avatar Work")
        let home = profiles.add(named: "Avatar Home")
        defer { deleteFixture(work.id); deleteFixture(home.id) }
        let source = Store.file("source-avatar-\(work.id.uuidString).jpg")
        defer { try? FileManager.default.removeItem(at: source) }
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 240, pixelsHigh: 90,
                                                bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.setColor(.blue, atX: 120, y: 45)
        try XCTUnwrap(rep.representation(using: .jpeg, properties: [:])).write(to: source)
        let png = try XCTUnwrap(ProfilePhoto.thumbnail(from: source))
        let decoded = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
        let square = try XCTUnwrap(CGImageSourceCreateImageAtIndex(decoded, 0, nil))
        XCTAssertEqual(square.width, 128)
        XCTAssertEqual(square.height, 128)

        XCTAssertNil(profiles.avatar(for: work.id))
        try profiles.setAvatar(png, for: work.id)
        try FileManager.default.removeItem(at: source)
        XCTAssertNotNil(profiles.avatar(for: work.id))
        XCTAssertNil(profiles.avatar(for: home.id))
        let saved = ProfilePhoto.file(for: work.id)
        XCTAssertEqual(try Data(contentsOf: saved), png)
        XCTAssertNotNil(NSImage(contentsOf: saved))

        let old = try XCTUnwrap(profiles.avatar(for: work.id))
        try profiles.setAvatar(png, for: work.id)
        XCTAssertFalse(profiles.avatar(for: work.id) === old)
        try profiles.setAvatar(nil, for: work.id)
        XCTAssertNil(profiles.avatar(for: work.id))
        XCTAssertFalse(FileManager.default.fileExists(atPath: saved.path))

        try profiles.setAvatar(png, for: home.id)
        deleteFixture(home.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: ProfilePhoto.file(for: home.id).path))
    }

    func testEmailLinksBelongToTheirProfileAndCanBeRemoved() throws {
        let profiles = Profiles.shared
        let work = profiles.add(named: "Work")
        let home = profiles.add(named: "Home")
        defer { deleteFixture(work.id); deleteFixture(home.id) }
        let workAccount = try XCTUnwrap(ProfileEmailAccount(email: " office@example.com ", provider: .microsoft365))
        let homeAccount = try XCTUnwrap(ProfileEmailAccount(email: "home@example.com", provider: .google))
        profiles.setEmailAccount(workAccount, for: work.id)
        profiles.setEmailAccount(homeAccount, for: home.id)
        XCTAssertEqual(workAccount.email, "office@example.com")
        XCTAssertEqual(Profiles.read().first(where: { $0.id == work.id })?.emailAccount, workAccount)
        XCTAssertEqual(Profiles.read().first(where: { $0.id == home.id })?.emailAccount, homeAccount)
        XCTAssertNil(profiles.profile(Profile.personalID).emailAccount)

        profiles.setEmailAccount(nil, for: work.id)
        XCTAssertNil(Profiles.read().first(where: { $0.id == work.id })?.emailAccount)
        XCTAssertEqual(profiles.profile(home.id).emailAccount, homeAccount)
    }

    func testEmailSignInURLDoesNotContainTheLinkedEmailAndRequiresHTTPS() throws {
        let account = try XCTUnwrap(ProfileEmailAccount(email: "work@example.com", provider: .google))
        XCTAssertEqual(account.url?.absoluteString, "https://mail.google.com/")
        XCTAssertNil(ProfileEmailAccount(email: "missing-domain@", provider: .google))
        for address in ["http://mail.example.com/", "https://user:secret@mail.example.com/",
                        "https://mail.example.com/?token=example", "file:///tmp/mail"] {
            XCTAssertNil(ProfileEmailAccount(email: "work@example.com", provider: .other, customAddress: address))
        }
        XCTAssertEqual(ProfileEmailAccount(email: "work@example.com", provider: .other,
                                           customAddress: "https://mail.example.com/webmail")?.url?.host,
                       "mail.example.com")
    }
}
