import SwiftUI

/// Draws a pixel grid as a bitmap image. `pixel` = points per fine cell. `smooth` applies Scale2x edge rounding.
struct SpriteView: View {
    let frame: SpriteFrame
    let palette: [Character: Color]
    let pixel: CGFloat
    var smooth = true
    var showShadow = true

    private var cols: Int { frame.grid.first?.count ?? 0 }
    private var rows: Int { frame.grid.count }
    private var coarse: CGFloat { pixel * CGFloat(SpriteConst.f) }   // one coarse pixel in points

    var body: some View {
        let grid = smooth ? Smoother.scale2x(frame.grid) : frame.grid
        let cell = smooth ? pixel / 2 : pixel
        let cg = Rasterizer.image(grid, palette: Rasterizer.rgba(palette))
        let backing = NSScreen.main?.backingScaleFactor ?? 2
        let interp: Image.Interpolation = cell * backing >= 0.99 ? .none : .medium
        ZStack(alignment: .topLeading) {
            if showShadow {
                let row = frame.shadowRow ?? rows
                let cx = frame.shadowRow == nil ? CGFloat(cols) / 2 * pixel : CGFloat(frame.shadowCol) * pixel
                Ellipse()
                    .fill(Color.black.opacity(0.22))
                    .frame(width: 10 * coarse, height: 1.2 * coarse)
                    .offset(x: cx - 5 * coarse, y: CGFloat(row) * pixel - 0.5 * coarse)
            }
            if let cg {
                Image(decorative: cg, scale: 1)
                    .resizable()
                    .interpolation(interp)
                    .frame(width: CGFloat(grid[0].count) * cell, height: CGFloat(grid.count) * cell)
            }
        }
        .frame(width: CGFloat(cols) * pixel, height: CGFloat(rows) * pixel + (showShadow ? coarse : 0), alignment: .topLeading)
    }
}
