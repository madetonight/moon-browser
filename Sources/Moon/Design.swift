import SwiftUI
import AppKit

// Lifted from Office Inspiration, with the ground turned white: there the work
// floats on an off-white canvas, here the page *is* the ground and everything
// the browser draws has to get out of its way.
//
// Every colour is a pair — one for a light window, one for a dark — and
// resolves itself against whatever appearance the window has. The window
// takes its appearance from the app, and the app from Settings › Appearance:
// light, dark, or whatever the Mac is doing. Nothing else in the code knows
// which it is.
enum Palette {
    static var ground: Color { Color(nsColor: NS.ground) }
    static var ink: Color { Color(nsColor: NS.ink) }             // neutral-900 · neutral-100
    static var muted: Color { Color(nsColor: NS.muted) }         // neutral-500
    static var faint: Color { Color(nsColor: NS.faint) }         // neutral-300 · neutral-700
    static var hairline: Color { Color(nsColor: NS.hairline) }   // neutral-200 · neutral-800
    static var wash: Color { Color(nsColor: NS.wash) }           // the live tab
    /// The live pin: among squares that already wear a faint grey, the one
    /// you are on stands out from them as a live row does from the white.
    static var pinLive: Color { Color(nsColor: NS.pinLive) }
    static var hover: Color { Color(nsColor: NS.hover) }         // the one under the pointer
    /// Around the page's card, with the tabs down the side: the column, the
    /// bookmarks bar and the gaps share it, a touch off the page's white, so
    /// the card reads as one (see CardEdge).
    static var frame: Color { Color(nsColor: NS.frame) }
    /// The column's own greys, on that ground: the live tab, the one under the
    /// pointer, the resting pin squares and the live pin. The white column's
    /// wash, hover and pinLive all but vanished on it (Drice: the pins' squares
    /// and the open tab no longer showed), so these keep the same steps of
    /// contrast from the frame that those kept from the white.
    static var sideWash: Color { Color(nsColor: NS.sideWash) }
    static var sideHover: Color { Color(nsColor: NS.sideHover) }
    static var sideTile: Color { Color(nsColor: NS.sideTile) }
    static var sidePinLive: Color { Color(nsColor: NS.sidePinLive) }
    /// The only two that aren't grey: a connection nobody can read on the
    /// way, and one anybody can (see SiteCard.swift).
    static var accent: Color { Color(nsColor: NS.accent) }
    static let safe = Color(nsColor: NS.safe)           // green-700 · green-400
    static let unsafe = Color(nsColor: NS.unsafe)       // amber-700 · amber-400

    /// The same colours for the AppKit corners of the app — a text field's
    /// ink, a window's background — which want an NSColor and keep it.
    enum NS {
        static var ground: NSColor { ChromePalette.color(.ground, light: 1.0, dark: 0.11) }
        static var ink: NSColor { ChromePalette.color(.ink, light: 0.09, dark: 0.93) }
        static var muted: NSColor { ChromePalette.color(.muted, light: 0.55, dark: 0.58) }
        static var faint: NSColor { ChromePalette.color(.faint, light: 0.83, dark: 0.32) }
        static var hairline: NSColor { ChromePalette.color(.hairline, light: 0.91, dark: 0.20) }
        static var wash: NSColor { ChromePalette.color(.wash, light: 0.937, dark: 0.175) }
        static var pinLive: NSColor { ChromePalette.color(.pinLive, light: 0.90, dark: 0.21) }
        static var hover: NSColor { ChromePalette.color(.hover, light: 0.965, dark: 0.15) }
        static var frame: NSColor { ChromePalette.color(.frame, light: 0.955, dark: 0.075) }
        static var sideWash: NSColor { ChromePalette.color(.sideWash, light: 0.895, dark: 0.155) }
        static var sideHover: NSColor { ChromePalette.color(.sideHover, light: 0.915, dark: 0.13) }
        static var sideTile: NSColor { ChromePalette.color(.sideTile, light: 0.925, dark: 0.115) }
        static var sidePinLive: NSColor { ChromePalette.color(.sidePinLive, light: 0.86, dark: 0.19) }
        /// The resting traffic lights, drawn by hand when the app is behind.
        static var resting: NSColor { ChromePalette.color(.resting, light: 0.80, dark: 0.30) }
        static var accent: NSColor { ChromePalette.color(.accent, light: 0.09, dark: 0.93) }
        static let safe = tint(light: (0.08, 0.50, 0.24), dark: (0.29, 0.87, 0.50))
        static let unsafe = tint(light: (0.71, 0.33, 0.04), dark: (0.98, 0.75, 0.14))

        private static func tint(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
            NSColor(name: nil) { appearance in
                let c = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
                return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
            }
        }

