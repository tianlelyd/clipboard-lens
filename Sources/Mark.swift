import SwiftUI

/// Reused in the title area and the icon generator. Coordinates are in a 100×100 grid.
struct LensMark: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 100, y: size.height / 100)
            let tile = Path(
                roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), cornerRadius: 23,
                style: .continuous)
            ctx.fill(
                tile,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.13, green: 0.79, blue: 0.70),
                        Color(red: 0.025, green: 0.55, blue: 0.57),
                        Color(red: 0.01, green: 0.26, blue: 0.37),
                    ]), startPoint: .zero, endPoint: CGPoint(x: 86, y: 108)))
            ctx.stroke(tile, with: .color(.white.opacity(0.24)), lineWidth: 1.6)
            let stroke = StrokeStyle(lineWidth: 6.3, lineCap: .round, lineJoin: .round)
            var board = Path()
            board.move(to: .init(x: 43, y: 78))
            board.addLine(to: .init(x: 32, y: 78))
            board.addQuadCurve(to: .init(x: 22, y: 68), control: .init(x: 22, y: 78))
            board.addLine(to: .init(x: 22, y: 33))
            board.addQuadCurve(to: .init(x: 32, y: 23), control: .init(x: 22, y: 23))
            board.addLine(to: .init(x: 35, y: 23))
            board.move(to: .init(x: 58, y: 23))
            board.addLine(to: .init(x: 61, y: 23))
            board.addQuadCurve(to: .init(x: 71, y: 33), control: .init(x: 71, y: 23))
            board.addLine(to: .init(x: 71, y: 35))
            ctx.stroke(board, with: .color(.white), style: stroke)
            let tab = Path(roundedRect: CGRect(x: 34, y: 16, width: 25, height: 14), cornerRadius: 6)
            ctx.fill(tab, with: .color(.white))
            let glass = Path(ellipseIn: CGRect(x: 44, y: 44, width: 30, height: 30))
            ctx.fill(glass, with: .color(.white.opacity(0.16)))
            ctx.stroke(glass, with: .color(.white), style: stroke)
            var handle = Path()
            handle.move(to: .init(x: 70, y: 70))
            handle.addLine(to: .init(x: 81, y: 81))
            ctx.stroke(handle, with: .color(.white), style: StrokeStyle(lineWidth: 7.2, lineCap: .round))
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }
}
