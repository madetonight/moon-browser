import AppKit
import QuartzCore
import SwiftUI
import XCTest
@testable import Moon

@MainActor
final class SidebarPresentationTests: XCTestCase {
    func testSidebarSurfaceHasSymmetricMarginsOnEitherSide() {
        for onRight in [false, true] {
            let insets = SidebarSurface.insets(onRight: onRight)
            XCTAssertEqual(insets.leading, insets.trailing)
            XCTAssertEqual(insets.top, insets.bottom)
            XCTAssertEqual(insets.leading, 8)
        }
    }

    func testSidebarSlidesItsExistingSurfaceAndKeepsPageHitTestingClear() {
        let surface = SlidingSidebarView(frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        let window = NSWindow(contentRect: surface.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = surface
        windows.append(window)
        let originalHost = surface.host
        for right in [false, true] {
            surface.update(content: AnyView(Color.gray), shown: false, width: 240, onRight: right, reduced: false)
            XCTAssertNil(surface.hitTest(NSPoint(x: 5, y: 100)))
            surface.update(content: AnyView(Color.gray), shown: true, width: 240, onRight: right, reduced: false)
            XCTAssertTrue(surface.host === originalHost)
            XCTAssertEqual(surface.host.frame.minX, right ? 660 : 0)
            XCTAssertEqual(surface.host.layer?.animation(forKey: "sidebarSlide")?.duration, 0.110)
            XCTAssertNil(surface.hitTest(NSPoint(x: 450, y: 100)), "The overlay must not intercept the webpage")
            surface.update(content: AnyView(Color.gray), shown: false, width: 240, onRight: right, reduced: false)
            XCTAssertEqual(surface.host.frame.minX, right ? 900 : -240)
            XCTAssertEqual(surface.host.layer?.animation(forKey: "sidebarSlide")?.duration, 0.110)
            surface.update(content: AnyView(Color.gray), shown: true, width: 240, onRight: right, reduced: true)
            XCTAssertNil(surface.host.layer?.animation(forKey: "sidebarSlide"))
            XCTAssertEqual(surface.host.frame.minX, right ? 660 : 0)
        }
    }

    func testSidebarResizesWithoutLeavingAStaleSlideOrDetachedSurface() {
        let surface = SlidingSidebarView(frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        surface.update(content: AnyView(Color.gray), shown: true, width: 240, onRight: true, reduced: false)
        for size in [NSSize(width: 640, height: 420), NSSize(width: 1600, height: 1000)] {
            surface.frame.size = size
            surface.layout()
            XCTAssertEqual(surface.host.frame, NSRect(x: size.width - 240, y: 0, width: 240, height: size.height))
            XCTAssertNil(surface.host.layer?.animation(forKey: "sidebarSlide"))
        }
    }

    func testFoldedSidebarRevealsFromNativeEdgeTrackingOnEitherSide() async throws {
        _ = NSApplication.shared
        let browser = Browser(record: WindowRecord())
        let prefs = browser.prefs
        let previous = (prefs.sidebar, prefs.sidePosition)
        defer {
            (prefs.sidebar, prefs.sidePosition) = previous
            browser.closeAll()
        }
        prefs.sidebar = true
        prefs.sidePosition = .left
        browser.folded = true
        let window = NSWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: 900, height: 600),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: Fold(browser: browser, prefs: prefs))
        window.contentView = host
        window.orderFrontRegardless()
        windows.append(window)

        for side in [SidebarPosition.left, .right] {
            prefs.sidePosition = side
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
            let edge = try XCTUnwrap(findEdge(in: host))
            XCTAssertFalse(browser.peeking)
            // Deliver AppKit tracking events directly, independent of the
            // window-wide mouse-moved monitor's delivery.
            let x = side == .left ? 2.0 : window.frame.width - 2
            edge.mouseEntered(with: try trackingEvent(.mouseEntered, x: x, in: window))
            XCTAssertTrue(browser.peeking, "Hover should reveal the sidebar on the \(side) edge")
            let tabX = side == .left ? prefs.columnWidth - 10 : window.frame.width - prefs.columnWidth + 10
            let tab = try trackingEvent(.mouseExited, x: tabX, in: window)
            let page = try trackingEvent(.mouseExited, x: 450, in: window)
            edge.mouseExited(with: tab)
            try await Task.sleep(for: .milliseconds(130))
            XCTAssertTrue(browser.peeking, "Leaving the edge for a tab must keep the sidebar open")
            edge.mouseExited(with: page)
            XCTAssertTrue(browser.peeking)
            edge.mouseExited(with: tab)
            try await Task.sleep(for: .milliseconds(90))
            XCTAssertTrue(browser.peeking, "Returning to a row cancels a transient exit")
            edge.mouseExited(with: page)
            try await Task.sleep(for: .milliseconds(90))
            XCTAssertFalse(browser.peeking)
            edge.mouseEntered(with: try trackingEvent(.mouseEntered, x: x, in: window))
            XCTAssertTrue(browser.peeking, "The next hover must reveal immediately")
            edge.mouseExited(with: page)
            try await Task.sleep(for: .milliseconds(90))
            XCTAssertFalse(browser.peeking)
        }
    }

    private func findEdge(in view: NSView) -> SidebarEdgeTracking.EdgeView? {
        if let edge = view as? SidebarEdgeTracking.EdgeView { return edge }
        return view.subviews.lazy.compactMap { self.findEdge(in: $0) }.first
    }

    private func trackingEvent(_ type: NSEvent.EventType, x: CGFloat, in window: NSWindow) throws -> NSEvent {
        try XCTUnwrap(NSEvent.enterExitEvent(with: type, location: NSPoint(x: x, y: 240), modifierFlags: [],
                                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                            context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
    }

    private var windows: [NSWindow] = []
    override class func setUp() {
        setenv("MOON_PROBE", "sidebar-presentation-\(getpid())", 1)
        super.setUp()
    }

    override func tearDown() {
        for window in windows { window.contentView = nil; window.close() }
        windows.removeAll()
        super.tearDown()
    }

    private func bar() -> NSView {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: 240, height: 52),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 52))
        view.wantsLayer = true
        window.contentView = view
        window.orderFrontRegardless()
        windows.append(window)
        return view
    }

