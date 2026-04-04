import SwiftUI

struct CatMark: View {
    var body: some View {
        ZStack {
            ears

            Circle()
                .fill(Color(red: 0.48, green: 0.82, blue: 1.0))
                .frame(width: 18, height: 18)

            HStack(spacing: 4) {
                Circle()
                    .fill(Color.black.opacity(0.82))
                    .frame(width: 1.8, height: 1.8)

                Circle()
                    .fill(Color.black.opacity(0.82))
                    .frame(width: 1.8, height: 1.8)
            }
            .offset(y: -1)

            Circle()
                .fill(Color(red: 1.0, green: 0.78, blue: 0.80))
                .frame(width: 3.2, height: 2.4)
                .offset(y: 2)
        }
        .frame(width: 20, height: 18)
    }

    private var ears: some View {
        HStack(spacing: 6) {
            Triangle()
                .fill(Color(red: 0.48, green: 0.82, blue: 1.0))
                .frame(width: 7, height: 7)
                .rotationEffect(.degrees(-12))

            Triangle()
                .fill(Color(red: 0.48, green: 0.82, blue: 1.0))
                .frame(width: 7, height: 7)
                .rotationEffect(.degrees(12))
        }
        .offset(y: -6)
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