        private static func pair(_ light: CGFloat, _ dark: CGFloat) -> NSColor {
            NSColor(name: nil) { appearance in
                let dim = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return NSColor(white: dim ? dark : light, alpha: 1)
            }
        }
    }
}

/// The greys of the column's rows, pins and buttons, for the ground they lie
/// on: the white's (the strip, a panel, the column with the page edge to
/// edge) or the window's beside the page's card, set by the column for
/// what is in it (see SideBar.onFrame). Read through the environment, so a
/// row, a pin or a door is the same view on either ground.
struct Greys {
    let wash: Color
    let hover: Color
    let tile: Color
    let pinLive: Color
    private var glassInk: Color? = nil
    private var glassSecondary: Color? = nil

    var ink: Color { glassInk ?? Palette.ink }
    var secondary: Color { glassSecondary ?? Palette.muted }
    var isGlass: Bool { glassInk != nil }

    static let white = Greys(wash: Palette.wash, hover: Palette.hover,
                             tile: Palette.wash.opacity(0.55), pinLive: Palette.pinLive)
    static let frame = Greys(wash: Palette.sideWash, hover: Palette.sideHover,
                             tile: Palette.sideTile, pinLive: Palette.sidePinLive)

    static func glass(dark: Bool, colors: ChromeColors) -> Greys {
        let ink = NSColor(srgbRed: dark ? 0.95 : 0.10, green: dark ? 0.97 : 0.14,
                          blue: dark ? 1 : 0.21, alpha: 1)
        let secondary = NSColor(srgbRed: dark ? 0.83 : 0.20, green: dark ? 0.87 : 0.24,
                                blue: dark ? 0.94 : 0.32, alpha: 1)
        let custom = colors.enabled ? ChromeColorSet.color((dark ? colors.dark : colors.light).text) : nil
        func foreground(_ base: NSColor) -> Color {
            // Keep the custom hue as a hint without letting it match a bright
            // or dark section of the glass.
            Color(nsColor: custom.flatMap { base.blended(withFraction: 0.10, of: $0) } ?? base)
        }
        let light = dark ? Color.white : Color(red: 0.10, green: 0.22, blue: 0.42)
        return Greys(wash: light.opacity(0.14),
                     hover: light.opacity(dark ? 0.10 : 0.08),
                     tile: light.opacity(dark ? 0.08 : 0.07),
                     pinLive: light.opacity(dark ? 0.19 : 0.15),
                     glassInk: foreground(ink), glassSecondary: foreground(secondary))
    }
}

private struct GreysKey: EnvironmentKey {
    static let defaultValue = Greys.white
}

extension EnvironmentValues {
    var greys: Greys {
        get { self[GreysKey.self] }
        set { self[GreysKey.self] = newValue }
    }
}

/// Light, dark, or the Mac's own — the one choice that colours everything.
enum Look: String, CaseIterable, Identifiable {
    case light, dark, system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        case .system: return "System"
        }
    }

    /// What the app is told to be. Nothing, for "system": the app then
    /// follows the Mac, and changes with it.
    var appearance: NSAppearance? {
        switch self {
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        case .system: return nil
        }
    }

    /// Set on the app rather than on the window, so every panel, alert and
    /// sheet — and every page, which follows the window it is in — agrees.
    ///
    /// Never from inside whatever is happening when it is asked for: the
    /// switch in Settings changes it from within an animation, over a panel
    /// in transition, and re-skinning every window in the middle of that is
    /// how a window ends up with a layer that takes clicks and shows
    /// nothing. The next turn of the run loop is soon enough.
    func apply() {
        let wanted = appearance
        DispatchQueue.main.async {
            guard NSApp.appearance !== wanted, NSApp.appearance?.name != wanted?.name else { return }
            NSApp.appearance = wanted
        }
    }
}

