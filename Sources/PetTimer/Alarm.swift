import AppKit

/// タイマー完了時に鳴らすアラーム。設定は UserDefaults に保存する。
final class AlarmPlayer {
    static let soundNames = ["Glass", "Hero", "Ping", "Submarine", "Funk", "Purr", "Blow",
                             "Bottle", "Frog", "Pop", "Morse", "Sosumi", "Tink", "Basso"]

    enum Length: String, CaseIterable {
        case once, tenSeconds, untilStopped

        var label: String {
            switch self {
            case .once: return L10n.current.alarmLength.once
            case .tenSeconds: return L10n.current.alarmLength.tenSeconds
            case .untilStopped: return L10n.current.alarmLength.untilStopped
            }
        }

        var maxDuration: TimeInterval {
            switch self {
            case .once: return 0
            case .tenSeconds: return 10
            case .untilStopped: return 60
            }
        }
    }

    private let defaults = UserDefaults.standard

    var isEnabled: Bool {
        get { defaults.object(forKey: "alarmEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "alarmEnabled") }
    }

    var soundName: String {
        get { defaults.string(forKey: "alarmSound").flatMap { Self.soundNames.contains($0) ? $0 : nil } ?? "Glass" }
        set { defaults.set(newValue, forKey: "alarmSound") }
    }

    var length: Length {
        get { defaults.string(forKey: "alarmLength").flatMap(Length.init(rawValue:)) ?? .untilStopped }
        set { defaults.set(newValue.rawValue, forKey: "alarmLength") }
    }

    /// 鳴り始め / 鳴り止みを通知（ペットの表示用）
    var onRingingChanged: ((Bool) -> Void)?

    private var sound: NSSound?
    private var timer: Timer?
    private var startedAt = Date()
    private(set) var lastStoppedAt: Date = .distantPast

    var isRinging: Bool { timer != nil }

    func start() {
        stop()
        guard isEnabled, let s = NSSound(named: soundName) else { return }
        sound = s
        startedAt = Date()
        s.play()

        let limit = length.maxDuration
        guard limit > 0 else { return }
        let interval = max(s.duration, 0.6) + 0.5
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self, let sound = self.sound else { return }
            if Date().timeIntervalSince(self.startedAt) >= limit {
                self.stop()
                return
            }
            sound.stop()
            sound.play()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        onRingingChanged?(true)
    }

    func stop() {
        let wasRinging = isRinging
        timer?.invalidate()
        timer = nil
        sound?.stop()
        sound = nil
        if wasRinging {
            lastStoppedAt = Date()
            onRingingChanged?(false)
        }
    }

    /// メニューで選んだ音を試し聴き
    func preview(_ name: String) {
        NSSound(named: name)?.play()
    }
}
