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

    func testOnlyGeminiIsOfferedAndRemoteKeysStayOnGoogle() {
        XCTAssertEqual(AIProvider.allCases, [.gemini])
        XCTAssertTrue(AIClient.allowed(AIProvider.gemini.base.appendingPathComponent("chat/completions"), for: .gemini))
        for text in ["http://generativelanguage.googleapis.com/v1beta/openai/chat/completions",
                     "https://example.com/v1/chat/completions",
                     "https://user:secret@generativelanguage.googleapis.com/v1beta/openai/chat/completions"] {
            XCTAssertFalse(AIClient.allowed(URL(string: text)!, for: .gemini))
        }
        XCTAssertFalse(AIClient.allowed(URL(string: "https://api.openai.com/v1/chat/completions")!, for: .openAI))
    }

    func testChatGPTQuestionPreservesUnicodeAndQueryCharacters() throws {
        let question = "¿Qué es C++? & #WebKit"
        let url = try XCTUnwrap(SiteSearch.chatGPT.url(for: " \(question) "))
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.scheme, "https")
        XCTAssertEqual(components.host, "chatgpt.com")
        XCTAssertEqual(components.queryItems, [URLQueryItem(name: "q", value: question)])
        XCTAssertNil(components.fragment)
        XCTAssertNil(SiteSearch.chatGPT.url(for: " \n "))
    }

    func testNewTabAssistantKeepsPageConsentSeparateAndStopsOnTabChange() throws {
        setenv("MOON_PROBE", "new-tab-assistant-\(getpid())", 1)
        guard Store.settings !== UserDefaults.standard else {
            return XCTFail("The assistant test requires an isolated profile.")
        }
        let browser = Browser(record: WindowRecord())
        let settings = Store.settings
        let generalConsent = "ai.told.general.gemini"
        let pageConsent = "ai.told.gemini"
        let saved = (browser.prefs.ai, browser.prefs.aiProvider,
                     settings.object(forKey: generalConsent), settings.object(forKey: pageConsent))
        let savedKey = AIKeys.key(for: .gemini)
        defer {
            browser.closeAll()
            (browser.prefs.ai, browser.prefs.aiProvider) = (saved.0, saved.1)
            settings.set(saved.2, forKey: generalConsent)
            settings.set(saved.3, forKey: pageConsent)
            if let savedKey { _ = AIKeys.save(savedKey, for: .gemini) }
            else { AIKeys.forget(.gemini) }
        }
        browser.prefs.ai = true
        browser.prefs.aiProvider = .gemini
        settings.removeObject(forKey: generalConsent)
        settings.set(true, forKey: pageConsent)
        _ = AIKeys.save("synthetic-gemini-key", for: .gemini)
        browser.newTab()
        let tab = try XCTUnwrap(browser.active)
        let count = browser.tabs.count
        browser.askAnything("  ") { _ in XCTFail("A blank prompt should not offer setup") }
        XCTAssertNil(browser.assisting)

        browser.askAnything("A question for Gemini") { XCTFail($0) }
        let assistant = try XCTUnwrap(browser.assisting)
        XCTAssertTrue(assistant.general)
        XCTAssertEqual(assistant.tab, tab.id)
        XCTAssertFalse(assistant.reading)
        XCTAssertTrue(tab.isBlank)
        XCTAssertEqual(browser.tabs.count, count)
        XCTAssertNotNil(assistant.notice)
        XCTAssertTrue(assistant.turns.isEmpty)
        browser.newTab(fresh: true)
        XCTAssertNil(browser.assisting)

        AIKeys.forget(.gemini)
        var setupMessage: String?
        browser.askAnything("A question awaiting setup") { setupMessage = $0 }
        XCTAssertEqual(setupMessage, "Add your Gemini API key to get replies in Moon.")
        XCTAssertNil(browser.assisting)
        XCTAssertFalse(browser.tuning)
        XCTAssertTrue(browser.active?.isBlank == true)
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