enum Metrics {
    /// The tab strip. The window's title bar is grown to match it so the
    /// traffic lights come down with the tabs — otherwise giving the row room
    /// to breathe just leaves it sitting below three buttons it used to line
    /// up with.
    static let strip: CGFloat = 52
    /// With the tabs down the side the page is a card: this far from the
    /// window's edges (and from the column, folded away), and its corners
    /// this round.
    static let cardGap: CGFloat = 8
    static let cardRadius: CGFloat = 10
    /// Where the first tab starts. The traffic lights run from 19 to 79 —
    /// measured, not guessed — so this leaves them the same air on their right
    /// that the window gives them on their left.
    static let lights: CGFloat = 100
    /// Back, forward and reload, at the far end of the row beside the
    /// bookmarks: three doors and the air before the next one.
    static let helm: CGFloat = 3 * 26 + 2 * 2 + 8
    /// The same three doors again, in the sidebar, where they sit right of
    /// the lights instead. The column already has 10 of horizontal padding
    /// of its own before this even starts. 72 put the back door's box 3
    /// points from the zoom button and its chevron 12, "a little tight"
    /// (feedback, 22 Oct 2026): at 80 the chevron is 20 points clear of the
    /// lights, about the 19 the window leaves on their left, as a toolbar's
    /// first item sits in Safari. A column too narrow for that gives back
    /// what it must (SideBar.lights), down to where it was.
    static let sideLights: CGFloat = 80
    /// The three doors' own width, without the air after them.
    static let helmDoors: CGFloat = 3 * 26 + 2 * 4
    /// The band left at the top when there is no strip: just enough for the
    /// traffic lights to sit in, and nothing else.
    static let bare: CGFloat = 34
    /// Tabs are a fixed width rather than the width of their titles, so the
    /// cross always lands in the same place and the row never rearranges
    /// itself while you read it. They give way when there are too many:
    /// narrower than tabTitled they show their site's mark alone, and they
    /// stop at tabMinWidth, the mark and its air. Past that the row scrolls,
    /// inside its own edges.
    static let tabWidth: CGFloat = 186
    static let tabTitled: CGFloat = 80
    static let tabMinWidth: CGFloat = 36
    static let tabGap: CGFloat = 2
    /// A pinned tab is a square the height of the row, holding one letter.
    static let pinWidth: CGFloat = 30
    /// The square at the end of the row that opens a new page.
    static let plusWidth: CGFloat = 30
    /// The address field, in both the places it shows up.
    static let fieldWidth: CGFloat = 560
    /// The column of titles down the left, in the way that has one.
    static let side: CGFloat = 232
    static let sideMin: CGFloat = 176
    static let sideMax: CGFloat = 440
}

/// The handle on an edge that pulls: the column's, the side panel's and the
/// one between two pages in Split View. Not a line the edge's whole height —
/// a short pill in the middle of it, as macOS and iPadOS draw theirs, that
/// grows a little and darkens under the pointer and while it is held. What
/// takes the pointer is still the whole edge; only the drawing is small.
enum Grip {
    static let width: CGFloat = 4
    /// Its length at rest, and under the pointer or held.
    static let rest: CGFloat = 28
    static let lit: CGFloat = 40
}

/// The pill itself (see Grip). `resting`: drawn, faint, before the pointer
/// comes; otherwise it is only there once the pointer is on the edge.
struct EdgeGrip: View {
    let lit: Bool
    var resting = false

