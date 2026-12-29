import Foundation

// MARK: - 言語設定

/// 対応言語。追加するときは case と nativeName / strings を足す（訳し漏れはコンパイルエラーになる）。
/// scripts/bundle.sh の CFBundleLocalizations にも同じコードを加える。
enum AppLanguage: String, CaseIterable {
    case ja, en

    /// メニューに出す、その言語自身での呼び名
    var nativeName: String {
        switch self {
        case .ja: return "日本語"
        case .en: return "English"
        }
    }

    var strings: Strings {
        switch self {
        case .ja: return .ja
        case .en: return .en
        }
    }

    /// システムの優先言語のうち、対応している最初の言語（"en-US" → .en）。なければ英語。
    static func detect(from preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        for tag in preferred {
            let base = tag.lowercased().split(separator: "-").first.map(String.init) ?? ""
            if let lang = AppLanguage(rawValue: base) { return lang }
        }
        return .en
    }
}

enum L10n {
    private static let key = "language"

    /// メニューで選んだ言語。nil はシステムの言語に合わせる。
    static var selected: AppLanguage? = UserDefaults.standard.string(forKey: key).flatMap(AppLanguage.init(rawValue:)) {
        didSet { UserDefaults.standard.set(selected?.rawValue, forKey: key) }
    }

    /// 現在の言語の文字列
    static var current: Strings { (selected ?? .detect()).strings }
}

// MARK: - 画面に出る文字列

struct Strings {
    struct Session {
        let work, shortBreak, longBreak, custom: String
    }

    struct Status {
        let running: (_ kind: String, _ time: String) -> String
        let paused: (_ kind: String, _ time: String) -> String
        let awaitingNext, idle: String
        /// メニューバーの、アラームが鳴っているときの表示
        let ringing: String
    }

    struct Menu {
        let doneToday: (Int) -> String
        let startPomodoro: (_ work: Int, _ rest: Int) -> String
        let timer: String
        let minutes: (Int) -> String
        let custom, pause, resume, skip, stop: String
        let character, showPet, hidePet, resetPosition: String
        let alarm, alarmOff, soundOn, lengthHeader, soundHeader, testSound: String
        let language, languageAuto, quit: String
    }

    struct AlarmLength {
        let once, tenSeconds, untilStopped: String
    }

    struct CustomTime {
        let title, message, start, cancel: String
    }

    struct Notice {
        let title, body: String
    }

    struct Notices {
        let work, rest, custom: Notice
    }

    /// 吹き出しは折り返さないので、1 行は幅 150pt（英字で 23 文字くらい）、全体で 2 行までにする。
    struct Character {
        let name, greet, startWork: String
        let startCustom: (_ time: String) -> String
        let pause, resume, stop: String
        let pet: [String]
        let shortBreak, longBreak, breakOver, timeUp: String
        let dizzy: [String]
    }

    let session: Session
    let status: Status
    let menu: Menu
    let alarmLength: AlarmLength
    let customTime: CustomTime
    let notices: Notices
    let clickToStop: String
    let mochi, muffler, fuwari, pico, sabo: Character
}

// MARK: - 日本語

