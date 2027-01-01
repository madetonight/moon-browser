import SwiftUI

// The column of tabs, folded away with ⌘S.
//
// The column is two hundred and some points the page never gets back, even
// while all you do is read. Folded, the page takes the whole window. The tabs
// are one push against its edge away: the column slides out over the
// page, the same column with the same rows, and goes again once the pointer
// leaves it. The sidebar reacts on the pointer event. A small spatial margin
// keeps it open if the hand overshoots the edge.
//
// Folding lasts the session unless Settings keeps the sidebar folded at
// launch. ⌘S still brings the column out to stay.
//
// While a tab's address is being typed into its row, the column stays out:
// the pointer drifting off it is no reason to take the field away.
//
// The strip across the top folds the same way: up out of the window, the
// page taking the full height, and back down over the page when the pointer
// rests against the top edge. There the edge is crossed on every trip to the
// menu bar just above, so the strip always waits for the pointer to settle.

extension Browser {
    /// ⌘S. The column, or the strip across the top, out of the way, or back.
    func toggleFold() {
        peeking = false
        withAnimation(Motion.folding(out: folded)) { folded.toggle() }
    }

    /// The folded column out over the page, or back in.
    func peek(_ out: Bool) {
        if prefs.sidebar {
            // Core Animation moves the sidebar and the window buttons.
            peeking = out
        } else {
            withAnimation(Motion.folding(out: out)) { peeking = out }
        }
    }
}

/// Over the window while the column or the strip is folded: the column or
/// the strip itself while it is out, brought out by the pointer at the
/// window's chosen side, or its top edge.
struct Fold: View {
    @ObservedObject var browser: Browser
    @ObservedObject var prefs: Preferences
    @Environment(\.moonSidebarGlass) private var sidebarGlass

    /// Pending exit, cancelled on re-entry anywhere in the open panel.
    @State private var leaving: DispatchWorkItem?
    /// The horizontal strip coming out after the pointer settles at the top.
    @State private var arriving: DispatchWorkItem?
    /// The pointer is over the column.
    @State private var inside = false
    @State private var pointer = Pointer()

    /// How near the edge the pointer has to be.
    private static let sideEdge: CGFloat = 12
    private static let topEdge: CGFloat = 6
    /// How far past the window's edge, on the column's side, the pointer
    /// still counts as on it.
    private static let overshoot: CGFloat = 48
    /// Short grace for a pointer headed to the menu bar above the strip.
    private static let grace: TimeInterval = 0.09
    /// How far down from the top, in full screen, the edge leaves the
    /// window's buttons alone: the menu bar and the title bar macOS brings
    /// down with it.
    static let fullScreenCorner: CGFloat = 60
    /// The band along the top that is the title bar over the page.
    private static let top: CGFloat = 8
    /// The strip waits briefly so a trip to the menu bar won't flash it.
    private static let dwell: TimeInterval = 0.016

