import SwiftUI

// MARK: - ふわり（おばけ）

/// こわがりで、いつも少し浮いているおばけ。一時停止中は消えかける。
struct FuwariPetView: View {
    let mood: PetMood
    let t: Double

    static let size = CGSize(width: 90, height: 84)

    private let ink = Color(hex: 0x3d4066)
    private let skin = Color(hex: 0xf2f3ff)
    private let shade = Color(hex: 0xd9defa)
    private let edge = Color(hex: 0x949cd1)
    private let blush = Color(hex: 0xff96b2)

    private let cx: CGFloat = 45
    private let eyeY: CGFloat = 36
    private var asleep: Bool { mood == .resting || mood == .sleepy }

    var body: some View {
        Canvas { ctx, _ in
            // 寝ているときは低く、起きているときはふわふわ浮く
            ctx.translateBy(x: 0, y: asleep ? 0 : -3 + CGFloat(sin(t * 1.7)) * 2.5)
            drawBody(ctx)
            drawFace(ctx)
            drawHands(ctx)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .opacity(mood == .paused ? 0.72 + sin(t * 1.5) * 0.12 : 1)
    }

    private func drawBody(_ ctx: GraphicsContext) {
        // すそがひらひらする
        func wave(_ x: CGFloat) -> CGFloat { 74 + CGFloat(sin(Double(x) * 0.42 + t * 3)) * 3 }
        var body = Path()
        body.move(to: CGPoint(x: 16, y: 74))
        body.addLine(to: CGPoint(x: 16, y: 38))
        body.addArc(center: CGPoint(x: cx, y: 38), radius: 29,
                    startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        for x in stride(from: CGFloat(74), through: 16, by: -2) {
            body.addLine(to: CGPoint(x: x, y: wave(x)))
        }
        body.closeSubpath()

        ctx.fill(body, with: .color(skin))
        var hem = ctx
        hem.clip(to: body)
        hem.fill(Path(CGRect(x: 10, y: 64, width: 70, height: 20)), with: .color(shade))
        ctx.strokeRound(body, 1.6, edge)
    }

    private func drawFace(_ ctx: GraphicsContext) {
        let blink = t.truncatingRemainder(dividingBy: 4.6) < 0.13
        var look: CGFloat = 0
        if mood == .idle { look = CGFloat(sin(t * 0.6)) * 1.8 }
        else if mood == .paused { look = CGFloat(sin(t * 2.4)) * 2.5 }

        for side in [-1.0, 1.0] as [CGFloat] {
            let ex = cx + side * 11
            if mood == .dizzy {
                ctx.strokeRound(spiralPath(center: CGPoint(x: ex, y: eyeY), radius: 6.5, rotation: t * 9 * Double(side)),
                                1.5, ink)
            } else if asleep || blink {
                ctx.strokeEyeArc(ex, eyeY, halfWidth: 4.5, up: 1, 1.8, ink)
            } else if mood == .celebrating {
                ctx.strokeEyeArc(ex, eyeY, halfWidth: 4.5, up: -1, 2, ink)
            } else if mood == .petted {
                // ぎゅっとつぶった目（> <）
                ctx.strokeLine([CGPoint(x: ex + side * 4, y: eyeY - 4), CGPoint(x: ex - side * 3, y: eyeY),
                                CGPoint(x: ex + side * 4, y: eyeY + 4)], 2, ink)
            } else {
                ctx.fillEllipse(ex - 3.2 + look, eyeY - 5, 6.4, 10, ink)
                ctx.fillEllipse(ex - 1.8 + look, eyeY - 3.6, 2.6, 3.2, .white)
            }
            // 眉: ふだんは困り眉、集中中だけきりっとする
            if !asleep && mood != .celebrating {
                let slope: CGFloat = mood == .working ? 2 : -1.5
                ctx.strokeLine([CGPoint(x: ex + side * 4, y: eyeY - 10 - slope),
                                CGPoint(x: ex - side * 3, y: eyeY - 10 + slope)], 1.6, ink)
            }
        }

        let cheek = blush.opacity(mood == .petted || mood == .celebrating ? 0.85 : 0.4)
        ctx.fillEllipse(cx - 24, eyeY + 5, 9, 5, cheek)
        ctx.fillEllipse(cx + 15, eyeY + 5, 9, 5, cheek)

        let my = eyeY + 11
        switch mood {
        case .celebrating: ctx.fillEllipse(cx - 4, my - 3, 8, 8, Color(hex: 0xb5506e))
        case .resting, .sleepy: ctx.fillEllipse(cx - 2, my - 1, 4, 4, ink)
        case .working: ctx.strokeLine([CGPoint(x: cx - 3, y: my), CGPoint(x: cx + 3, y: my)], 1.8, ink)
        case .idle: ctx.strokeEyeArc(cx, my, halfWidth: 3, up: 1, 1.8, ink)
        case .paused, .petted, .dizzy: ctx.strokeWavyMouth(cx, my, halfWidth: 5, 1.7, ink)
        }
    }

    private func drawHands(_ ctx: GraphicsContext) {
        let hands: [CGPoint]
        switch mood {
        case .petted: // ほっぺを押さえる
            hands = [CGPoint(x: 24, y: 47), CGPoint(x: 66, y: 47)]
        case .working:
            let s = CGFloat(sin(t * 7))
            hands = [CGPoint(x: 29, y: 57 + s), CGPoint(x: 61, y: 57 - s)]
        case .celebrating:
            let up = CGFloat(abs(sin(t * 7))) * 8
            hands = [CGPoint(x: 13, y: 40 - up), CGPoint(x: 77, y: 40 - up)]
        default:
            hands = [CGPoint(x: 17, y: 56), CGPoint(x: 73, y: 56)]
        }
        for h in hands {
            let hand = Path(ellipseIn: CGRect(x: h.x - 5.5, y: h.y - 4.5, width: 11, height: 9))
            ctx.fill(hand, with: .color(skin))
            ctx.stroke(hand, with: .color(edge), lineWidth: 1.4)
        }
    }
}
