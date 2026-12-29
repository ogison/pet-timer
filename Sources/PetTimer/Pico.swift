import SwiftUI

// MARK: - ピコ（ロボット）

/// 画面の目と胸のランプで状態を表すロボット。
struct PicoPetView: View {
    let mood: PetMood
    let t: Double

    static let size = CGSize(width: 90, height: 88)

    private let ink = Color(hex: 0x3d4a5e)
    private let shell = Color(hex: 0xe6edf5)
    private let metal = Color(hex: 0xbac7d6)
    private let screen = Color(hex: 0x1c2638)

    private let cx: CGFloat = 45
    private var asleep: Bool { mood == .resting || mood == .sleepy }

    /// 画面に出す目（5×5 ドット。左目の向きで描き、右目は左右反転する）
    private enum Eyes {
        static let open = [".###.", "#####", "#####", "#####", ".###."]
        static let closed = [".....", ".....", "#####", ".....", "....."]
        static let sleep = [".....", ".....", "#...#", ".###.", "....."]
        static let focused = ["#....", "###..", "#####", "#####", ".###."]
        static let happy = [".....", "..#..", ".#.#.", "#...#", "....."]
        static let heart = [".#.#.", "#####", "#####", ".###.", "..#.."]
        static let bar = [".###.", ".###.", ".###.", ".###.", ".###."]
    }

    private enum Mouth {
        static let smile = ["#...#", ".###."]
        static let open = ["#####", ".###."]
        static let flat = [".###.", "....."]
        static let wavy = [".#.#.", "#.#.#"]
    }

    /// eyes が nil ならぐるぐる目
    private var face: (eyes: [String]?, mouth: [String]?, led: Color) {
        switch mood {
        case .idle: return (Eyes.open, Mouth.smile, Color(hex: 0x73f2e0))
        case .working: return (Eyes.focused, Mouth.flat, Color(hex: 0xffb84d))
        case .resting, .sleepy: return (Eyes.sleep, Mouth.flat, Color(hex: 0x7a9eeb))
        case .paused: return (Eyes.bar, nil, Color(hex: 0xffd966))
        case .celebrating: return (Eyes.happy, Mouth.open, Color(hex: 0x73f2e0))
        case .petted: return (Eyes.heart, Mouth.smile, Color(hex: 0xff8cad))
        case .dizzy: return (nil, Mouth.wavy, Color(hex: 0xc7a6ff))
        }
    }

    var body: some View {
        Canvas { ctx, _ in
            drawBody(ctx)
            drawHead(ctx)
            drawScreen(ctx)
            drawChest(ctx)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    /// 輪郭つきの角丸
    private func part(_ ctx: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
                      _ radius: CGFloat, _ color: Color) {
        let p = Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius)
        ctx.fill(p, with: .color(color))
        ctx.stroke(p, with: .color(ink), lineWidth: 1.5)
    }

    private func drawBody(_ ctx: GraphicsContext) {
        // 足
        let step: CGFloat = mood == .working ? CGFloat(sin(t * 7)) * 1.2 : 0
        ctx.fillRound(29, 80 - step, 13, 7, 3, ink)
        ctx.fillRound(48, 80 + step, 13, 7, 3, ink)
        // 腕
        var lift: (CGFloat, CGFloat) = (0, 0)
        if mood == .celebrating {
            lift = (CGFloat(abs(sin(t * 7))) * 14, CGFloat(abs(cos(t * 7))) * 14)
        } else if mood == .working {
            let s = CGFloat(sin(t * 14)) * 2
            lift = (2 + s, 2 - s)
        }
        part(ctx, 18, 62 - lift.0, 8, 15, 4, metal)
        part(ctx, 64, 62 - lift.1, 8, 15, 4, metal)
        // 胴体
        part(ctx, 27, 57, 36, 25, 7, metal)
    }

    private func drawHead(_ ctx: GraphicsContext) {
        ctx.strokeLine([CGPoint(x: cx, y: 16), CGPoint(x: cx, y: 7)], 2, ink)
        part(ctx, 9, 28, 8, 15, 3, metal)
        part(ctx, 73, 28, 8, 15, 3, metal)
        part(ctx, 13, 14, 64, 44, 13, shell)

        // アンテナのランプ（集中中は点滅、寝ているときはゆっくり明滅）
        var glow = 1.0
        if mood == .working { glow = sin(t * 7) > 0 ? 1 : 0.35 }
        else if asleep { glow = 0.55 + sin(t * 1.6) * 0.3 }
        let lamp = Path(ellipseIn: CGRect(x: cx - 4, y: 1.5, width: 8, height: 8))
        ctx.fill(lamp, with: .color(screen))
        ctx.fill(lamp, with: .color(face.led.opacity(glow)))
        ctx.stroke(lamp, with: .color(ink), lineWidth: 1.5)
    }

    private func drawScreen(_ ctx: GraphicsContext) {
        ctx.fillRound(19, 20, 52, 32, 8, screen)
        let led = face.led.opacity(asleep ? 0.75 : 1)
        let blink = t.truncatingRemainder(dividingBy: 3.7) < 0.12 && (mood == .idle || mood == .working)
        let pixel: CGFloat = 2.6, eyeY: CGFloat = 25
        for side in [-1.0, 1.0] as [CGFloat] {
            let ex = cx + side * 13
            if let eyes = face.eyes {
                drawDots(ctx, blink ? Eyes.closed : eyes, x: ex - pixel * 2.5, y: eyeY,
                         size: pixel, color: led, mirrored: side == 1)
            } else {
                ctx.strokeRound(spiralPath(center: CGPoint(x: ex, y: eyeY + pixel * 2.5), radius: 6.5,
                                           rotation: t * 9 * Double(side)), 1.5, led)
            }
        }
        if let mouth = face.mouth { drawDots(ctx, mouth, x: cx - 5, y: 43, size: 2, color: led) }
    }

    private func drawDots(_ ctx: GraphicsContext, _ rows: [String], x: CGFloat, y: CGFloat,
                          size: CGFloat, color: Color, mirrored: Bool = false) {
        for (r, row) in rows.enumerated() {
            for (i, ch) in (mirrored ? String(row.reversed()) : row).enumerated() where ch == "#" {
                ctx.fill(Path(CGRect(x: x + CGFloat(i) * size, y: y + CGFloat(r) * size,
                                     width: size - 0.3, height: size - 0.3)), with: .color(color))
            }
        }
    }

    /// 胸: 集中中は処理中の 3 点ランプ、休憩中は充電メーター、それ以外は 1 つのランプ
    private func drawChest(_ ctx: GraphicsContext) {
        if mood == .working {
            let active = Int(t * 4) % 3
            for i in 0..<3 {
                ctx.fillEllipse(cx - 9 + CGFloat(i) * 7, 68, 4, 4, Color(hex: 0xe0701f).opacity(i == active ? 1 : 0.3))
            }
        } else if asleep {
            ctx.fillRound(35, 65, 18, 10, 2.5, screen)
            ctx.fillRound(53.5, 68, 2, 4, 1, screen)
            for i in 0..<(1 + Int(t * 1.2) % 3) {
                ctx.fillRound(37 + CGFloat(i) * 5, 67, 4, 6, 1, Color(hex: 0x8ce69e))
            }
        } else {
            let lamp = Path(ellipseIn: CGRect(x: cx - 4, y: 66, width: 8, height: 8))
            ctx.fill(lamp, with: .color(face.led))
            ctx.stroke(lamp, with: .color(ink), lineWidth: 1.5)
        }
    }
}
