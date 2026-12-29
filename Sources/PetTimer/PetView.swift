import SwiftUI

// MARK: - ドット絵スプライト

private enum Eyes { case open, closed, happy, focused, none }
private enum Mouth { case smile, open, flat }

private enum PetSprite {
    static let width = 16
    static let height = 13

    // o: 輪郭 / b: 体 / w: ハイライト
    static let body: [String] = [
        "....oo....oo....",
        "...obbo..obbo...",
        "...obbboobbbo...",
        "..obbbbbbbbbbo..",
        ".obbbbbbbbbbbbo.",
        ".obbbbbbbbbbbbo.",
        "obbbbbbbbbbbbbbo",
        "obbbbbbbbbbbbbbo",
        "obbbbbbbbbbbbbbo",
        "obbbbbbbbbbbbbbo",
        ".obbbbbbbbbbbbo.",
        "..obbbbbbbbbbo..",
        "...oooooooooo...",
    ]

    static func grid(eyes: Eyes, mouth: Mouth) -> [[Character]] {
        var g = body.map { Array($0) }
        func set(_ r: Int, _ c: Int, _ ch: Character) { g[r][c] = ch }

        // つやのハイライト
        set(3, 4, "w"); set(3, 5, "w"); set(4, 3, "w")

        switch eyes {
        case .open:
            for c in [4, 11] { set(6, c, "e"); set(7, c, "e") }
        case .closed:
            for c in [4, 5, 10, 11] { set(7, c, "e") }
        case .happy:
            set(6, 4, "e"); set(7, 3, "e"); set(7, 5, "e")
            set(6, 11, "e"); set(7, 10, "e"); set(7, 12, "e")
        case .focused:
            for c in [3, 4, 11, 12] { set(5, c, "o") }   // きりっと眉
            for c in [4, 11] { set(7, c, "e"); set(8, c, "e") }
        case .none:
            break
        }

        // ほっぺ
        for c in [2, 3, 12, 13] { set(8, c, "c") }

        switch mouth {
        case .smile:
            set(9, 6, "m"); set(10, 7, "m"); set(10, 8, "m"); set(9, 9, "m")
        case .open:
            set(9, 7, "m"); set(9, 8, "m"); set(10, 7, "t"); set(10, 8, "t")
        case .flat:
            set(9, 7, "m"); set(9, 8, "m")
        }
        return g
    }

    static func color(_ ch: Character) -> Color? {
        switch ch {
        case "o": return Color(red: 0.23, green: 0.16, blue: 0.23)
        case "b": return Color(red: 1.00, green: 0.89, blue: 0.70)
        case "w": return Color.white
        case "e": return Color(red: 0.17, green: 0.12, blue: 0.16)
        case "c": return Color(red: 1.00, green: 0.60, blue: 0.64)
        case "m": return Color(red: 0.54, green: 0.23, blue: 0.29)
        case "t": return Color(red: 0.95, green: 0.42, blue: 0.48)
        default: return nil
        }
    }
}

private struct SpriteCanvas: View {
    let grid: [[Character]]
    let pixel: CGFloat

    var body: some View {
        Canvas { ctx, _ in
            for (r, row) in grid.enumerated() {
                for (c, ch) in row.enumerated() {
                    guard let color = PetSprite.color(ch) else { continue }
                    let rect = CGRect(x: CGFloat(c) * pixel, y: CGFloat(r) * pixel,
                                      width: pixel + 0.5, height: pixel + 0.5)
                    ctx.fill(Path(rect), with: .color(color))
                }
            }
        }
        .frame(width: CGFloat(PetSprite.width) * pixel,
               height: CGFloat(PetSprite.height) * pixel)
    }
}

// MARK: - ルートビュー

struct PetRootView: View {
    @ObservedObject var model: TimerModel
    private let pixel: CGFloat = 5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let now = context.date
            let t = now.timeIntervalSinceReferenceDate
            let mood = model.mood(at: now)

