import SwiftUI

// MARK: - キャラクター定義

enum PetCharacter: String, CaseIterable {
    case mochi
    case muffler
    case fuwari
    case pico
    case sabo

    /// 名前とセリフ（文字列は Localization.swift）
    private var strings: Strings.Character {
        switch self {
        case .mochi: return L10n.current.mochi
        case .muffler: return L10n.current.muffler
        case .fuwari: return L10n.current.fuwari
        case .pico: return L10n.current.pico
        case .sabo: return L10n.current.sabo
        }
    }

    var displayName: String { strings.name }

    enum Line {
        case greet, startWork, startCustom(String), pause, resume, stop, pet
        case shortBreak, longBreak, breakOver, timeUp, dizzy
    }

    func line(_ line: Line) -> String {
        let s = strings
        switch line {
        case .greet: return s.greet
        case .startWork: return s.startWork
        case .startCustom(let t): return s.startCustom(t)
        case .pause: return s.pause
        case .resume: return s.resume
        case .stop: return s.stop
        case .pet: return s.pet.randomElement()!
        case .shortBreak: return s.shortBreak
        case .longBreak: return s.longBreak
        case .breakOver: return s.breakOver
        case .timeUp: return s.timeUp
        case .dizzy: return s.dizzy.randomElement()!
        }
    }
}

// MARK: - ぐるぐる目

/// 中心から外へ広がるうずまき。rotation（ラジアン）で回転させる。
func spiralPath(center: CGPoint, radius: CGFloat, rotation: Double, turns: Double = 2.5) -> Path {
    var p = Path()
    let steps = 60
    for i in 0...steps {
        let f = Double(i) / Double(steps)
        let a = f * turns * 2 * .pi + rotation
        let r = radius * CGFloat(f)
        let pt = CGPoint(x: center.x + r * CGFloat(cos(a)), y: center.y + r * CGFloat(sin(a)))
        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    return p
}

// MARK: - ベクター描画の共通部品

extension GraphicsContext {
    func fillEllipse(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color) {
        fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h)), with: .color(color))
    }

    func fillRound(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat, _ color: Color) {
        fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius), with: .color(color))
    }

    /// 端の丸い線
    func strokeRound(_ path: Path, _ width: CGFloat, _ color: Color) {
        stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    func strokeLine(_ points: [CGPoint], _ width: CGFloat, _ color: Color) {
        var p = Path()
        p.addLines(points)
        strokeRound(p, width, color)
    }

    /// 閉じた目・にっこり目の弧。up = 1 で ◡（寝顔）、-1 で ◠（笑顔）
    func strokeEyeArc(_ x: CGFloat, _ y: CGFloat, halfWidth: CGFloat, up: CGFloat, _ width: CGFloat, _ color: Color) {
        var p = Path()
        p.move(to: CGPoint(x: x - halfWidth, y: y - up * 1.5))
        p.addQuadCurve(to: CGPoint(x: x + halfWidth, y: y - up * 1.5), control: CGPoint(x: x, y: y + up * 3.5))
        strokeRound(p, width, color)
    }

    /// もにょもにょした口
    func strokeWavyMouth(_ x: CGFloat, _ y: CGFloat, halfWidth: CGFloat, _ width: CGFloat, _ color: Color) {
        var p = Path()
        p.move(to: CGPoint(x: x - halfWidth, y: y))
        p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - halfWidth / 2, y: y - 3))
        p.addQuadCurve(to: CGPoint(x: x + halfWidth, y: y), control: CGPoint(x: x + halfWidth / 2, y: y + 3))
        strokeRound(p, width, color)
    }
}

extension Color {
    /// 0xRRGGBB から作る
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255)
    }
}

// MARK: - マフラーくん（ベクター描画）

/// まるい頭・無表情・マフラーのキャラ。どんな状況でもだいたい真顔。
struct MufflerPetView: View {
    let mood: PetMood
    let t: Double

    static let size = CGSize(width: 90, height: 92)

