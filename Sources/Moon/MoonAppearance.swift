import AppKit
import SwiftUI

/// Shared contour for the sidebar, its content inset and its shadow.
enum SidebarSurface {
    static let radius: CGFloat = 18
    static func insets(onRight: Bool) -> EdgeInsets {
        EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
    }
}

extension EnvironmentValues {
    @Entry var moonWindowMaterial: WindowMaterial = .solid
    @Entry var moonSidebarGlass = false
    var moonWindowGlass: Bool { moonWindowMaterial.isGlass }
}

struct MoonWindowGround: View {
    let material: WindowMaterial
    let fullscreen: Bool
    let cards: Bool

    var body: some View {
        if fullscreen {
            Color.black
        } else {
            switch material {
            case .solid:
                cards ? Palette.frame : Palette.ground
            case .frosted:
                MoonGlassSurface()
            case .liquidGlass:
                MoonLiquidGlassSurface()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The desktop material supplies the backdrop for one native AppKit glass plane.
/// Keep the plane's edge outside the window so the native window contour is its perimeter.
struct MoonLiquidGlassSurface: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let surface = NSView()
        let backdrop = NSVisualEffectView()
        backdrop.material = .sidebar
        backdrop.blendingMode = .behindWindow
        backdrop.state = .followsWindowActiveState

        let glass = NSGlassEffectView()
        glass.style = .regular
        glass.cornerRadius = 0
        glass.contentView = NSView()

        backdrop.translatesAutoresizingMaskIntoConstraints = false
        glass.translatesAutoresizingMaskIntoConstraints = false
        surface.addSubview(backdrop)
        surface.addSubview(glass)
        NSLayoutConstraint.activate([
            backdrop.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            backdrop.topAnchor.constraint(equalTo: surface.topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: surface.bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: -30),
            glass.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: 30),
            glass.topAnchor.constraint(equalTo: surface.topAnchor, constant: -30),
            glass.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: 30),
        ])
        return surface
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

/// A single glass plane over the desktop's blurred colors, with an
/// appearance-aware tint to keep browser controls readable.
private struct MoonGlassSurface: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let reflectedLight = Color(red: 0.53, green: 0.64, blue: 0.81)

        Color.clear
            .glassEffect(.clear, in: Rectangle())
            .background {
                ZStack {
                    MoonDesktopBackdrop()
                    Palette.frame.opacity(dark ? 0.51 : 0.47)
                    RadialGradient(colors: [reflectedLight.opacity(dark ? 0.17 : 0.15), .clear],
                                   center: .topLeading, startRadius: 16, endRadius: 610)
                }
            }
            .overlay(dark ? Color.black.opacity(0.33) : Color.white.opacity(0.14))
            // Overscan the material so its refracting edge is outside the
            // window. The window's own contour is the only perimeter.
            .padding(-32)
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct MoonDesktopBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// The docked glass looks through the window to the desktop. SwiftUI glass
/// lets the sidebar that slides out refract the page it sits over.
struct SidebarLiquidGlass: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    let floating: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: floating ? SidebarSurface.radius : 0, style: .continuous)
        let dark = scheme == .dark
        // Keep bright pages and desktop windows readable through Dark
        // appearance without introducing a color cast.
        let opacity = dark ? 0.45 : 0.24
        let veil = (dark ? Color.black : Color.white)
            .opacity(contrast == .increased ? 0.83 : opacity)
        ZStack {
            if floating {
                shape.fill(.ultraThinMaterial)
                Color.clear.glassEffect(contrast == .increased ? .regular : .clear, in: shape)
            } else {
                DockedSidebarGlass(increasedContrast: contrast == .increased)
            }
            shape.fill(veil)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct DockedSidebarGlass: NSViewRepresentable {
    let increasedContrast: Bool

    func makeNSView(context: Context) -> Surface {
        Surface()
    }

    func updateNSView(_ surface: Surface, context: Context) {
        let style: NSGlassEffectView.Style = increasedContrast ? .regular : .clear
        if surface.glass.style != style { surface.glass.style = style }
    }

    final class Surface: NSView {
        let glass = NSGlassEffectView()

        init() {
            super.init(frame: .zero)
            // Diffuse the desktop once so that its text does not compete
            // with the tab labels. The HUD material still passes its colors.
            let backdrop = NSVisualEffectView(frame: bounds)
            backdrop.material = .hudWindow
            backdrop.blendingMode = .behindWindow
            backdrop.state = .active
            backdrop.autoresizingMask = [.width, .height]
            addSubview(backdrop)

            glass.cornerRadius = 0
            glass.contentView = NSView()
            glass.frame = bounds
            glass.autoresizingMask = [.width, .height]
            addSubview(glass)
        }

        required init?(coder: NSCoder) { nil }
    }
}

struct MoonWelcomeHeading: View {
    let privateMode: Bool
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: privateMode ? "hand.raised" : "moon.fill")
                .font(.system(size: 20, weight: .light))
            Text(privateMode ? "Private Browsing" : "Moon")
                .font(.system(size: 26, weight: .regular)).tracking(-0.7)
        }.foregroundStyle(Palette.ink)
    }
}

struct MoonWelcomeBookmarks: View {
    @ObservedObject var browser: Browser
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if browser.active?.shy == true {
                Text("This tab won’t appear in your history or saved session.")
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
            } else {
                ForEach(Array(browser.bookmarks.roots.filter { !$0.isFolder }.prefix(4))) { bookmark in
                    if let url = bookmark.address {
                        Button { browser.visit(url) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "bookmark").font(.system(size: 12)).foregroundStyle(Palette.muted)
                                Text(bookmark.label).font(.system(size: 13)).lineLimit(1)
                                Spacer()
                                Image(systemName: "arrow.up.right").font(.system(size: 10)).foregroundStyle(Palette.muted)
                            }.frame(height: 24).contentShape(Rectangle())
                        }.buttonStyle(.plain).foregroundStyle(Palette.ink)
                    }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MoonWelcomeShortcuts: View {
    var body: some View {
        HStack(spacing: 22) {
            Text("New tab  ⌘T")
            Text("Switch tabs  ⌃Tab")
            Text("Address  ⌘L")
        }.font(.system(size: 11)).foregroundStyle(Palette.muted).allowsHitTesting(false)
    }
}

