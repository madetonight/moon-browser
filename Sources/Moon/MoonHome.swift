import SwiftUI

/// Keeps the animated background separate from the interactive home content.
struct MoonNightSky<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            MoonSkyBackdrop()
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            content
        }
    }
}

private struct MoonSkyBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animating = false

    private let midnight = Color(red: 0.017, green: 0.026, blue: 0.070)

    var body: some View {
        ZStack {
            midnight
            MoonSkyClouds()
                .padding(-38)
                .modifier(MoonStarOrbit(turn: animating ? 1 : 0, near: false))
                .animation(orbit(duration: 81), value: animating)
                .opacity(animating ? 1 : 0.74)
                .animation(animating ? .easeInOut(duration: 12).repeatForever() : nil, value: animating)
            stars(near: false)
            stars(near: true)
            RadialGradient(colors: [midnight.opacity(0.60), .clear],
                           center: .center, startRadius: 45, endRadius: 310)
            LinearGradient(colors: [.clear, midnight.opacity(0.9)],
                           startPoint: .init(x: 0.5, y: 0.64), endPoint: .bottom)
        }
        .clipped()
        .onChange(of: reduceMotion, initial: true) { _, reduced in animating = !reduced }
    }

    private func orbit(duration: TimeInterval) -> Animation? {
        animating ? .linear(duration: duration).repeatForever(autoreverses: false) : nil
    }

    private func stars(near: Bool) -> some View {
        StarLayer(near: near, animating: animating)
            .padding(.horizontal, -MoonStarOrbit.horizontalRadius(near: near))
            .padding(.vertical, -MoonStarOrbit.verticalRadius(near: near))
            .modifier(MoonStarOrbit(turn: animating ? 1 : 0, near: near))
            .animation(orbit(duration: near ? 43 : 97), value: animating)
    }
}

/// A translation around a closed ellipse. Both position and direction
/// repeat at the end of each revolution.
struct MoonStarOrbit: GeometryEffect {
    var turn: CGFloat
    let near: Bool

    var animatableData: CGFloat {
        get { turn }
        set { turn = newValue }
    }

    static func horizontalRadius(near: Bool) -> CGFloat { near ? 94 : 38 }
    static func verticalRadius(near: Bool) -> CGFloat { near ? 42 : 21 }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let angle = CGFloat.pi * ((near ? 0.45 : 0.73) + turn * (near ? 2 : -2))
        let x = cos(angle) * Self.horizontalRadius(near: near)
        let y = sin(angle) * Self.verticalRadius(near: near)
        return ProjectionTransform(CGAffineTransform(translationX: x, y: y))
    }
}

private struct MoonSkyClouds: View {
    var body: some View {
        Canvas { context, size in
            // Overlapping soft bands keep the light irregular and leave a dark pocket for search.
            func cloud(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat,
                       _ angle: Double, _ color: Color, _ strength: Double) {
                var layer = context
                layer.translateBy(x: x * size.width, y: y * size.height)
                layer.rotate(by: .degrees(angle))
                layer.scaleBy(x: width * size.width, y: height * size.height)
                layer.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
                           with: .radialGradient(Gradient(stops: [
                            .init(color: color.opacity(strength), location: 0),
                            .init(color: color.opacity(strength * 0.34), location: 0.53),
                            .init(color: color.opacity(0), location: 1)
                           ]), center: .zero, startRadius: 0, endRadius: 1))
            }

            let cobalt = Color(red: 0.15, green: 0.30, blue: 0.70)
            let iris = Color(red: 0.33, green: 0.24, blue: 0.65)
            let ice = Color(red: 0.33, green: 0.68, blue: 0.86)
            cloud(0.56, 0.12, 0.59, 0.29, -11, iris, 0.19)
            cloud(0.43, 0.47, 0.76, 0.29, -24, cobalt, 0.50)
            cloud(0.20, 0.60, 0.42, 0.19, -32, iris, 0.47)
            cloud(0.77, 0.27, 0.42, 0.22, -24, cobalt, 0.52)
            cloud(0.85, 0.19, 0.29, 0.095, -18, ice, 0.39)
            cloud(0.66, 0.25, 0.29, 0.066, -29, iris, 0.44)
            cloud(0.16, 0.62, 0.27, 0.082, -34, ice, 0.26)
            cloud(0.24, 0.54, 0.20, 0.050, -30, cobalt, 0.53)
            cloud(0.79, 0.23, 0.19, 0.032, -17, ice, 0.21)
            cloud(0.91, 0.61, 0.33, 0.15, -28, iris, 0.16)
        }
    }
}

