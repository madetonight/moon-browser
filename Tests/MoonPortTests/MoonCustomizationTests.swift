import Foundation
import MoonCore
import XCTest
@testable import Moon

@MainActor
final class MoonCustomizationTests: XCTestCase {
    func testOnlyRequestedBackgroundTabsShowTheConfirmation() throws {
        let browser = Browser(record: WindowRecord())
        defer { browser.closeAll() }
        browser.newTab(fresh: true)
        let first = try XCTUnwrap(browser.active)
        let url = try XCTUnwrap(URL(string: "about:blank#background-tab"))

        let foreground = browser.open(url, foreground: true, notifyBackgroundOpen: true)
        XCTAssertEqual(browser.activeID, foreground.id)
        XCTAssertNil(browser.announcement)

        browser.open(url, foreground: false, from: first, mayWait: true)
        XCTAssertNil(browser.announcement)

        let background = browser.open(url, foreground: false, from: foreground, mayWait: true,
                                      notifyBackgroundOpen: true)
        XCTAssertEqual(browser.activeID, foreground.id)
        XCTAssertTrue(browser.tabs.contains { $0 === background })
        XCTAssertEqual(browser.announcement, "New background tab opened")
        XCTAssertNil(browser.announcedFile)
    }

    func testSafariIdentityTracksInstalledWebKit() {
        XCTAssertTrue(Web.userAgentName.hasPrefix("Version/"))
        XCTAssertTrue(Web.userAgentName.hasSuffix("Safari/605.1.15"))
        XCTAssertFalse(Web.userAgentName.contains("Chrome"))
    }

    func testStarOrbitsContinueInTheSameDirectionAcrossTheLoop() {
        for near in [true, false] {
            func point(at turn: CGFloat) -> CGPoint {
                let projection = MoonStarOrbit(turn: turn, near: near).effectValue(size: .zero)
                return CGPoint(x: projection.m31, y: projection.m32)
            }

            let start = point(at: 0), end = point(at: 1)
            XCTAssertEqual(start.x, end.x, accuracy: 0.000001)
            XCTAssertEqual(start.y, end.y, accuracy: 0.000001)

            let before = point(at: 0.999), after = point(at: 0.001)
            XCTAssertGreaterThan(hypot(after.x - start.x, after.y - start.y), 0.05)
            XCTAssertEqual(end.x - before.x, after.x - start.x, accuracy: 0.002)
            XCTAssertEqual(end.y - before.y, after.y - start.y, accuracy: 0.002)
        }
    }

    func testHomeSitesPreferBookmarksAndUseCleanOriginsForRecentVisits() throws {
        let saved = try XCTUnwrap(URL(string: "https://www.example.com/a-bookmark"))
        let repeated = try XCTUnwrap(URL(string: "https://example.com/again"))
        let recent = try XCTUnwrap(URL(string: "https://moon.example:9443/private/query?sample=1#detail"))
        let result = MoonHomeSite.choose(
            bookmarks: [.site("Saved website", saved), .site("Same site", repeated)],
            recent: [.init(key: "recent", address: "", title: "Page", url: recent, last: Date(), count: 1)]
        )
        XCTAssertEqual(result.count, 4)
        XCTAssertEqual(result[0].url, saved)
        XCTAssertEqual(result[0].name, "Saved website")
        XCTAssertEqual(result[1].url.absoluteString, "https://moon.example:9443/")
        XCTAssertFalse(result.contains { $0.url == repeated })
        XCTAssertEqual(SettingsPanel.Page.named("ai"), .general)
        XCTAssertFalse(SettingsPanel.Page.allCases.contains { $0.rawValue == "ai" })
    }

    func testRetiredCodexPageCannotBeOpened() {
        let tab = Tab()
        let retired = URL(string: "moon://codex")!
        XCTAssertNil(InternalPage(url: retired))
        tab.go(to: retired)
        XCTAssertTrue(tab.isBlank)
        XCTAssertNil(tab.built)
    }

    func testLibraryMigrationKeepsWindowsPinsAndLocalFiles() throws {
        var old = LibraryRecord()
        let space = old.spaces[0].id
        let tab = TabRecord(title: "Notes", url: URL(fileURLWithPath: "/private/tmp/notes.html"), pinned: true, spaceID: space)
        let settings = TabRecord(title: "Settings", spaceID: space)
        var internalTab = settings; internalTab.internalPage = "settings"
        old.windows = [MoonCore.WindowRecord(id: UUID(), tabs: [tab, internalTab], selectedID: internalTab.id, spaceID: space)]
        old.bookmarks = [PageRecord(title: "WebKit", url: URL(string: "https://webkit.org")!)]
        old.history = old.bookmarks
        let input = try JSONEncoder().encode(old)
        let prepared = try MoonMigration.prepare(input)
        let shape = try JSONDecoder().decode(Session.Shape.self, from: XCTUnwrap(prepared.files["session.json"]))
        XCTAssertEqual(shape.tabs.count, 2)
        XCTAssertEqual(shape.tabs[0].url, tab.url?.absoluteString)
        XCTAssertEqual(shape.tabs[0].pinID, tab.id)
        XCTAssertEqual(shape.tabs[1].url, "moon://settings")
        XCTAssertEqual(shape.active, 1)
        XCTAssertEqual(prepared.selectedSpace, Space.firstID)
        let bookmarks = try JSONDecoder().decode([Bookmark].self, from: XCTUnwrap(prepared.files["bookmarks.json"]))
        XCTAssertEqual(bookmarks.first?.title, "WebKit")
    }

    func testMigrationRefusesCorruptLibrary() {
        XCTAssertThrowsError(try MoonMigration.prepare(Data("{broken".utf8)))
    }

    func testIsolatedSpaceKeepsItsWebsiteStoreIdentity() throws {
        var old = LibraryRecord()
        old.spaces[0].isolated = true
        let id = old.spaces[0].id
        let prepared = try MoonMigration.prepare(JSONEncoder().encode(old))
        let spaces = try JSONDecoder().decode([Space].self, from: XCTUnwrap(prepared.files["spaces.json"]))
        XCTAssertTrue(spaces.contains { $0.id == id && $0.sharesSignIns == false })
        XCTAssertTrue(spaces.contains { $0.id == Space.firstID })
    }
}
