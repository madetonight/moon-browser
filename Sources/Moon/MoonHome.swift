import SwiftUI

/// A still, softly lit moon for the built-in new tab page.
struct MoonHomeMark: View {
    let diameter: CGFloat

    var body: some View {
        Circle()
            .fill(RadialGradient(
                stops: [
                    .init(color: Color(white: 0.99), location: 0),
                    .init(color: Color(red: 0.80, green: 0.87, blue: 0.99), location: 0.43),
                    .init(color: Color(red: 0.37, green: 0.47, blue: 0.64), location: 0.82),
                    .init(color: Color(red: 0.16, green: 0.21, blue: 0.32), location: 1),
                ],
                center: UnitPoint(x: 0.32, y: 0.27),
                startRadius: 0, endRadius: diameter * 0.84))
            .overlay {
                Circle().strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.54), .white.opacity(0.08)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1)
            }
            .frame(width: diameter, height: diameter)
            .shadow(color: Color(red: 0.44, green: 0.61, blue: 1).opacity(0.32), radius: diameter * 0.29)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