    private let ink = Color(red: 0.16, green: 0.15, blue: 0.19)
    private let skin = Color(red: 0.96, green: 0.95, blue: 0.91)
    private let bodyColor = Color(red: 0.17, green: 0.16, blue: 0.21)
    private let belly = Color(red: 0.86, green: 0.84, blue: 0.79)
    private let scarf = Color(red: 0.55, green: 0.48, blue: 0.78)
    private let scarfDark = Color(red: 0.45, green: 0.38, blue: 0.68)

    var body: some View {
        Canvas { ctx, _ in
            drawBody(&ctx)
            // 寝ているときは頭が少し傾く
            var head = ctx
            if mood == .resting || mood == .sleepy {
                let tilt = Angle.degrees(7 + sin(t * 1.6) * 1.5)
                head.translateBy(x: 45, y: 60)
                head.rotate(by: tilt)
                head.translateBy(x: -45, y: -60)
            }
            drawHead(&head)
            drawScarf(&ctx)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    // MARK: 体

    private func drawBody(_ ctx: inout GraphicsContext) {
        // 足
        let step = (mood == .working) ? CGFloat(sin(t * 7)) * 1.2 : 0
        ctx.fill(Path(ellipseIn: CGRect(x: 30, y: 83 - step, width: 13, height: 7)), with: .color(bodyColor))
        ctx.fill(Path(ellipseIn: CGRect(x: 47, y: 83 + step, width: 13, height: 7)), with: .color(bodyColor))
        // 胴体
        ctx.fill(Path(roundedRect: CGRect(x: 28, y: 58, width: 34, height: 29), cornerRadius: 12),
                 with: .color(bodyColor))
        ctx.fill(Path(ellipseIn: CGRect(x: 34, y: 68, width: 22, height: 16)), with: .color(belly))
        // 手（ちょこんと白い丸）
        let wave: CGFloat = (mood == .celebrating) ? -CGFloat(abs(sin(t * 7))) * 10 : 0
        ctx.fill(Path(ellipseIn: CGRect(x: 21, y: 72 + wave, width: 8, height: 8)), with: .color(belly))
        ctx.fill(Path(ellipseIn: CGRect(x: 61, y: 72 + wave, width: 8, height: 8)), with: .color(belly))
    }

    private func drawScarf(_ ctx: inout GraphicsContext) {
        // 垂れ下がる端（ゆらゆら）
        let sway = CGFloat(sin(t * 2.2)) * 2
        var tail = Path()
        tail.move(to: CGPoint(x: 52, y: 63))
        tail.addLine(to: CGPoint(x: 60, y: 63))
        tail.addLine(to: CGPoint(x: 70 + sway, y: 78))
        tail.addLine(to: CGPoint(x: 63 + sway, y: 80))
        tail.closeSubpath()
        ctx.fill(tail, with: .color(scarfDark))
        // 首まわり
        ctx.fill(Path(roundedRect: CGRect(x: 26, y: 58, width: 38, height: 9), cornerRadius: 4.5),
                 with: .color(scarf))
    }

    // MARK: 頭と顔

    private func drawHead(_ ctx: inout GraphicsContext) {
        let c = CGPoint(x: 45, y: 31)
        let r: CGFloat = 30
        let head = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.fill(head, with: .color(skin))
        ctx.stroke(head, with: .color(ink.opacity(0.85)), lineWidth: 1.2)

        let blink = t.truncatingRemainder(dividingBy: 5.0) < 0.12
        // 視線: 待機中はたまにチラッと横を見る。なでられると目をそらす。
        var look: CGFloat = 0
        if mood == .idle {
            let s = sin(t * 0.45)
            look = s > 0.8 ? 2 : (s < -0.8 ? -2 : 0)
        } else if mood == .petted {
            look = 2.5
        } else if mood == .paused {
            look = -2
        }

        // 眉
        let browTilt: CGFloat = (mood == .working) ? 2.5 : 0
        for side in [-1.0, 1.0] as [CGFloat] {
            var brow = Path()
            brow.move(to: CGPoint(x: c.x + side * 19, y: c.y - 8))
            brow.addLine(to: CGPoint(x: c.x + side * 7, y: c.y - 8 + browTilt))
            ctx.stroke(brow, with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        }

        // 目
        let closed = blink || mood == .resting || mood == .sleepy
        for side in [-1.0, 1.0] as [CGFloat] {
            let ex = c.x + side * 13
            let ey = c.y + 1
            if mood == .dizzy {
                // ぐるぐる目
                let bg = Path(ellipseIn: CGRect(x: ex - 6.5, y: ey - 6.5, width: 13, height: 13))
                ctx.fill(bg, with: .color(.white))
                ctx.stroke(spiralPath(center: CGPoint(x: ex, y: ey), radius: 6, rotation: t * 9 * Double(side)),
                           with: .color(ink), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
            } else if closed {
                var line = Path()
                line.move(to: CGPoint(x: ex - 5, y: ey + 1))
                line.addLine(to: CGPoint(x: ex + 5, y: ey + 1))
                ctx.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            } else {
                // 半目: 白目 + 黒目 + 上まぶた
                let h: CGFloat = (mood == .working) ? 3.5 : 5
                let eye = Path(ellipseIn: CGRect(x: ex - 6, y: ey - h / 2, width: 12, height: h))
                ctx.fill(eye, with: .color(.white))
                ctx.stroke(eye, with: .color(ink), lineWidth: 1)
                ctx.fill(Path(ellipseIn: CGRect(x: ex - 2.3 + look, y: ey - 2.3, width: 4.6, height: 4.6)),
                         with: .color(ink))
                var lid = Path()
                lid.move(to: CGPoint(x: ex - 6.5, y: ey - h / 2))
                lid.addLine(to: CGPoint(x: ex + 6.5, y: ey - h / 2))
                ctx.stroke(lid, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }

        // 照れ
        if mood == .petted || mood == .celebrating {
            let blush = Color(red: 1, green: 0.65, blue: 0.7).opacity(0.6)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 24, y: c.y + 6, width: 9, height: 4.5)), with: .color(blush))
            ctx.fill(Path(ellipseIn: CGRect(x: c.x + 15, y: c.y + 6, width: 9, height: 4.5)), with: .color(blush))
        }

        // 鼻（くの字）
        var nose = Path()
        nose.move(to: CGPoint(x: c.x + 1, y: c.y - 1))
        nose.addLine(to: CGPoint(x: c.x - 3, y: c.y + 9))
        nose.addLine(to: CGPoint(x: c.x + 3, y: c.y + 9))
        ctx.stroke(nose, with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))

        // 口
        let my = c.y + 17
        var mouth = Path()
        switch mood {
        case .celebrating:
            // 真顔のまま口だけちょっと開く
            mouth.addEllipse(in: CGRect(x: c.x - 3, y: my - 3, width: 6, height: 5))
            ctx.fill(mouth, with: .color(ink))
            return
        case .petted, .dizzy:
            // もにょっとした口
            mouth.move(to: CGPoint(x: c.x - 6, y: my))
            mouth.addQuadCurve(to: CGPoint(x: c.x, y: my), control: CGPoint(x: c.x - 3, y: my - 2.5))
            mouth.addQuadCurve(to: CGPoint(x: c.x + 6, y: my), control: CGPoint(x: c.x + 3, y: my + 2.5))
        case .resting, .sleepy, .paused:
            mouth.move(to: CGPoint(x: c.x - 4, y: my))
            mouth.addLine(to: CGPoint(x: c.x + 4, y: my))
        default:
            // への字
            mouth.move(to: CGPoint(x: c.x - 7, y: my + 2))
            mouth.addQuadCurve(to: CGPoint(x: c.x + 7, y: my + 2), control: CGPoint(x: c.x, y: my - 4))
        }
        ctx.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
    }
}
