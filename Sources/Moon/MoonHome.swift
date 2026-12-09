import SwiftUI

/// Two star layers drift independently and respond to the pointer.
struct MoonNightSky<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive
    @State private var pointer = CGPoint.zero
    @State private var drifting = false
    @ViewBuilder let content: Content

    private var allowsMotion: Bool { appearsActive && !reduceMotion }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                sky(width: geometry.size.width)
                    .clipped()
                    .animation(.easeOut(duration: 0.24), value: pointer)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                content
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                guard allowsMotion, case .active(let point) = phase else {
                    if pointer != .zero { pointer = .zero }
                    return
                }
                let x = min(max(point.x / max(1, geometry.size.width), 0), 1) - 0.5
                let y = min(max(point.y / max(1, geometry.size.height), 0), 1) - 0.5
                let next = CGPoint(x: (x * 64).rounded() / 64, y: (y * 64).rounded() / 64)
                if pointer != next { pointer = next }
            }
            .onChange(of: allowsMotion, initial: true) { _, allowed in
                drifting = allowed
                if !allowed { pointer = .zero }
            }
        }
    }

    private func sky(width: CGFloat) -> some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.026, green: 0.039, blue: 0.078),
                         Color(red: 0.065, green: 0.094, blue: 0.17),
                         Color(red: 0.047, green: 0.067, blue: 0.12)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color(red: 0.25, green: 0.34, blue: 0.58).opacity(0.29), .clear],
                           center: UnitPoint(x: 0.56 + pointer.x * 0.10, y: 0.27 + pointer.y * 0.10),
                           startRadius: 0, endRadius: width * 0.59)
            RadialGradient(colors: [Color(red: 0.28, green: 0.20, blue: 0.44).opacity(0.22), .clear],
                           center: UnitPoint(x: 0.16, y: 0.91), startRadius: 0,
                           endRadius: width * 0.55)
            stars(near: false).offset(x: pointer.x * 9, y: pointer.y * 8)
            stars(near: true).offset(x: pointer.x * 22, y: pointer.y * 18)
        }
    }

    private func stars(near: Bool) -> some View {
        // Move the drawn layer as a whole. Overscan keeps stars at the edges
        // while separate horizontal and vertical timings soften the turns.
        StarLayer(near: near)
            .padding(-44)
            .offset(x: drifting ? (near ? 28 : -19) : 0)
            .animation(drifting ? .easeInOut(duration: near ? 27 : 43).repeatForever(autoreverses: true) : nil,
                       value: drifting)
            .offset(y: drifting ? (near ? -19 : 11) : 0)
            .animation(drifting ? .easeInOut(duration: near ? 38 : 57).repeatForever(autoreverses: true) : nil,
                       value: drifting)
    }
}

private struct StarLayer: View {
    private struct Star {
        let x: CGFloat
        let y: CGFloat
        let diameter: CGFloat
        let opacity: Double
    }

    let near: Bool
    private static let distant = field(count: 118, seed: 87, near: false)
    private static let bright = field(count: 29, seed: 521, near: true)

    private static func field(count: Int, seed: UInt64, near: Bool) -> [Star] {
        var state = seed
        func sample() -> Double {
            state = state &* 2_862_933_555_777_941_757 &+ 3_037_000_493
            return Double(state >> 40) / 16_777_216
        }
        return (0..<count).map { _ in
            Star(x: sample(), y: sample(), diameter: 0.65 + sample() * (near ? 1.75 : 0.70),
                 opacity: (near ? 0.33 : 0.10) + sample() * (near ? 0.41 : 0.30))
        }
    }

    var body: some View {
        Canvas { context, size in
            let stars = near ? Self.bright : Self.distant
            for star in stars {
                let x = star.x * size.width, y = star.y * size.height
                let r = star.diameter / 2
                let color = Color(red: 0.79, green: 0.86, blue: 1).opacity(star.opacity)
                if star.diameter > 2.22 {
                    let reach = r * 2.9
                    let glint = Path { path in
                        path.move(to: CGPoint(x: x, y: y - reach))
                        path.addQuadCurve(to: CGPoint(x: x + reach, y: y), control: CGPoint(x: x + r * 0.4, y: y - r * 0.5))
                        path.addQuadCurve(to: CGPoint(x: x, y: y + reach), control: CGPoint(x: x + r * 0.4, y: y + r * 0.5))
                        path.addQuadCurve(to: CGPoint(x: x - reach, y: y), control: CGPoint(x: x - r * 0.4, y: y + r * 0.5))
                        path.addQuadCurve(to: CGPoint(x: x, y: y - reach), control: CGPoint(x: x - r * 0.4, y: y - r * 0.5))
                        path.closeSubpath()
                    }
                    context.fill(glint, with: .color(color.opacity(0.55)))
                }
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                             with: .color(color))
            }
        }
    }
}