    var body: some View {
        Capsule(style: .continuous)
            .fill(lit ? Palette.muted : Palette.faint)
            .frame(width: Grip.width, height: lit ? Grip.lit : Grip.rest)
            .opacity(lit || resting ? 1 : 0)
            .animation(Motion.quick, value: lit)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// One spring for anything that moves between two places, one for anything that
// arrives or leaves. Using the same two everywhere is most of why a thing feels
// like a single piece of software rather than a pile of views.
// When macOS Reduce Motion is on in System Settings, transitions become
// immediate so the interface does not jump or slide.
enum Motion {
    /// Whether interface transitions should be immediate, following the
    /// Mac's own accessibility setting.
    static var reduced: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// Whether the Mac is short of power: Low Power Mode is on, or it is hot
    /// enough that macOS is holding its processors back. Then the two springs
    /// below become a short ease-out. A spring keeps moving long after it
    /// looks done: glide takes about 0.5 s to settle, 30 frames that SwiftUI
    /// works out one by one on the main thread, which is the thread a busy or
    /// slowed Mac takes time from first, and every frame it misses shows as a
    /// stutter. 0.16 s is 10 frames, and is over before a missed one shows.
    /// Read at the moment something moves, so it follows the switch at once.
    /// Only once it is turned on in Settings › General (Preferences.lightMotion).
    static var light: Bool {
        guard Store.settings.bool(forKey: lightKey) else { return false }
        let info = ProcessInfo.processInfo
        return info.isLowPowerModeEnabled || info.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }

    nonisolated static let lightKey = "motion.light"

    static var glide: Animation? {
        reduced ? nil : light ? .easeOut(duration: 0.16) : .spring(response: 0.34, dampingFraction: 0.82)
    }

    static var settle: Animation? {
        reduced ? nil : light ? .easeOut(duration: 0.16) : .spring(response: 0.30, dampingFraction: 0.86)
    }

    static var quick: Animation? {
        reduced ? nil : .easeOut(duration: 0.14)
    }

    /// A short, bounded settle from the finger's current position.
    static func spacePaging(remaining: CGFloat) -> Animation? {
        guard !reduced else { return nil }
        let duration = 0.14 + 0.14 * min(Double(remaining), 1)
        return .timingCurve(0.24, 0.76, 0.26, 1, duration: light ? min(0.18, duration) : duration)
    }

    /// How far a tab gives while it is pressed (see Give): enough to feel
    /// under the pointer, about 3 points on a pill and 7 on a column row.
    static let give: CGFloat = 0.97

    /// A bounded ease-out: no spring tail or overshoot on rapid reversals.
    /// The sidebar and native window buttons use the identical curve.
    static let foldCurve: (Swift.Float, Swift.Float, Swift.Float, Swift.Float) = (0.2, 0.85, 0.25, 1)
    static func foldDuration(out: Bool) -> Double { out ? 0.14 : 0.12 }

    static func folding(out: Bool) -> Animation? {
        let c = foldCurve
        return reduced ? nil : .timingCurve(Double(c.0), Double(c.1), Double(c.2), Double(c.3), duration: foldDuration(out: out))
    }
}

/// The same Moon artwork used by the installed application and the Dock.
@MainActor
struct MoonBrandIcon: View {
    private static let artwork: NSImage = {
        if let url = Bundle.main.url(forResource: "Moon", withExtension: "icns"),
           let image = NSImage(contentsOf: url) { return image }
        return NSImage(systemSymbolName: "moon.fill", accessibilityDescription: nil) ?? NSImage()
    }()

    var body: some View {
        Image(nsImage: Self.artwork)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .accessibilityHidden(true)
    }
}

/// Wrong address, said without a dialog: the field shivers and stops.
struct Shake: GeometryEffect {
    var travel: CGFloat

    var animatableData: CGFloat {
        get { travel }
        set { travel = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        guard !Motion.reduced else { return ProjectionTransform(.identity) }
        // Three there-and-backs, tapering to nothing, so it settles rather than
        // stopping mid-swing.
        let decay = 1 - travel
        return ProjectionTransform(
            CGAffineTransform(translationX: sin(travel * .pi * 6) * 7 * decay, y: 0)
        )
    }
}

extension View {
    /// What a popover holds, on the ground colour. From macOS 26 a popover
    /// clips what it holds to its own rounded glass; before, an opaque
    /// background was drawn out to the content's square edges, past the
    /// popover's rounded corners (macOS 15, by email). There the popover is
    /// handed the colour and fills its own shape with it, arrow included.
    /// `card`: drawn as its own rounded card, with an edge, on macOS 26.
    func popoverGround(card: Bool = false) -> some View {
        modifier(PopoverGround(card: card))
    }
}

private struct PopoverGround: ViewModifier {
    let card: Bool

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            if card {
                content
                    .background(Palette.ground)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
            } else {
                content.background(Palette.ground)
            }
        } else {
            content.presentationBackground(Palette.ground)
        }
    }
}

/// The page as a card in the window, with the tabs down the side: round
/// corners, a hairline edge and a soft shadow under it. The shadow is drawn
/// by a shape behind the page, never by the page's own layers, which would
/// make WebKit's drawing go through it; the page's view is rounded by its own
/// layer as well (see StageView), since a web view is AppKit's and a clip of
/// SwiftUI's is not always carried down to it. Two pages side by side are a
/// card each, drawn by the stage that holds them (see PaneStage).
struct CardEdge: ViewModifier {
    let on: Bool

    // One shape of view, on or off: a page whose view were rebuilt as the
    // card comes and goes (the tabs across the top, a video taking the
    // screen) would be handed to a new stage just as WebKit takes it to its
    // full screen window. Off, the clip reaches far past the page and cuts
    // nothing, and the edge and shadow are clear.
    func body(content: Content) -> some View {
        content
            .clipShape(CardShape(on: on))
            .background {
                CardShape(on: on)
                    .fill(on ? Palette.ground : .clear)
                    .shadow(color: .black.opacity(on ? CardEdge.shadow : 0), radius: 6, y: 1)
            }
            .overlay {
                CardShape(on: on)
                    .strokeBorder(Color.primary.opacity(on ? CardEdge.edge : 0), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }

    /// How dark the shadow and the edge are, for the stage's own cards too.
    static let shadow: Double = 0.07
    static let edge: Double = 0.08
}

/// The card's outline: round at its corners, or, off, a rectangle reaching
/// far past the page on every side.
private struct CardShape: InsettableShape {
    let on: Bool
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        guard on else { return Path(rect.insetBy(dx: -10_000, dy: -10_000)) }
        return RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
            .path(in: rect.insetBy(dx: inset, dy: inset))
    }

    func inset(by amount: CGFloat) -> CardShape {
        var shape = self
        shape.inset += amount
        return shape
    }
}
