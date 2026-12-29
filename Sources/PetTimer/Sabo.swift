import SwiftUI

// MARK: - サボ（サボテン）

/// のんびり屋のサボテン。集中中ははちまきを巻き、喜ぶと頭の花が満開になる。
struct SaboPetView: View {
    let mood: PetMood
    let t: Double

    static let size = CGSize(width: 90, height: 90)

    private let ink = Color(hex: 0x2e4a38)
    private let green = Color(hex: 0x8ccc80)
    private let edge = Color(hex: 0x4a8057)
    private let rib = Color(hex: 0x75b56e)
    private let spine = Color(hex: 0xf7fae6)
    private let pot = Color(hex: 0xdb8a61)
    private let potDark = Color(hex: 0xbd6e4a)
    private let potEdge = Color(hex: 0x8f4d33)

    private let cx: CGFloat = 45
    private let eyeY: CGFloat = 39
    private let trunk = Path(roundedRect: CGRect(x: 25, y: 16, width: 40, height: 60), cornerRadius: 20)
    private var asleep: Bool { mood == .resting || mood == .sleepy }
    private var happy: Bool { mood == .celebrating || mood == .petted }

    var body: some View {
        Canvas { ctx, _ in
            drawBody(ctx)
            drawPot(ctx)
            drawFace(ctx)
            if mood == .working { drawHeadband(ctx) }
            drawFlower(ctx)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private func drawBody(_ ctx: GraphicsContext) {
        // 腕（ふちを太く描いてから中を塗る）
        var lift: (CGFloat, CGFloat) = (0, 0)
        if mood == .celebrating {
            let s = CGFloat(sin(t * 10)) * 5
            lift = (s, -s)
        } else if asleep {
            lift = (-3, -3)
        }
        for (side, dy) in [(-1, lift.0), (1, lift.1)] as [(CGFloat, CGFloat)] {
            let arm = [CGPoint(x: cx + side * 16, y: 54), CGPoint(x: cx + side * 29, y: 54),
                       CGPoint(x: cx + side * 29, y: 42 - dy)]
            ctx.strokeLine(arm, 13, edge)
            ctx.strokeLine(arm, 10, green)
        }
        ctx.fill(trunk, with: .color(green))
        ctx.stroke(trunk, with: .color(edge), lineWidth: 1.6)
        for x in [35, 55] as [CGFloat] {
            ctx.strokeLine([CGPoint(x: x, y: 21), CGPoint(x: x, y: 28)], 1.4, rib)
        }
        ctx.strokeLine([CGPoint(x: 45, y: 58), CGPoint(x: 45, y: 66)], 1.4, rib)
        // とげ
        let spines: [(CGFloat, CGFloat)] = [(29, 32), (61, 32), (30, 58), (60, 58), (37, 62), (53, 62), (16, 47), (74, 47)]
        for (x, y) in spines {
            ctx.strokeLine([CGPoint(x: x - 1.5, y: y - 1.5), CGPoint(x: x, y: y + 1),
                            CGPoint(x: x + 1.5, y: y - 1.5)], 1, spine)
        }
    }

    private func drawPot(_ ctx: GraphicsContext) {
        var base = Path()
        base.addLines([CGPoint(x: 27, y: 74), CGPoint(x: 63, y: 74), CGPoint(x: 59, y: 89), CGPoint(x: 31, y: 89)])
        base.closeSubpath()
        ctx.fill(base, with: .color(potDark))
        ctx.strokeRound(base, 1.5, potEdge)
        let rim = Path(roundedRect: CGRect(x: 23, y: 68, width: 44, height: 9), cornerRadius: 3)
        ctx.fill(rim, with: .color(pot))
        ctx.stroke(rim, with: .color(potEdge), lineWidth: 1.5)
    }

    private func drawFace(_ ctx: GraphicsContext) {
        let blink = t.truncatingRemainder(dividingBy: 5.3) < 0.14
        var look: CGFloat = 0
        if mood == .paused { look = 2 } else if mood == .idle { look = CGFloat(sin(t * 0.4)) * 1.2 }

        for side in [-1.0, 1.0] as [CGFloat] {
            let ex = cx + side * 9
            if mood == .dizzy {
                ctx.strokeRound(spiralPath(center: CGPoint(x: ex, y: eyeY), radius: 5.5, rotation: t * 9 * Double(side)),
                                1.4, ink)
            } else if asleep || blink {
                ctx.strokeEyeArc(ex, eyeY, halfWidth: 4, up: 1, 1.8, ink)
            } else if happy {
                ctx.strokeEyeArc(ex, eyeY, halfWidth: 4, up: -1, 2, ink)
            } else {
                ctx.fillEllipse(ex - 2.4 + look, eyeY - 2.8, 4.8, 5.6, ink)
                // ふだんは眠そうなまぶた、集中中はきりっとした眉
                if mood == .working {
                    ctx.strokeLine([CGPoint(x: ex + side * 4, y: eyeY - 6), CGPoint(x: ex - side * 3, y: eyeY - 4)], 1.8, ink)
                } else {
                    ctx.strokeLine([CGPoint(x: ex - 4, y: eyeY - 2.6), CGPoint(x: ex + 4, y: eyeY - 2.6)], 1.8, ink)
                }
            }
        }

        let cheek = Color(hex: 0xff8c8c).opacity(happy ? 0.85 : 0.45)
        ctx.fillEllipse(cx - 18, eyeY + 4, 7, 4, cheek)
        ctx.fillEllipse(cx + 11, eyeY + 4, 7, 4, cheek)

        let my = eyeY + 9
        switch mood {
        case .celebrating: ctx.fillEllipse(cx - 4, my - 3, 8, 7, Color(hex: 0xa3454d))
        case .dizzy: ctx.strokeWavyMouth(cx, my, halfWidth: 5, 1.7, ink)
        case .resting, .sleepy: ctx.fillEllipse(cx - 2, my - 2, 4, 4, ink)
        case .working, .paused: ctx.strokeLine([CGPoint(x: cx - 3, y: my), CGPoint(x: cx + 3, y: my)], 1.8, ink)
        case .idle, .petted: ctx.strokeEyeArc(cx, my, halfWidth: 4, up: 1, 1.8, ink)
        }
    }

    /// はちまき（結び目がなびく）
    private func drawHeadband(_ ctx: GraphicsContext) {
        let flap = CGFloat(sin(t * 9)) * 2
        ctx.strokeLine([CGPoint(x: 64, y: 28), CGPoint(x: 73, y: 24 + flap)], 3, Color(hex: 0xf5f5f5))
        ctx.strokeLine([CGPoint(x: 64, y: 28), CGPoint(x: 72, y: 32 + flap)], 3, Color(hex: 0xe0e0e6))
        var band = ctx
        band.clip(to: trunk)
        band.fill(Path(CGRect(x: 24, y: 25, width: 42, height: 6)), with: .color(Color(hex: 0xfcfcfc)))
        ctx.fillEllipse(cx - 2.5, 25.5, 5, 5, Color(hex: 0xe64d4d))
    }

    /// 頭の花（ふだんは小さく、喜ぶと満開）
    private func drawFlower(_ ctx: GraphicsContext) {
        var bloom: CGFloat = 0.62
        if happy { bloom = 1.1 + CGFloat(sin(t * 6)) * 0.08 } else if asleep { bloom = 0.45 }
        let y: CGFloat = 13
        for i in 0..<5 {
            let a = Double(i) / 5 * 2 * .pi - .pi / 2 + sin(t * 1.3) * 0.12
            let r = 4.2 * bloom
            let px = cx + CGFloat(cos(a)) * 4.6 * bloom, py = y + CGFloat(sin(a)) * 4.6 * bloom
            ctx.fillEllipse(px - r, py - r, r * 2, r * 2, Color(hex: 0xff8fb3))
        }
        ctx.fillEllipse(cx - 2.8 * bloom, y - 2.8 * bloom, 5.6 * bloom, 5.6 * bloom, Color(hex: 0xffe066))
    }
}