struct MoonHomeMark: View {
    var body: some View {
        VStack(spacing: 13) {
            Circle()
                .fill(RadialGradient(
                    colors: [Color(white: 0.99), Color(red: 0.76, green: 0.84, blue: 0.98),
                             Color(red: 0.37, green: 0.48, blue: 0.69), Color(red: 0.19, green: 0.26, blue: 0.45)],
                    center: UnitPoint(x: 0.31, y: 0.28), startRadius: 4, endRadius: 47))
                .overlay {
                    Circle().strokeBorder(.white.opacity(0.21), lineWidth: 1)
                }
                .frame(width: 53, height: 53)
                .shadow(color: Color(red: 0.44, green: 0.61, blue: 1).opacity(0.55), radius: 23)
                .accessibilityHidden(true)
            Text("Moon")
                .font(.system(size: 28, weight: .light))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.90))
                .accessibilityAddTraits(.isHeader)
        }
    }
}

struct MoonHomeSite: Identifiable, Equatable {
    let url: URL
    let name: String
    var id: URL { url }

    static let starter = [
        MoonHomeSite(url: URL(string: "https://www.youtube.com/")!, name: "YouTube"),
        MoonHomeSite(url: URL(string: "https://www.wikipedia.org/")!, name: "Wikipedia"),
        MoonHomeSite(url: URL(string: "https://www.apple.com/")!, name: "Apple"),
        MoonHomeSite(url: URL(string: "https://www.google.com/")!, name: "Google"),
    ]

    static func choose(bookmarks: [Bookmark], recent: [History.Trace]) -> [Self] {
        let saved = bookmarks.compactMap { mark in mark.address.map { Self(url: $0, name: mark.label) } }
        let visited = recent.compactMap { trace -> Self? in
            guard var origin = URLComponents(url: trace.url, resolvingAgainstBaseURL: false),
                  let host = origin.host, origin.user == nil, origin.password == nil else { return nil }
            origin.path = "/"
            origin.query = nil
            origin.fragment = nil
            guard let url = origin.url else { return nil }
            let name = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            return Self(url: url, name: name)
        }
        var seen: Set<String> = []
        var sites: [Self] = []
        for site in saved + visited + starter {
            guard let host = site.url.host()?.lowercased(), site.url.user == nil, site.url.password == nil,
                  site.url.scheme == "https" || site.url.scheme == "http" else { continue }
            let name = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            guard seen.insert(name).inserted else { continue }
            sites.append(site)
            if sites.count == 4 { break }
        }
        return sites
    }
}

struct MoonHomeSites: View {
    @ObservedObject var bookmarks: Bookmarks
    let history: History
    let visit: (URL) -> Void

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 12) {
                ForEach(MoonHomeSite.choose(bookmarks: bookmarks.roots, recent: history.recent())) { site in
                    MoonHomeSiteButton(site: site) { visit(site.url) }
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Suggested websites")
    }
}

private struct MoonHomeSiteButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hovering = false
    let site: MoonHomeSite
    let visit: () -> Void

    var body: some View {
        Button(action: visit) {
            let shape = RoundedRectangle(cornerRadius: 16)
            let face = icon
                .frame(width: 24, height: 24)
                .frame(width: 48, height: 48)
                .contentShape(shape)
            if reduceTransparency {
                face.background(hovering ? Color(red: 0.23, green: 0.29, blue: 0.41)
                                         : Color(red: 0.15, green: 0.19, blue: 0.29), in: shape)
            } else {
                let glass: Glass = contrast == .increased ? .regular : .clear
                face.glassEffect(glass.tint(Color(red: 0.30, green: 0.40, blue: 0.63).opacity(0.16)).interactive(), in: shape)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.85))
        .offset(y: hovering && !reduceMotion ? -1 : 0)
        .onHover { hovering = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: hovering)
        .accessibilityLabel(Text(verbatim: site.name))
        .help(site.name)
    }

    @ViewBuilder private var icon: some View {
        if let image = Favicons.shared.cached(for: site.url) {
            Image(nsImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 5))
        } else {
            // Familiar marks for the starter sites, with a monogram until
            // Moon has a saved favicon for any other site.
            switch site.url.host() {
            case "www.apple.com":
                Image(systemName: "apple.logo").font(.system(size: 22))
            case "www.youtube.com":
                Image(systemName: "play.rectangle.fill").font(.system(size: 23)).foregroundStyle(.red)
            case "www.wikipedia.org":
                Text("W").font(.system(size: 22, design: .serif))
            case "www.google.com":
                Text("G").font(.system(size: 21, weight: .semibold)).foregroundStyle(.blue)
            default:
                Text(site.name.prefix(1).uppercased()).font(.system(size: 18, weight: .semibold))
            }
        }
    }
}