    var body: some View {
        ZStack(alignment: onRight ? .topTrailing : .topLeading) {
            // In the column's mode the page reaches the window's top edge —
            // beside the column, and everywhere once it is folded away — and
            // there was nowhere there to drag the window from, or to
            // double-click to fill the screen: only the column's own corner,
            // gone when folded. A band too thin to be in a page's way stands
            // in for the title bar along the whole top; the column lies over
            // it with its own. The strip across the top, folded away, leaves
            // the page the top edge too, and the same band: there was nothing
            // to take hold of until the strip came down. Unfolded, the strip
            // is its own title bar, and no band lies over its tabs.
            if prefs.sidebar || folding, browser.active?.immersed != true {
                DragStrip()
                    .frame(height: Fold.top)
                    .frame(maxWidth: .infinity)
            }
            if folding, !prefs.sidebar {
                // Kept while folded, above the window's top edge, and slid
                // down and back up, as the column is (see below).
                //
                // The row has no ground of its own: in the window it lies on
                // the window's. Out over the page it brings that ground along,
                // as the column does, or the page showed through between the
                // tabs, and the shadow fell from every title and icon rather
                // than from the row's edge.
                TabBar(browser: browser)
                    .modifier(FoldShadow(y: 4, behind: true, strength: browser.peeking ? 1 : 0,
                                         glass: prefs.liquidGlass))
                    .offset(y: browser.peeking ? 0 : -Metrics.strip)
                    .allowsHitTesting(browser.peeking)
            }
            ZStack(alignment: onRight ? .trailing : .leading) {
                Color.clear.frame(width: 0)
                if folding, prefs.sidebar {
                    // Kept while folded, off the window's edge, and slid out
                    // and back rather than made anew each time. Made anew,
                    // every row was built again on every peek, about 60ms of
                    // the main thread before the first frame, so the column
                    // came out late; and a pointer turning back met a new
                    // column rather than the one on its way in. It stays in
                    // accessibility while away: taken out of it as it went
                    // and put back as it came, its rows had the window's
                    // whole accessibility tree rebuilt each time, up to
                    // 120ms of the main thread with the slide waiting.
                    //
                    // Its shadow falls from a ground laid under it, as the
                    // strip's does. Cast by the column itself, it was drawn
                    // again from every row, icon and title on each frame of
                    // the slide, the column's full height over: in full
                    // screen, the whole screen's, and the slide lagged there.
                    // The shadow follows the sidebar's rounded inset.
                    SidebarSlide(shown: browser.peeking, width: prefs.columnWidth, onRight: onRight) {
                        SideBar(browser: browser, prefs: prefs)
                        .modifier(FoldShadow(x: onRight ? -4 : 4, behind: true, strength: 1,
                                             sidebar: true, glass: sidebarGlass, onRight: onRight))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: onRight ? .trailing : .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity,
               alignment: onRight ? .topTrailing : .topLeading)
        .ignoresSafeArea()
        .background(alignment: onRight ? .trailing : .leading) {
            if folding, prefs.sidebar {
                SidebarEdgeTracking { event, window in
                    pointer.withEvent(event, in: window) { follow() }
                }
                .frame(width: Fold.sideEdge)
                .frame(maxHeight: .infinity)
            }
        }
        .onAppear {
            hideLights()
            watch()
        }
        .onDisappear {
            resetPending()
            pointer.stop()
        }
        // A column folded for good is folded before there is a window to
        // hide the lights of; they go once there is one.
        .background(WindowSetup { window in
            window.standardWindowButton(.closeButton)?.superview?.isHidden = lightsOff && !window.styleMask.contains(.fullScreen)
            pointer.attach(to: window)
            watch()
        })
        .onChange(of: lightsOff) { _, _ in hideLights() }
        // Into full screen, the buttons are given back to macOS; out of it,
        // they go the way the fold says again.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { note in
            if (note.object as? NSWindow) === browser.window { hideLights() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { note in
            if (note.object as? NSWindow) === browser.window { hideLights() }
        }
        .onChange(of: folding) { _, _ in
            resetPending()
            watch()
        }
        // Back to the strip and then to the column again: the column comes
        // back as it rests — whole, not folded from a time nobody remembers,
        // unless Settings says it rests folded.
        .onChange(of: prefs.sidebar) { _, _ in
            resetPending()
            browser.folded = prefs.sidebar && prefs.sideHides
            browser.peeking = false
        }
        .onChange(of: prefs.sidePosition) { _, _ in
            resetPending()
            browser.peeking = false
            if let bar = Fold.titlebar { Fold.reset(bar, hidden: lightsOff) }
        }
        .onChange(of: prefs.columnWidth) { _, _ in
            if browser.folded { hideLights() }
        }
        .onChange(of: prefs.sideHides) { _, hides in
            resetPending()
            guard prefs.sidebar else { return }
            browser.peeking = false
            withAnimation(Motion.folding(out: !hides)) { browser.folded = hides }
        }
        // The address typed into a row is done with, and the pointer went
        // elsewhere while it was: the column goes the way it would have.
        .onChange(of: browser.editingTab) { _, editing in
            if editing == nil, !inside, browser.peeking { peek(false) }
        }
        // The bookmarks list closed with the pointer elsewhere: the same.
        .onChange(of: browser.bookmarksOpen) { _, open in
            if !open, !inside, browser.peeking { peek(false) }
        }
        .onChange(of: browser.translationOpen) { _, open in
            if !open, !inside, browser.peeking { peek(false) }
        }
        .onChange(of: browser.orbitOpen) { _, open in
            if !open, !inside, browser.peeking { peek(false) }
        }
    }

    /// A popover opened from a button in the column, still open: the
    /// bookmarks list or the extensions menu. Folding the column would take
    /// it along, so it holds the column out wherever the pointer has gone,
    /// on the way to a bookmark over the page included (#88).
    private var holding: Bool {
        if browser.bookmarksOpen || browser.translationOpen || browser.orbitOpen { return true }
        if #available(macOS 15.4, *), browser.extensionsMenuOpen || ExtensionPopup.shared.isPresented(in: browser) { return true }
        return false
    }

    /// Folded, and not taken over by a page filling the screen.
    private var folding: Bool {
        browser.folded && browser.active?.immersed != true
    }

    private var lightsOff: Bool {
        browser.folded && !browser.peeking
    }

    private var onRight: Bool {
        prefs.sidebar && prefs.sidePosition == .right
    }

    private func resetPending() {
        arriving?.cancel()
        arriving = nil
        leaving?.cancel()
        leaving = nil
        inside = false
    }

    /// The pointer is watched only while there is something folded for it
    /// to bring out; the rest of the time no move of it costs anything.
    private func watch() {
        if folding {
            pointer.start { follow() }
        } else {
            pointer.stop()
        }
    }

    /// Opens or closes the column from the pointer's actual position, on
    /// every move. Hover events weren't enough: a view that appears under a
    /// still pointer never gets "entered", so it never gets "exited" either,
    /// and after a few quick opens and closes the column stayed open, or the
    /// edge stopped opening it.
    private func follow() {
        guard folding, let window = pointer.window, window.isVisible else { return pass() }
        let screen = pointer.eventScreenPoint ?? NSEvent.mouseLocation
        let point = window.convertPoint(fromScreen: screen)
        let size = window.frame.size
        let inWindow = point.x >= 0 && point.x < size.width && point.y >= 0 && point.y < size.height
        // Distance from the column's edge for the column, from the top for
        // the strip.
        let distance = prefs.sidebar ? (onRight ? size.width - point.x : point.x) : size.height - point.y
        // Just past the column's edge, beside the window rather than above
        // or below it, come off the window to get there, and not on the Dock
        // or the menu bar.
        let past = onRight ? point.x - size.width : -point.x
        let beside = prefs.sidebar && past > 0 && past < Fold.overshoot
            && point.y >= 0 && point.y < size.height
        let overshot = beside && pointer.crossing
            && NSScreen.screens.contains { $0.visibleFrame.contains(screen) }
        // A global move can be within our frame while another window covers it.
        // Only a move received by this window starts an overshoot reveal.
        pointer.crossing = overshot || (inWindow && pointer.eventWindowNumber == window.windowNumber)
        if browser.peeking {
            pass()
            // Only this window counts, not another app's window over it. One
            // of this app's own windows, such as a popover opened from the
            // column, counts as the column.
            let top = pointer.eventWindowNumber ?? NSWindow.windowNumber(at: screen, belowWindowWithWindowNumber: 0)
            let onWindow = top == window.windowNumber
            let onOwnPanel = !onWindow && NSApp.window(withWindowNumber: top) != nil
                && !Browsers.all.contains { $0.window?.windowNumber == top }
            let reach = prefs.sidebar ? prefs.columnWidth + 6 : Metrics.strip
            // An extension's popup hangs from its button in the column: the
            // column stays out while it is up, or the popup is left hanging
            // from nothing (see ExtensionPopup).
            let popup = if #available(macOS 15.4, *) { ExtensionPopup.shared.isUp } else { false }
            let over = onOwnPanel || popup || holding || overshot || (onWindow && inWindow && distance < reach)
            if over != inside { inside = over }
            if prefs.sidebar && !over {
                scheduleSidebarExit(from: window)
            } else {
                peek(over)
            }
        } else if inWindow, distance < (prefs.sidebar ? Fold.sideEdge : Fold.topEdge),
                  // In full screen, not from the corner where macOS brings
                  // the window's buttons down with the menu bar: the column
                  // came out over them there, on the way to the red one (#241).
                  !(prefs.sidebar && window.styleMask.contains(.fullScreen) && size.height - point.y < Fold.fullScreenCorner) {
            // Which window is under the pointer is asked only here, at the
            // edge: another app's window over it doesn't bring the column out.
            guard (pointer.eventWindowNumber ?? NSWindow.windowNumber(at: screen, belowWindowWithWindowNumber: 0)) == window.windowNumber
            else { return pass() }
            if prefs.sidebar { peek(true) }
            else if arriving == nil { arrive() }
        } else if overshot {
            // A quick pass can skip the edge band between mouse events.
            peek(true)
        } else {
            pass()
        }
    }

    /// The dwell applies only to the strip at the top edge.
    private func arrive() {
        let coming = DispatchWorkItem {
            arriving = nil
            peek(true)
        }
        arriving = coming
        DispatchQueue.main.asyncAfter(deadline: .now() + Fold.dwell, execute: coming)
    }

    /// The pointer crossed the edge without stopping.
    private func pass() {
        guard let arriving else { return }
        arriving.cancel()
        self.arriving = nil
    }

    // Tracking exits and window events can arrive out of order as the
    // sidebar slides under the mouse. Confirm departure against the live
    // pointer once, without polling or extending the deadline on every move.
    private func scheduleSidebarExit(from window: NSWindow) {
        guard leaving == nil else { return }
        let exit = DispatchWorkItem { [weak window] in
            leaving = nil
            guard let window, pointer.window === window, folding, prefs.sidebar,
                  browser.peeking, !inside else { return }
            let point = window.mouseLocationOutsideOfEventStream
            let width = window.frame.width
            let distance = onRight ? width - point.x : point.x
            if point.y >= 0, point.y < window.frame.height,
               distance >= 0, distance < prefs.columnWidth + 6,
               NSWindow.windowNumber(at: window.convertPoint(toScreen: point),
                                     belowWindowWithWindowNumber: 0) == window.windowNumber {
                inside = true
                return
            }
            peek(false)
        }
        leaving = exit
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(50), execute: exit)
    }

    private func peek(_ out: Bool) {
        if prefs.sidebar {
            if out {
                leaving?.cancel()
                leaving = nil
                if !inside { inside = true }
            }
            guard browser.peeking != out, out || (browser.editingTab == nil && !holding) else { return }
            browser.peek(out)
            return
        }
        if out {
            if let leaving {
                leaving.cancel()
                self.leaving = nil
            }
            guard !browser.peeking else { return }
            browser.peek(true)
        } else {
            guard leaving == nil else { return }
            let going = DispatchWorkItem {
                leaving = nil
                guard browser.editingTab == nil, !holding else { return }
                browser.peek(false)
            }
            leaving = going
            DispatchQueue.main.asyncAfter(deadline: .now() + Fold.grace, execute: going)
        }
    }

    /// The title bar's own view holds the three buttons and the resting
    /// circles drawn over them while the app is behind (see RestingLights),
    /// so hiding it hides both, and hidden buttons take no clicks.
    private func hideLights() {
        guard let bar = browser.window?.standardWindowButton(.closeButton)?.superview else { return }
        // In full screen the buttons are macOS's to show, in the bar that
        // comes down with the menu bar; hidden or slid away here, they were
        // missing from it, or out of reach behind the column (#241).
        if browser.window?.styleMask.contains(.fullScreen) == true {
            Fold.reset(bar, hidden: false)
            return
        }
        if prefs.sidebar {
            Fold.slide(bar, off: lightsOff, by: prefs.columnWidth, right: onRight)
        } else {
            Fold.slide(bar, off: lightsOff, by: Metrics.strip, up: true)
        }
    }

    /// The window in front's title bar, for the bench.
    static var titlebar: NSView? {
        Links.window?.standardWindowButton(.closeButton)?.superview
    }

    /// Per-layer ownership: another window's slide cannot cancel completion.
    private static let slideToken = "moonSidebarSlide"

    /// Drop an overtaken slide when the column changes sides.
    static func reset(_ bar: NSView, hidden: Bool) {
        bar.layer?.setValue(nil, forKey: slideToken)
        bar.layer?.removeAnimation(forKey: "fold")
        bar.isHidden = hidden
    }

    /// The lights ride with the column, as everything else in its corner
    /// does. Shown or hidden at once, they stood in their place while the
    /// column was still sliding in under them, and vanished before it had
    /// gone. So they come in from the chosen edge and go back off it, on the
    /// column's own timing curve — from
    /// wherever they are, when the pointer turns back halfway. `up` sends
    /// the strip's lights off the top edge.
    static func slide(_ bar: NSView, off: Bool, by width: CGFloat, up: Bool = false,
                      right: Bool = false, reduceMotion: Bool? = nil) {
        guard let layer = bar.layer else {
            bar.isHidden = off
            return
        }
        let turn = UUID().uuidString
        layer.setValue(turn, forKey: slideToken)
        // With Reduce Motion on, the column comes and goes at once, and the
        // lights with it.
        if reduceMotion ?? Motion.reduced {
            layer.removeAnimation(forKey: "fold")
            bar.isHidden = off
            return
        }
        // Up is +y in a superview that isn't flipped, -y in one that is.
        let path = up ? "transform.translation.y" : "transform.translation.x"
        let gone: CGFloat = up ? ((bar.superview?.isFlipped ?? false) ? -width : width)
            : (right ? width : -width)
        let other = up ? "transform.translation.x" : "transform.translation.y"
        let moving = layer.animation(forKey: "fold") != nil
        // A slide still running on the other axis — the layout was switched
        // halfway — is simply let go.
        if moving, (layer.animation(forKey: "fold") as? CABasicAnimation)?.keyPath == other {
            layer.removeAnimation(forKey: "fold")
        }
        let still = layer.animation(forKey: "fold") != nil
        let from = still
            ? (layer.presentation()?.value(forKeyPath: path) as? CGFloat ?? 0)
            : (bar.isHidden ? gone : 0)
        let to: CGFloat = off ? gone : 0
        guard from != to else {
            layer.removeAnimation(forKey: "fold")
            bar.isHidden = off
            return
        }
        let c = Motion.foldCurve
        let animation = CABasicAnimation(keyPath: path)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = up ? Motion.foldDuration(out: !off) : Motion.sidebarSlideDuration
        animation.timingFunction = CAMediaTimingFunction(controlPoints: c.0, c.1, c.2, c.3)
        animation.fillMode = .forwards
        animation.isRemovedOnCompletion = false
        bar.isHidden = false
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                guard layer.value(forKey: slideToken) as? String == turn else { return }
                layer.removeAnimation(forKey: "fold")
                bar.isHidden = off
            }
        }
        layer.add(animation, forKey: "fold")
        CATransaction.commit()
    }
}

/// The shadow the column or the strip casts over the page while it is out.
/// It draws past their edge, where a slide by their own size doesn't take
/// it: sliding away, the column was gone and its shadow still lay along the
/// window's edge, until it vanished at once (#441). So it goes with the
/// slide, from full to nothing, and is gone when they are. The slide itself
/// stays their size: the window's buttons ride in the column's corner by
/// exactly that much.
private struct FoldShadow: ViewModifier {
    var x: CGFloat = 0
    var y: CGFloat = 0
    /// Cast from a ground laid behind: the strip has no ground of its own,
    /// and a shadow from the row itself fell from every title and icon.
    /// Combined with the slide, this comes first and the offset second: the
    /// offset moves only what it wraps, and a ground laid outside it
    /// stayed where the column or the strip had been, a blank band over the
    /// page until the slide was over.
    var behind = false
    var strength: Double = 1
    var sidebar = false
    var glass = false
    var onRight = false