extension Strings {
    static let ja = Strings(
        session: Session(work: "集中", shortBreak: "休憩", longBreak: "長い休憩", custom: "タイマー"),
        status: Status(
            running: { "\($0)中 残り \($1)" },
            paused: { "\($0)（一時停止） 残り \($1)" },
            awaitingNext: "休憩終わり — 次の集中を始めよう",
            idle: "待機中",
            ringing: "🔔 時間だよ"
        ),
        menu: Menu(
            doneToday: { "今日の🍅 × \($0)" },
            startPomodoro: { "🍅 ポモドーロ開始（\($0)分 / \($1)分）" },
            timer: "⏱ タイマー",
            minutes: { "\($0)分" },
            custom: "カスタム…",
            pause: "⏸ 一時停止",
            resume: "▶︎ 再開",
            skip: "⏭ スキップ",
            stop: "⏹ 停止",
            character: "🐾 キャラクター",
            showPet: "ペットを表示",
            hidePet: "ペットを隠す",
            resetPosition: "ペットを右下に戻す",
            alarm: "🔔 アラーム音",
            alarmOff: "🔕 アラーム音（オフ）",
            soundOn: "鳴らす",
            lengthHeader: "鳴らし方",
            soundHeader: "音の種類（選ぶと試聴）",
            testSound: "▶︎ テスト再生",
            language: "🌐 言語 / Language",
            languageAuto: "自動（システムの言語）",
            quit: "終了"
        ),
        alarmLength: AlarmLength(once: "1回だけ", tenSeconds: "10秒間", untilStopped: "止めるまで（最大1分）"),
        customTime: CustomTime(
            title: "タイマーの時間",
            message: "分（例: 12）または 分:秒（例: 1:30）で入力してね",
            start: "スタート",
            cancel: "キャンセル"
        ),
        notices: Notices(
            work: Notice(title: "🍅 集中おわり！", body: "おつかれさま。休憩しよう。"),
            rest: Notice(title: "☕ 休憩おわり", body: "次の集中を始めよう。"),
            custom: Notice(title: "⏱ 時間だよ！", body: "タイマーが終了しました。")
        ),
        clickToStop: "クリックで止める",
        mochi: Character(
            name: "もち（ドット絵）",
            greet: "やあ！\n右クリックでメニューだよ",
            startWork: "集中モード！がんばろう",
            startCustom: { "\($0) はかるね" },
            pause: "ひとやすみ…",
            resume: "再開！",
            stop: "ストップしたよ",
            pet: ["えへへ", "♪", "なでなで", "もっと！"],
            shortBreak: "おつかれ！休憩しよう",
            longBreak: "4回達成！ゆっくり休もう",
            breakOver: "休憩おわり！\nダブルクリックで再開",
            timeUp: "時間だよ！",
            dizzy: ["め、目がまわる〜", "ぐるぐる〜", "ふらふら…"]
        ),
        muffler: Character(
            name: "マフラーくん（無表情）",
            greet: "…どうも。\n右クリックでメニュー",
            startWork: "…やるか",
            startCustom: { "…\($0)ね" },
            pause: "…止めた",
            resume: "…続き",
            stop: "…やめるのね",
            pet: ["…なに", "…べつに", "………", "…悪くない"],
            shortBreak: "…おつかれ。休め",
            longBreak: "4回か。…やるじゃん",
            breakOver: "…休憩おわり。\nダブルクリックで再開",
            timeUp: "…時間",
            dizzy: ["…やめろ", "…おえ", "…世界がまわってる"]
        ),
        fuwari: Character(
            name: "ふわり（おばけ）",
            greet: "ひゃっ…こ、こんにちは\n右クリックでメニューだよ",
            startWork: "こわいけど、がんばる！",
            startCustom: { "\($0)、見守ってるね" },
            pause: "消えちゃいそう…",
            resume: "た、ただいま！",
            stop: "おしまい？ほっ…",
            pet: ["ひゃっ", "て、照れちゃう", "ふわぁ…", "さわれるの！？"],
            shortBreak: "おつかれさま。\nふわっと休憩",
            longBreak: "4回も！？\nゆっくり休んでね",
            breakOver: "休憩おわりみたい…\nダブルクリックで再開",
            timeUp: "わっ！じ、時間だよ！",
            dizzy: ["ひゃあ〜", "とんでっちゃう〜", "ふわふわする…"]
        ),
        pico: Character(
            name: "ピコ（ロボット）",
            greet: "ピピッ！起動シマシタ\n右クリックでメニュー",
            startWork: "集中モード、起動！",
            startCustom: { "\($0) 計測開始" },
            pause: "一時停止中デス",
            resume: "処理ヲ再開シマス",
            stop: "タイマー終了。了解！",
            pet: ["ピコッ♪", "好感度 +1", "アタタカイ…", "ピピピピ！"],
            shortBreak: "充電タイム デス",
            longBreak: "4回達成ヲ確認！\nフル充電シマショウ",
            breakOver: "充電カンリョウ！\nダブルクリックで再開",
            timeUp: "ピピッ！時間デス！",
            dizzy: ["ジャイロ異常！", "エラー…エラー…", "視界ガ回転中"]
        ),
        sabo: Character(
            name: "サボ（サボテン）",
            greet: "やあ〜、のんびりいこ\n右クリックでメニューね",
            startWork: "サボ…らないよ！",
            startCustom: { "\($0)ね〜、りょうかい" },
            pause: "ちょっとひなたぼっこ",
            resume: "さて、ぼちぼち",
            stop: "ま、そんな日もあるさ",
            pet: ["とげ、気をつけて〜", "くすぐったいな〜", "花、咲いちゃう", "お水もほしいな"],
            shortBreak: "おつかれ〜。水のもう",
            longBreak: "4回も！えらい〜\nたっぷり休も",
            breakOver: "休憩おわりだって〜\nダブルクリックで再開",
            timeUp: "時間だよ〜",
            dizzy: ["鉢から抜ける〜", "土がこぼれる〜", "おっとっと…"]
        )
    )
}

// MARK: - English

