import AppKit
import SwiftUI

/// Artwork for the tour. The browser previews use SwiftUI so they stay crisp
/// at either window size, and the cover is a single compressed local image.
struct WelcomeIllustration: View {
    let chapter: WelcomeChapter
    let sidebar: Bool

    private static let cover: NSImage? = Bundle.main.url(forResource: "Moon-Welcome", withExtension: "jpg")
        .flatMap { NSImage(contentsOf: $0) }

    private var accent: Color {
        switch chapter {
        case .welcome: Color(red: 0.31, green: 0.57, blue: 1)
        case .workspace: Color(red: 0.38, green: 0.54, blue: 1)
        case .tools: Color(red: 0.42, green: 0.82, blue: 0.92)
        case .privacy: Color(red: 0.67, green: 0.56, blue: 1)
        case .ready: Color(red: 0.45, green: 0.72, blue: 1)
        }
    }

    var body: some View {
        GeometryReader { space in
            let shape = RoundedRectangle(cornerRadius: 23, style: .continuous)
            ZStack {
                LinearGradient(colors: [Color(red: 0.035, green: 0.055, blue: 0.12), .black],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if chapter == .welcome, let image = Self.cover {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: space.size.width, height: space.size.height)
                } else {
                    backdrop
                    let inset: CGFloat = space.size.height < 250 ? 18 : 30
                    scene
                        .frame(maxWidth: 362, maxHeight: 258)
                        .padding(inset)
                }
            }
            .frame(width: space.size.width, height: space.size.height)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.12), lineWidth: 1) }
        }
    }

    private var backdrop: some View {
        ZStack {
            RadialGradient(colors: [accent.opacity(0.34), .clear], center: .bottomTrailing,
                           startRadius: 0, endRadius: 360)
            Canvas { context, size in
                for index in 0..<32 {
                    let x = size.width * CGFloat((index * 127 + 23) % 349) / 349
                    let y = size.height * CGFloat((index * 113 + 37) % 241) / 241
                    let dot: CGFloat = index.isMultiple(of: 7) ? 2 : 1
                    let point = CGRect(x: x, y: y, width: dot, height: dot)
                    context.fill(Path(ellipseIn: point), with: .color(.white.opacity(index.isMultiple(of: 4) ? 0.41 : 0.19)))
                }
            }
        }
    }

    @ViewBuilder
    private var scene: some View {
        switch chapter {
        case .welcome:
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [.white, accent, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 155, height: 155)
                    .shadow(color: accent.opacity(0.7), radius: 30)
                Ellipse().strokeBorder(.white.opacity(0.26), lineWidth: 1)
                    .frame(width: 224, height: 67)
                    .rotationEffect(.degrees(-21))
            }
        case .workspace: workspace
        case .tools: tools
        case .privacy: privacy
        case .ready: migration
        }
    }

    private var workspace: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                ForEach([Color(red: 0.99, green: 0.40, blue: 0.38), Color(red: 1, green: 0.77, blue: 0.34), Color(red: 0.37, green: 0.83, blue: 0.48)], id: \.self) { tone in
                    Circle().fill(tone).frame(width: 7, height: 7)
                }
                Spacer(minLength: 12)
                Image(systemName: "rectangle.split.2x1").font(.system(size: 12, weight: .medium))
                    .foregroundStyle(accent)
            }
            .padding(.horizontal, 13)
            .frame(height: 32)
            HStack(spacing: 5) {
                if sidebar {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Reading", systemImage: "folder.fill")
                        Label("Journal", systemImage: "doc.text")
                        Spacer(minLength: 4)
                        HStack(spacing: 4) {
                            Circle().fill(accent).frame(width: 5, height: 5)
                            Circle().strokeBorder(.white.opacity(0.4)).frame(width: 5, height: 5)
                        }
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .padding(8)
                }
                samplePage("Reading", offset: false)
                samplePage("Notes", offset: true)
            }
            .padding(6)
        }
        .background(.black.opacity(0.52), in: RoundedRectangle(cornerRadius: 15))
        .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.18)) }
    }

    private func samplePage(_ title: String, offset: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: [accent.opacity(offset ? 0.26 : 0.58), .white.opacity(0.07)],
                                     startPoint: .bottomLeading, endPoint: .topTrailing))
                .frame(minHeight: 30)
            Text(title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
            ForEach(0..<2, id: \.self) { n in
                Capsule().fill(.white.opacity(0.17)).frame(height: 3).padding(.trailing, CGFloat(n * 14))
            }
        }
        .padding(8)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
    }

    private var tools: some View {
        VStack(spacing: 8) {
            toolRow("translate", "Translate", "English → Español")
            toolRow("sparkles", "Orbit", "Browsing activity")
            toolRow("waveform", "Nebula", "Hold to speak")
        }
        .frame(maxWidth: 290)
    }

    private func toolRow(_ icon: String, _ title: String, _ cue: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon).font(.system(size: 15, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 34, height: 33)
                .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
            Text(title).font(.system(size: 13, weight: .semibold))
            Spacer(minLength: 6)
            Text(cue).font(.system(size: 11)).foregroundStyle(.white.opacity(0.68)).lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .foregroundStyle(.white)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.13)) }
    }

    private var privacy: some View {
        VStack(spacing: 13) {
            ZStack {
                Circle().strokeBorder(accent.opacity(0.20)).frame(width: 104, height: 104)
                Circle().fill(accent.opacity(0.12)).frame(width: 83, height: 83)
                Image(systemName: "eye.slash.fill")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(.white, accent)
            }
            Text("Ghost window").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
            Text("⇧⌘N").font(.system(size: 11, weight: .medium, design: .monospaced))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .foregroundStyle(.white.opacity(0.8))
                .background(.white.opacity(0.10), in: Capsule())
        }
    }

    private var migration: some View {
        HStack(spacing: 13) {
            migrationTile("bookmark.fill", label: "Bookmarks")
            Image(systemName: "arrow.right").font(.system(size: 15, weight: .medium))
                .foregroundStyle(accent)
            migrationTile(nil, label: "Moon")
        }
    }

    private func migrationTile(_ symbol: String?, label: String) -> some View {
        VStack(spacing: 9) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(accent)
                    .frame(width: 40, height: 40)
            } else {
                MoonBrandIcon().frame(width: 40, height: 40)
            }
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.84))
        }
        .frame(width: 86, height: 94)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.15)) }
    }
}