    func body(content: Content) -> some View {
        let color = Color.black.opacity(0.14 * strength)
        if glass {
            // The native glass supplies its own contour.
            content
        } else if sidebar {
            content.background {
                RoundedRectangle(cornerRadius: SidebarSurface.radius, style: .continuous)
                    .fill(Palette.ground)
                    .padding(SidebarSurface.insets(onRight: onRight))
                    .shadow(color: color, radius: 14, x: x, y: y)
            }
        } else if behind {
            content.background { Palette.ground.shadow(color: color, radius: 20, x: x, y: y) }
        } else {
            content.shadow(color: color, radius: 20, x: x, y: y)
        }
    }
}

/// Reports an actual edge entry even when the window is not sending ordinary
/// mouse moves. Leave clicks and scrolling to the page under the edge.
struct SidebarEdgeTracking: NSViewRepresentable {
    let moved: (NSEvent, NSWindow) -> Void

    func makeNSView(context: Context) -> EdgeView { EdgeView() }

    func updateNSView(_ view: EdgeView, context: Context) { view.moved = moved }

    final class EdgeView: NSView {
        var moved: ((NSEvent, NSWindow) -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero,
                                           options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                           owner: self))
        }

        override func mouseEntered(with event: NSEvent) { follow(event) }
        override func mouseMoved(with event: NSEvent) { follow(event) }
        override func mouseExited(with event: NSEvent) { follow(event) }