extension Strings {
    static let en = Strings(
        session: Session(work: "Focus", shortBreak: "Break", longBreak: "Long break", custom: "Timer"),
        status: Status(
            running: { "\($0) — \($1) left" },
            paused: { "\($0) (paused) — \($1) left" },
            awaitingNext: "Break over — ready for the next focus?",
            idle: "Idle",
            ringing: "🔔 Time's up"
        ),
        menu: Menu(
            doneToday: { "Today's 🍅 × \($0)" },
            startPomodoro: { "🍅 Start Pomodoro (\($0) min / \($1) min)" },
            timer: "⏱ Timer",
            minutes: { "\($0) min" },
            custom: "Custom…",
            pause: "⏸ Pause",
            resume: "▶︎ Resume",
            skip: "⏭ Skip",
            stop: "⏹ Stop",
            character: "🐾 Character",
            showPet: "Show pet",
            hidePet: "Hide pet",
            resetPosition: "Move pet to bottom right",
            alarm: "🔔 Alarm",
            alarmOff: "🔕 Alarm (off)",
            soundOn: "Play sound",
            lengthHeader: "Duration",
            soundHeader: "Sound (select to preview)",
            testSound: "▶︎ Test alarm",
            language: "🌐 Language",
            languageAuto: "Auto (system language)",
            quit: "Quit"
        ),
        alarmLength: AlarmLength(once: "Once", tenSeconds: "10 seconds", untilStopped: "Until stopped (up to 1 min)"),
        customTime: CustomTime(
            title: "Timer length",
            message: "Enter minutes (e.g. 12) or minutes:seconds (e.g. 1:30)",
            start: "Start",
            cancel: "Cancel"
        ),
        notices: Notices(
            work: Notice(title: "🍅 Focus done!", body: "Nice work. Time for a break."),
            rest: Notice(title: "☕ Break's over", body: "Let's start the next focus."),
            custom: Notice(title: "⏱ Time's up!", body: "Your timer has finished.")
        ),
        clickToStop: "Click to stop",
        mochi: Character(
            name: "Mochi (pixel art)",
            greet: "Hi there!\nRight-click for menu",
            startWork: "Focus time! Let's go!",
            startCustom: { "Timing \($0)!" },
            pause: "Little breather…",
            resume: "Back to it!",
            stop: "Okay, stopped!",
            pet: ["Hehe", "♪", "Pat pat", "More!"],
            shortBreak: "Nice work! Break time",
            longBreak: "4 done!\nTake a good long rest",
            breakOver: "Break's over!\nDouble-click to resume",
            timeUp: "Time's up!",
            dizzy: ["S-so dizzy~", "Round and round~", "Wobbly…"]
        ),
        muffler: Character(
            name: "Muffler (deadpan)",
            greet: "…Hey.\nRight-click for menu",
            startWork: "…Let's do this",
            startCustom: { "…\($0). Got it" },
            pause: "…Paused",
            resume: "…Continuing",
            stop: "…Giving up, huh",
            pet: ["…What", "…Whatever", "………", "…Not bad"],
            shortBreak: "…Good work. Rest",
            longBreak: "4, huh. …Impressive",
            breakOver: "…Break's over.\nDouble-click to resume",
            timeUp: "…Time",
            dizzy: ["…Stop it", "…Ugh", "…World's spinning"]
        ),
        fuwari: Character(
            name: "Fuwari (ghost)",
            greet: "Eek! Oh, h-hello…\nRight-click for menu",
            startWork: "Scary, but I'll try!",
            startCustom: { "I'll watch over \($0)" },
            pause: "I'm fading…",
            resume: "I-I'm back!",
            stop: "All done? Phew…",
            pet: ["Eep!", "I'm blushing…", "Floaty…", "You can touch me?!"],
            shortBreak: "Well done. Float a while",
            longBreak: "4 already?!\nPlease rest well",
            breakOver: "Um, break is over…\nDouble-click to resume",
            timeUp: "Boo! I-I mean, time's up!",
            dizzy: ["Eeeek~", "Floating away~", "So swirly…"]
        ),
        pico: Character(
            name: "Pico (robot)",
            greet: "Beep! Pico online\nRight-click for menu",
            startWork: "Focus mode: ON",
            startCustom: { "Counting down \($0)" },
            pause: "Process paused",
            resume: "Resuming process",
            stop: "Timer ended. Roger!",
            pet: ["Bleep♪", "Affection +1", "Warmth detected", "Beep beep!"],
            shortBreak: "Time to recharge",
            longBreak: "4 sessions confirmed!\nFull recharge advised",
            breakOver: "Recharge complete!\nDouble-click to resume",
            timeUp: "Beep! Time's up!",
            dizzy: ["Gyro malfunction!", "Error… error…", "Vision: spinning"]
        ),
        sabo: Character(
            name: "Sabo (cactus)",
            greet: "Heya~ Take it easy\nRight-click for menu",
            startWork: "No slacking… I promise!",
            startCustom: { "\($0)? Sure thing~" },
            pause: "Soaking up some sun",
            resume: "Welp, back at it",
            stop: "Eh, one of those days",
            pet: ["Mind the spines~", "That tickles~", "I'm blooming!", "Got any water?"],
            shortBreak: "Nice~ Grab some water",
            longBreak: "4 done, wow~\nTake a long one",
            breakOver: "Break's over, I guess~\nDouble-click to resume",
            timeUp: "Time's up~",
            dizzy: ["I'm coming unpotted~", "Spilling my soil~", "Whoa, whoa…"]
        )
    )
}
