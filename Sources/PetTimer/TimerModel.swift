import Foundation

enum SessionKind {
    case work, shortBreak, longBreak, custom

    var label: String {
        switch self {
        case .work: return L10n.current.session.work
        case .shortBreak: return L10n.current.session.shortBreak
        case .longBreak: return L10n.current.session.longBreak
        case .custom: return L10n.current.session.custom
        }
    }

    var icon: String {
        switch self {
        case .work: return "🍅"
        case .shortBreak, .longBreak: return "☕"
        case .custom: return "⏱"
        }
    }

    var isBreak: Bool { self == .shortBreak || self == .longBreak }
}

/// ペットの気分。タイマー状態と操作履歴から決まる。
enum PetMood {
    case idle, sleepy, working, resting, paused, celebrating, petted, dizzy
}

/// 一方向の動きの「折り返し」を数えるための追跡器
private struct AxisTracker {
    var extreme: CGFloat?
    var dir = 0

    /// threshold 以上戻ったら折り返しとみなして true
    mutating func feed(_ v: CGFloat, threshold: CGFloat = 30) -> Bool {
        guard let e = extreme else { extreme = v; return false }
        switch dir {
        case 1:
            if v > e { extreme = v } else if e - v > threshold { dir = -1; extreme = v; return true }
        case -1:
            if v < e { extreme = v } else if v - e > threshold { dir = 1; extreme = v; return true }
        default:
            if abs(v - e) > threshold { dir = v > e ? 1 : -1; extreme = v }
        }
        return false
    }
}

final class TimerModel: ObservableObject {
    // MARK: 設定
    let workMinutes: Double = 25
    let shortBreakMinutes: Double = 5
    let longBreakMinutes: Double = 15
    let longBreakEvery = 4
    /// デバッグ用: PET_TIMER_SECONDS_PER_MINUTE=1 にすると「1分 = 1秒」で動く
    let secondsPerMinute: Double = {
        if let v = ProcessInfo.processInfo.environment["PET_TIMER_SECONDS_PER_MINUTE"],
           let d = Double(v), d > 0 { return d }
        return 60
    }()

    // MARK: 状態
    @Published private(set) var kind: SessionKind?
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var total: TimeInterval = 0
    @Published private(set) var isRunning = false
    @Published private(set) var completedPomodoros = 0
    @Published private(set) var pomodoroMode = false
    @Published private(set) var awaitingNextWork = false
    @Published private(set) var bubble: String?
    /// アラームが鳴り続けているか（表示用）
    @Published var alarmRinging = false
    @Published var character: PetCharacter = {
        let raw = UserDefaults.standard.string(forKey: "petCharacter") ?? ""
        return PetCharacter(rawValue: raw) ?? .mochi
    }() {
        didSet {
            UserDefaults.standard.set(character.rawValue, forKey: "petCharacter")
            greet()
        }
    }

    private(set) var celebrateUntil: Date = .distantPast
    private(set) var pettedUntil: Date = .distantPast
    private(set) var lastInteraction = Date()
    private var bubbleUntil: Date = .distantPast
    private var endDate: Date?
    private var ticker: Timer?

    /// セッション完了時に呼ばれる（通知・サウンド用）
    var onFinish: ((SessionKind) -> Void)?

    init() {
        // 吹き出しの期限切れチェック用に常時ゆっくり回すタイマー
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
        say(character.line(.greet), for: 5)
    }