        private func follow(_ event: NSEvent) {
            if let window { moved?(event, window) }
        }
    }
}

/// The pointer's moves, wherever it goes, while something is folded: over
/// this app's windows, and over everything else while another app is in
/// front, since the edge is still the edge with Search behind.
@MainActor
final class Pointer {
    private(set) weak var window: NSWindow?
    /// Local mouse events already identify the receiving window. Asking the
    /// WindowServer again on every high-frequency move stalls the UI thread.
    private(set) var eventWindowNumber: Int?
    private(set) var eventScreenPoint: NSPoint?
    /// The pointer is over the window, or just went off the column's edge from
    /// it and hasn't gone further.
    var crossing = false
    private var local: Any?
    private var global: Any?
    /// The window's own say on mouse-moved events, given back when the
    /// watch ends.
    private var accepted = false

    func attach(to window: NSWindow) {
        guard self.window !== window else { return }
        stop()
        self.window = window
    }

    func withEvent(_ event: NSEvent, in window: NSWindow, follow: () -> Void) {
        guard self.window === window else { return }
        eventWindowNumber = window.windowNumber
        eventScreenPoint = window.convertPoint(toScreen: event.locationInWindow)
        follow()
        eventWindowNumber = nil
        eventScreenPoint = nil
    }

    func start(_ moved: @escaping @MainActor () -> Void) {
        guard local == nil, let window else { return }
        crossing = false
        // The pointer's moves reach the monitor wherever it is over the
        // window, not only over what tracks it — for as long as the watch
        // lasts, and no longer.
        accepted = window.acceptsMouseMovedEvents
        window.acceptsMouseMovedEvents = true
        local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]) { event in
            MainActor.assumeIsolated {
                // Drag events retain their original receiver even over another
                // window; only ordinary mouse moves can replace a hit query.
                self.eventWindowNumber = event.type != .leftMouseDragged && event.windowNumber > 0 ? event.windowNumber : nil
                self.eventScreenPoint = event.window?.convertPoint(toScreen: event.locationInWindow)
                moved()
            }
            return event
        }
        global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { _ in
            MainActor.assumeIsolated {
                self.eventWindowNumber = nil
                self.eventScreenPoint = nil
                moved()
            }
        }
    }

    func stop() {
        guard local != nil || global != nil else { return }
        if let local { NSEvent.removeMonitor(local) }
        if let global { NSEvent.removeMonitor(global) }
        local = nil
        global = nil
        eventWindowNumber = nil
        eventScreenPoint = nil
        window?.acceptsMouseMovedEvents = accepted
    }
}
