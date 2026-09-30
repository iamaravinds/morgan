import SwiftUI

/// The live hologram. A TimelineView drives the simulation at display rate (12 fps while asleep); the model keeps state.
struct HologramCanvas: View {
    static let profile = ProcessInfo.processInfo.environment["MORGAN_PROFILE"] != nil
    nonisolated(unsafe) static var lastDraw: CFAbsoluteTime = 0
    @ObservedObject var model: HologramModel
    var geometry: HoloGeometry
    var colors: HoloColors

    var body: some View {
        TimelineView(.animation(minimumInterval: model.lowPower ? 1.0 / 12 : 1.0 / 50)) { tl in
            Canvas(opaque: false, rendersAsynchronously: false) { gc, _ in
                let t0 = CFAbsoluteTimeGetCurrent()
                let frame = model.advance(to: tl.date.timeIntervalSinceReferenceDate, geo: geometry)
                gc.withCGContext { cg in HologramRenderer.draw(frame, colors: colors, in: cg) }
                if HologramCanvas.profile {
                    let gap = (t0 - HologramCanvas.lastDraw) * 1000, ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000
                    if HologramCanvas.lastDraw > 0 && gap > 300 { fputs(String(format: "[profile] canvas gap %.0f ms (frame took %.0f ms, %d dots)\n", gap, ms, frame.pos.count), stderr) }
                    else if ms > 25 { fputs(String(format: "[profile] canvas frame %.0f ms\n", ms), stderr) }
                    HologramCanvas.lastDraw = CFAbsoluteTimeGetCurrent()
                }
            }
        }
        .frame(width: geometry.size.width, height: geometry.size.height)
        .allowsHitTesting(false)
    }
}

/// A small live sphere for the Settings cards and colour preview.
struct HologramPreview: View {
    @StateObject private var model = HologramModel()
    var palette: [Character: Color]
    var size: CGSize

    var body: some View {
        let R = Double(min(size.width, size.height)) * 0.34
        let geo = HoloGeometry(size: size, center: CGPoint(x: size.width / 2, y: size.height * 0.46), R: R, px: R / 30, floorY: Double(size.height) * 0.93)
        HologramCanvas(model: model, geometry: geo, colors: HoloColors(palette: palette))
    }
}