    func testTwoWindowsCompleteTheirSlidesIndependently() async throws {
        let first = bar(), second = bar()
        Fold.slide(first, off: true, by: 240, reduceMotion: false)
        Fold.slide(second, off: true, by: 240, right: true, reduceMotion: false)
        CATransaction.flush()
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while (!first.isHidden || !second.isHidden), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(first.isHidden, "Another window must not cancel this window's completion")
        XCTAssertTrue(second.isHidden)
        XCTAssertNil(first.layer?.animation(forKey: "fold"))
        XCTAssertNil(second.layer?.animation(forKey: "fold"))
    }

    func testReversingOrResettingCannotBeUndoneByAnOldCompletion() async throws {
        let view = bar()
        Fold.slide(view, off: true, by: 240, reduceMotion: false)
        CATransaction.flush()
        try await Task.sleep(for: .milliseconds(30))
        Fold.slide(view, off: false, by: 240, reduceMotion: false)
        Fold.reset(view, hidden: false)
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertFalse(view.isHidden)
        XCTAssertNil(view.layer?.animation(forKey: "fold"))
    }

    func testReducedMotionCancelsAnInFlightSlideImmediately() {
        let view = bar()
        Fold.slide(view, off: true, by: 240, reduceMotion: false)
        XCTAssertNotNil(view.layer?.animation(forKey: "fold"))
        Fold.slide(view, off: true, by: 240, reduceMotion: true)
        XCTAssertTrue(view.isHidden)
        XCTAssertNil(view.layer?.animation(forKey: "fold"))
        Fold.slide(view, off: false, by: 240, reduceMotion: true)
        XCTAssertFalse(view.isHidden)
        XCTAssertNil(view.layer?.animation(forKey: "fold"))
    }
}