private struct StarLayer: View {
    private struct Star {
        let x: CGFloat
        let y: CGFloat
        let diameter: CGFloat
        let opacity: Double
        let warm: Bool
    }

    let near: Bool
    let animating: Bool
    private static let distant = field(count: 280, seed: 87, near: false)
    private static let bright = field(count: 58, seed: 521, near: true)
    private static let coolWhite = Color(red: 0.76, green: 0.86, blue: 1)
    private static let warmWhite = Color(red: 1, green: 0.88, blue: 0.80)

    private static func field(count: Int, seed: UInt64, near: Bool) -> [Star] {
        var state = seed
        func sample() -> Double {
            state = state &* 2_862_933_555_777_941_757 &+ 3_037_000_493
            return Double(state >> 40) / 16_777_216
        }
        return (0..<count).compactMap { index in
            let x = sample()
            let y = sample()
            let scatter = sample()
            let inBand = !near && index >= 112
            let height = inBand ? 0.76 - 0.57 * x + (y + scatter - 1) * 0.25 : y
            let diameter = (near ? 1.05 : 0.71) + sample() * (near ? 2.15 : 1.02)
            let opacity = (near ? 0.42 : 0.23) + sample() * (near ? 0.53 : 0.49)
            let warm = sample() < 0.20
            guard (0...1).contains(height) else { return nil }
            return Star(x: x, y: height, diameter: diameter, opacity: opacity, warm: warm)
        }
    }

    var body: some View {
        Canvas { context, size in
            for star in near ? Self.bright : Self.distant {
                let center = CGPoint(x: star.x * size.width, y: star.y * size.height)
                let r = star.diameter / 2
                let color = star.warm ? Self.warmWhite : Self.coolWhite
                if near && star.diameter > 1.9 {
                    let halo = r * 5
                    context.fill(Path(ellipseIn: CGRect(x: center.x - halo, y: center.y - halo,
                                                        width: halo * 2, height: halo * 2)),
                                 with: .radialGradient(Gradient(colors: [color.opacity(star.opacity * 0.60), .clear]),
                                                       center: center, startRadius: 0, endRadius: halo))
                }
                context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                             with: .color(color.opacity(star.opacity)))
            }
        }
        .overlay {
            if near {
                GeometryReader { geometry in
                    ForEach(Self.glints, id: \.self) { index in
                        let star = Self.bright[index]
                        DiamondGlint()
                            .fill(star.warm ? Self.warmWhite : Self.coolWhite)
                            .frame(width: star.diameter * 4.4, height: star.diameter * 5.7)
                            .opacity(animating ? 0.83 : 0.23)
                            .animation(animating ? .easeInOut(duration: 3.6 + Double(index % 7) * 0.8)
                                .repeatForever().delay(Double(index % 5) * 0.7) : nil, value: animating)
                            .position(x: star.x * geometry.size.width, y: star.y * geometry.size.height)
                    }
                }
            }
        }
    }

    private static let glints = bright.indices.sorted { bright[$0].diameter > bright[$1].diameter }.prefix(7)
}

private struct DiamondGlint: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.midX, y = rect.midY
        let inset = min(rect.width, rect.height) * 0.10
        return Path { path in
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: y), control: CGPoint(x: x + inset, y: y - inset))
            path.addQuadCurve(to: CGPoint(x: x, y: rect.maxY), control: CGPoint(x: x + inset, y: y + inset))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: y), control: CGPoint(x: x - inset, y: y + inset))
            path.addQuadCurve(to: CGPoint(x: x, y: rect.minY), control: CGPoint(x: x - inset, y: y - inset))
            path.closeSubpath()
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