            VStack(spacing: 4) {
                bubbleView
                    .frame(height: 40, alignment: .bottom)

                ZStack {
                    petBody(mood, t)
                        .scaleEffect(x: squash(mood, t).x, y: squash(mood, t).y, anchor: .bottom)
                        .rotationEffect(.degrees(mood == .dizzy ? sin(t * 5) * 9 : 0), anchor: .bottom)
                        .offset(y: bob(mood, t))
                        .rotationEffect(.degrees(model.swingAngle(at: now)), anchor: .top)
                        .shadow(color: .black.opacity(0.25), radius: 2, y: 2)
                    effects(mood, t)
                        .offset(y: headTop)
                }
                .frame(width: 130, height: 90, alignment: .bottom)

                Group {
                    if model.alarmRinging { ringingView(t) } else { timeView }
                }
                .frame(height: 30, alignment: .top)
            }
            .frame(width: 170, height: 170)
        }
    }

    // MARK: 吹き出し

    @ViewBuilder private var bubbleView: some View {
        if let text = model.bubble {
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundColor(Color(red: 0.23, green: 0.16, blue: 0.23))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.95))
                        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                )
                .fixedSize()
                .transition(.opacity)
        }
    }

    // MARK: アラーム中

    private func ringingView(_ t: Double) -> some View {
        HStack(spacing: 4) {
            Text("🔔")
                .rotationEffect(.degrees(sin(t * 30) * 18), anchor: .top)
            Text(L10n.current.clickToStop)
        }
        .font(.system(size: 12, weight: .bold, design: .rounded))
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color(red: 0.9, green: 0.35, blue: 0.35).opacity(0.9)))
        .scaleEffect(1 + 0.04 * CGFloat(abs(sin(t * 6))))
    }

    // MARK: 残り時間

    @ViewBuilder private var timeView: some View {
        if let kind = model.kind {
            VStack(spacing: 3) {
                HStack(spacing: 4) {
                    Text(model.isRunning ? kind.icon : "⏸")
                    Text(TimerModel.format(model.remaining))
                        .monospacedDigit()
                }
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(.white)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.25))
                        Capsule().fill(kind.isBreak ? Color(red: 0.55, green: 0.85, blue: 0.75)
                                                    : Color(red: 1.0, green: 0.55, blue: 0.5))
                            .frame(width: geo.size.width * model.progress)
                    }
                }
                .frame(width: 70, height: 4)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.black.opacity(0.55)))
        } else if model.completedPomodoros > 0 {
            Text("🍅 × \(model.completedPomodoros)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.black.opacity(0.45)))
        }
    }

    // MARK: 見た目の計算

    @ViewBuilder private func petBody(_ mood: PetMood, _ t: Double) -> some View {
        switch model.character {
        case .mochi:
            SpriteCanvas(grid: grid(for: mood, t: t), pixel: pixel)
                .overlay {
                    if mood == .dizzy { mochiDizzyEyes(t) }
                }
        case .muffler:
            MufflerPetView(mood: mood, t: t)
        case .fuwari:
            FuwariPetView(mood: mood, t: t)
        case .pico:
            PicoPetView(mood: mood, t: t)
        case .sabo:
            SaboPetView(mood: mood, t: t)
        }
    }

    /// キャラの背の高さに合わせてエフェクトの高さをずらす
    private var headTop: CGFloat {
        switch model.character {
        case .mochi, .fuwari, .pico, .sabo: return 0
        case .muffler: return -22
        }
    }

    /// もちのぐるぐる目（ドット絵の上に重ねる）
    private func mochiDizzyEyes(_ t: Double) -> some View {
        Canvas { ctx, _ in
            for (col, dir) in [(4.0, 1.0), (11.0, -1.0)] {
                let center = CGPoint(x: (col + 0.5) * pixel, y: 7 * pixel)
                ctx.stroke(spiralPath(center: center, radius: 6.5, rotation: t * 9 * dir),
                           with: .color(Color(red: 0.17, green: 0.12, blue: 0.16)),
                           style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
        }
    }

    private func grid(for mood: PetMood, t: Double) -> [[Character]] {
        let blink = t.truncatingRemainder(dividingBy: 4.0) < 0.14
        switch mood {
        case .idle:
            return PetSprite.grid(eyes: blink ? .closed : .open, mouth: .smile)
        case .paused:
            return PetSprite.grid(eyes: blink ? .closed : .open, mouth: .flat)
        case .working:
            return PetSprite.grid(eyes: blink ? .closed : .focused, mouth: .flat)
        case .resting, .sleepy:
            return PetSprite.grid(eyes: .closed, mouth: .flat)
        case .celebrating:
            return PetSprite.grid(eyes: .happy, mouth: .open)
        case .petted:
            return PetSprite.grid(eyes: .happy, mouth: .smile)
        case .dizzy:
            return PetSprite.grid(eyes: .none, mouth: .open)
        }
    }

    private func bob(_ mood: PetMood, _ t: Double) -> CGFloat {
        switch mood {
        case .idle, .paused: return CGFloat(sin(t * 2.0)) * 2
        case .working: return CGFloat(sin(t * 7.0)) * 1.2
        case .resting, .sleepy: return 0
        case .celebrating: return -CGFloat(abs(sin(t * 7.0))) * 16
        case .petted: return -CGFloat(abs(sin(t * 10.0))) * 4
        case .dizzy: return 0
        }
    }

    private func squash(_ mood: PetMood, _ t: Double) -> (x: CGFloat, y: CGFloat) {
        switch mood {
        case .resting, .sleepy:
            // 寝息に合わせてふくらむ
            let s = CGFloat(sin(t * 1.6)) * 0.04
            return (1 + s, 1 - s)
        case .petted:
            let s = CGFloat(abs(sin(t * 10.0))) * 0.06
            return (1 + s, 1 - s)
        default:
            return (1, 1)
        }
    }

    @ViewBuilder private func effects(_ mood: PetMood, _ t: Double) -> some View {
        switch mood {
        case .resting, .sleepy:
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    let phase = (t * 0.5 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                    Text("z")
                        .font(.system(size: 10 + CGFloat(phase) * 8, weight: .heavy, design: .rounded))
                        .foregroundColor(Color(red: 0.55, green: 0.65, blue: 0.95))
                        .opacity(1 - phase)
                        .offset(x: 38 + CGFloat(phase) * 14, y: -40 - CGFloat(phase) * 26)
                }
            }
        case .celebrating:
            ZStack {
                ForEach(0..<6, id: \.self) { i in
                    let angle = Double(i) / 6 * 2 * .pi + t * 1.5
                    let pulse = 0.6 + 0.4 * abs(sin(t * 5 + Double(i)))
                    Text("✦")
                        .font(.system(size: 12 * CGFloat(pulse)))
                        .foregroundColor(i % 2 == 0 ? Color.yellow : Color(red: 1, green: 0.6, blue: 0.7))
                        .offset(x: CGFloat(cos(angle)) * 55, y: CGFloat(sin(angle)) * 30 - 30)
                }
            }
        case .petted:
            let phase = t.truncatingRemainder(dividingBy: 1)
            Text("♥")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color(red: 1, green: 0.4, blue: 0.5))
                .opacity(1 - phase)
                .offset(x: 30, y: -50 - CGFloat(phase) * 20)
        case .working:
            // 汗マーク（たまに）
            let phase = t.truncatingRemainder(dividingBy: 3.0)
            if phase < 1.2 {
                Text("💧")
                    .font(.system(size: 10))
                    .opacity(1 - phase / 1.2)
                    .offset(x: 36, y: -48 + CGFloat(phase) * 10)
            }
        case .paused:
            Text("…")
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .shadow(radius: 1)
                .offset(x: 36, y: -50)
        case .dizzy:
            // 頭のまわりを回る星
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    let a = t * 4 + Double(i) / 3 * 2 * .pi
                    let front = sin(a) > 0
                    Text("★")
                        .font(.system(size: front ? 13 : 9))
                        .foregroundColor(Color(red: 1, green: 0.85, blue: 0.3))
                        .opacity(front ? 1 : 0.6)
                        .offset(x: CGFloat(cos(a)) * 34, y: -52 + CGFloat(sin(a)) * 7)
                }
            }
        case .idle:
            EmptyView()
        }
    }
}