    var progress: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, 1 - remaining / total))
    }

    var hasSession: Bool { kind != nil }

    func mood(at now: Date) -> PetMood {
        if now < dizzyUntil { return .dizzy }
        if now < celebrateUntil { return .celebrating }
        if now < pettedUntil { return .petted }
        if let kind {
            if !isRunning { return .paused }
            return kind.isBreak ? .resting : .working
        }
        if now.timeIntervalSince(lastInteraction) > 120 { return .sleepy }
        return .idle
    }

    // MARK: 操作

    func startPomodoro() {
        pomodoroMode = true
        awaitingNextWork = false
        start(.work, seconds: workMinutes * secondsPerMinute)
        say(character.line(.startWork), for: 4)
    }

    func startCustom(minutes: Double) {
        pomodoroMode = false
        awaitingNextWork = false
        start(.custom, seconds: minutes * secondsPerMinute)
        say(character.line(.startCustom(Self.format(minutes * 60))), for: 4)
    }

    func pause() {
        guard isRunning, let endDate else { return }
        remaining = max(0, endDate.timeIntervalSinceNow)
        self.endDate = nil
        isRunning = false
        touch()
        say(character.line(.pause), for: 3)
    }

    func resume() {
        guard !isRunning, kind != nil, remaining > 0 else { return }
        endDate = Date().addingTimeInterval(remaining)
        isRunning = true
        touch()
        say(character.line(.resume), for: 2)
    }

    /// ダブルクリック: 一時停止/再開。何もなければポモドーロ開始。
    func toggle() {
        if isRunning { pause() }
        else if kind != nil { resume() }
        else { startPomodoro() }
    }

    func stop() {
        kind = nil
        endDate = nil
        isRunning = false
        remaining = 0
        total = 0
        pomodoroMode = false
        awaitingNextWork = false
        touch()
        say(character.line(.stop), for: 3)
    }

    /// ポモドーロの現在フェーズを飛ばす
    func skip() {
        guard kind != nil else { return }
        complete(countAsDone: false)
    }

    /// キャラクターや言語を切り替えたときのあいさつ
    func greet() {
        touch()
        say(character.line(.greet), for: 4)
    }

    func pet() {
        touch()
        pettedUntil = Date().addingTimeInterval(1.5)
        if bubble == nil || Date() > bubbleUntil {
            say(character.line(.pet), for: 1.5)
        }
        objectWillChange.send()
    }

    // MARK: ドラッグ（振り回し）

    private(set) var isDragging = false
    private(set) var dizzyUntil: Date = .distantPast
    private var dragVX: Double = 0
    private var lastDragPoint: CGPoint?
    private var lastDragTime = Date()
    private var releaseAngle: Double = 0
    private var releaseTime: Date = .distantPast
    private var trackX = AxisTracker()
    private var trackY = AxisTracker()
    private var reversals: [Date] = []

    func dragBegan() {
        isDragging = true
        dragVX = 0
        lastDragPoint = nil
        lastDragTime = Date()
        trackX = AxisTracker()
        trackY = AxisTracker()
        reversals.removeAll()
        touch()
    }

    /// p はスクリーン座標のマウス位置
    func dragMoved(to p: CGPoint) {
        let now = Date()
        if let lp = lastDragPoint {
            let dt = max(now.timeIntervalSince(lastDragTime), 1.0 / 240)
            dragVX = dragVX * 0.7 + Double(p.x - lp.x) / dt * 0.3
        }
        lastDragPoint = p
        lastDragTime = now

        if trackX.feed(p.x) { reversals.append(now) }
        if trackY.feed(p.y) { reversals.append(now) }
        reversals.removeAll { now.timeIntervalSince($0) > 1.5 }

        // 1.5秒以内に4回以上折り返したら目が回る
        if reversals.count >= 4 {
            if now >= dizzyUntil { say(character.line(.dizzy), for: 3) }
            dizzyUntil = min(max(dizzyUntil, now.addingTimeInterval(3)), now.addingTimeInterval(6))
        }
    }

    func dragEnded() {
        let now = Date()
        releaseAngle = swingAngle(at: now)
        releaseTime = now
        isDragging = false
        if now < dizzyUntil {
            // 離したあともしばらくふらふら
            dizzyUntil = max(dizzyUntil, now.addingTimeInterval(2.5))
        }
        touch()
    }

    /// 掴まれているときの振り子の角度（度）。頭のてっぺんを支点に、移動と逆向きに振れる。
    func swingAngle(at now: Date) -> Double {
        if isDragging {
            let decay = exp(-now.timeIntervalSince(lastDragTime) * 6)
            return min(40, max(-40, dragVX * decay * 0.03))
        }
        let dt = now.timeIntervalSince(releaseTime)
        guard dt < 3 else { return 0 }
        return releaseAngle * exp(-dt * 2.5) * cos(dt * 11)
    }

    // MARK: 内部

    private func start(_ kind: SessionKind, seconds: TimeInterval) {
        self.kind = kind
        total = seconds
        remaining = seconds
        endDate = Date().addingTimeInterval(seconds)
        isRunning = true
        touch()
    }

    private func touch() { lastInteraction = Date() }

    private func say(_ text: String, for duration: TimeInterval) {
        bubble = text
        bubbleUntil = Date().addingTimeInterval(duration)
    }

    private func sayUntilNextAction(_ text: String) {
        bubble = text
        bubbleUntil = .distantFuture
    }

    private func tick() {
        let now = Date()
        if bubble != nil, now > bubbleUntil { bubble = nil }
        guard isRunning, let endDate else { return }
        remaining = max(0, endDate.timeIntervalSince(now))
        if remaining <= 0 { complete(countAsDone: true) }
    }

    private func complete(countAsDone: Bool) {
        guard let finished = kind else { return }
        endDate = nil
        isRunning = false
        remaining = 0
        touch()
        if countAsDone {
            celebrateUntil = Date().addingTimeInterval(5)
            onFinish?(finished)
        }

        guard pomodoroMode else {
            kind = nil
            total = 0
            sayUntilNextAction(character.line(.timeUp))
            return
        }

        switch finished {
        case .work:
            if countAsDone { completedPomodoros += 1 }
            let isLong = completedPomodoros > 0 && completedPomodoros % longBreakEvery == 0
            start(isLong ? .longBreak : .shortBreak,
                  seconds: (isLong ? longBreakMinutes : shortBreakMinutes) * secondsPerMinute)
            say(character.line(isLong ? .longBreak : .shortBreak), for: 6)
        case .shortBreak, .longBreak:
            kind = nil
            total = 0
            awaitingNextWork = true
            sayUntilNextAction(character.line(.breakOver))
        case .custom:
            kind = nil
        }
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        if s >= 3600 {
            return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        }
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
