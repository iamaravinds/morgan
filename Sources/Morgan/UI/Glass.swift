import SwiftUI

/// Frosted-glass backing shared by the bubble and the side panels: blurred material, a faint body tint driven by the
/// user's opacity slider, a top-left sheen and a light edge. The hosting NSPanel is transparent, so the desktop shows through.
struct GlassBackground: View {
    var radius: CGFloat
    var accent: Color
    var opacity: Double          // Settings.bubbleOpacity (0…1, default 0.78)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(Color(nsColor: .windowBackgroundColor).opacity(max(0, min(0.5, opacity - 0.55))))
            shape.fill(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.06), .clear, .white.opacity(0.05)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.15), accent.opacity(0.45)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.30), radius: 14, y: 5)
        .overlay(shape.stroke(accent.opacity(0.55), lineWidth: 1))
    }
}
