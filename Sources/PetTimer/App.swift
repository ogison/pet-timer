import AppKit
import Combine
import SwiftUI
import UserNotifications

// MARK: - クロージャで動くメニュー項目

final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, enabled: Bool = true, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        isEnabled = enabled
    }

    required init(coder: NSCoder) { fatalError("not supported") }

    @objc private func fire() { handler() }
}

// MARK: - ペットを載せるビュー（ドラッグ・クリック処理）

final class PetHostingView: NSHostingView<PetRootView> {
    var onClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onMoved: ((NSPoint) -> Void)?
    var onDragBegan: (() -> Void)?
    var onMenuOpen: (() -> Void)?
    var onDragMoved: ((NSPoint) -> Void)?
    var onDragEnded: (() -> Void)?
    var menuProvider: (() -> NSMenu)?

    private var dragStartMouse: NSPoint?
    private var dragStartOrigin: NSPoint?
    private var dragged = false

    required init(rootView: PetRootView) { super.init(rootView: rootView) }
    required init?(coder: NSCoder) { fatalError("not supported") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = window?.frame.origin
        dragged = false
        if event.clickCount == 2 { onDoubleClick?() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStartMouse, let origin = dragStartOrigin else { return }
        let p = NSEvent.mouseLocation
        let dx = p.x - start.x, dy = p.y - start.y
        if !dragged, hypot(dx, dy) < 3 { return }
        if !dragged { onDragBegan?() }
        dragged = true
        window?.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy))
        onDragMoved?(p)
    }

    override func mouseUp(with event: NSEvent) {
        if dragged {
            onDragEnded?()
            if let origin = window?.frame.origin { onMoved?(origin) }
        } else if event.clickCount == 1 {
            onClick?()
        }
        dragStartMouse = nil
        dragStartOrigin = nil
    }

    override func rightMouseDown(with event: NSEvent) {
        onMenuOpen?()
        guard let menu = menuProvider?() else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
}

// MARK: - AppDelegate

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = TimerModel()
    private let alarm = AlarmPlayer()
    private var panel: NSPanel!
    private var statusItem: NSStatusItem!
    private var cancellables = Set<AnyCancellable>()
    private let originKey = "petWindowOrigin"

    private var canNotify: Bool { Bundle.main.bundleIdentifier != nil }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupPanel()
        setupStatusItem()

        model.onFinish = { [weak self] kind in self?.notifyFinished(kind) }
        alarm.onRingingChanged = { [weak self] ringing in self?.model.alarmRinging = ringing }

        if canNotify {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
    }

    // MARK: ペットウィンドウ

    private func setupPanel() {
        let size = NSSize(width: 170, height: 170)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        let host = PetHostingView(rootView: PetRootView(model: model))
        host.frame = NSRect(origin: .zero, size: size)
        host.onClick = { [weak self] in
            guard let self else { return }
            // 鳴っているときのクリックはアラーム停止
            if self.alarm.isRinging { self.alarm.stop() } else { self.model.pet() }
        }
        host.onDoubleClick = { [weak self] in
            guard let self else { return }
            // アラームを止めたクリックの続きでダブルクリック扱いになるのを防ぐ
            if Date().timeIntervalSince(self.alarm.lastStoppedAt) < 0.6 { return }
            self.alarm.stop()
            self.model.toggle()
        }
        host.onMenuOpen = { [weak self] in self?.alarm.stop() }
        host.onDragBegan = { [weak self] in self?.model.dragBegan() }
        host.onDragMoved = { [weak self] p in self?.model.dragMoved(to: p) }
        host.onDragEnded = { [weak self] in self?.model.dragEnded() }
        host.onMoved = { [weak self] origin in
            guard let self else { return }
            UserDefaults.standard.set(NSStringFromPoint(origin), forKey: self.originKey)
        }
        host.menuProvider = { [weak self] in self?.buildMenu() ?? NSMenu() }
        panel.contentView = host

        panel.setFrameOrigin(initialOrigin(for: size))
        panel.orderFrontRegardless()
    }

    private func initialOrigin(for size: NSSize) -> NSPoint {
        if let s = UserDefaults.standard.string(forKey: originKey) {
            let p = NSPointFromString(s)
            let visible = NSScreen.screens.contains { $0.visibleFrame.insetBy(dx: -40, dy: -40).contains(p) }
            if visible { return p }
        }
        let frame = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        return NSPoint(x: frame.maxX - size.width - 20, y: frame.minY + 10)
    }

    // MARK: メニューバー

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateStatusTitle()

        model.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateStatusTitle() }
            .store(in: &cancellables)
    }

    private func updateStatusTitle() {
        guard let button = statusItem?.button else { return }
        let text: String
        if model.alarmRinging {
            text = L10n.current.status.ringing
        } else if let kind = model.kind {
            text = "\(model.isRunning ? kind.icon : "⏸") \(TimerModel.format(model.remaining))"
        } else {
            text = "🐾"
        }
        button.attributedTitle = NSAttributedString(
            string: text,
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)]
        )
    }

    // メニューバーのメニューを開くたびに作り直す
    func menuNeedsUpdate(_ menu: NSMenu) {
        alarm.stop()
        menu.removeAllItems()
        for item in buildMenu().items {
            item.menu?.removeItem(item)
            menu.addItem(item)
        }
    }

    private func buildMenu() -> NSMenu {
        let strings = L10n.current
        let menu = NSMenu()
        menu.autoenablesItems = false

        // 現在の状態
        let status: String
        if let kind = model.kind {
            let describe = model.isRunning ? strings.status.running : strings.status.paused
            status = describe(kind.label, TimerModel.format(model.remaining))
        } else if model.awaitingNextWork {
            status = strings.status.awaitingNext
        } else {
            status = strings.status.idle
        }
        menu.addItem(ActionMenuItem(status, enabled: false) {})
        if model.completedPomodoros > 0 {
            menu.addItem(ActionMenuItem(strings.menu.doneToday(model.completedPomodoros), enabled: false) {})
        }
        menu.addItem(.separator())

        let pomodoroTitle = strings.menu.startPomodoro(Int(model.workMinutes), Int(model.shortBreakMinutes))
        menu.addItem(ActionMenuItem(pomodoroTitle) { [weak self] in self?.model.startPomodoro() })

        let timerItem = NSMenuItem(title: strings.menu.timer, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for m in [1.0, 3, 5, 10, 15, 30, 45, 60] {
            sub.addItem(ActionMenuItem(strings.menu.minutes(Int(m))) { [weak self] in self?.model.startCustom(minutes: m) })
        }
        sub.addItem(.separator())
        sub.addItem(ActionMenuItem(strings.menu.custom) { [weak self] in self?.askCustomTime() })
        timerItem.submenu = sub
        menu.addItem(timerItem)

        menu.addItem(.separator())
        if model.kind != nil {
            if model.isRunning {
                menu.addItem(ActionMenuItem(strings.menu.pause) { [weak self] in self?.model.pause() })
            } else {
                menu.addItem(ActionMenuItem(strings.menu.resume) { [weak self] in self?.model.resume() })
            }
            if model.pomodoroMode {
                menu.addItem(ActionMenuItem(strings.menu.skip) { [weak self] in self?.model.skip() })
            }
            menu.addItem(ActionMenuItem(strings.menu.stop) { [weak self] in self?.model.stop() })
            menu.addItem(.separator())
        }

        menu.addItem(buildSoundMenuItem())

        let charItem = NSMenuItem(title: strings.menu.character, action: nil, keyEquivalent: "")
        let charMenu = NSMenu()
        for c in PetCharacter.allCases {
            let item = ActionMenuItem(c.displayName) { [weak self] in self?.model.character = c }
            item.state = (model.character == c) ? .on : .off
            charMenu.addItem(item)
        }
        charItem.submenu = charMenu
        menu.addItem(charItem)
        menu.addItem(buildLanguageMenuItem())

        let visible = panel.isVisible
        menu.addItem(ActionMenuItem(visible ? strings.menu.hidePet : strings.menu.showPet) { [weak self] in
            guard let panel = self?.panel else { return }
            if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
        })
        menu.addItem(ActionMenuItem(strings.menu.resetPosition) { [weak self] in
            guard let self else { return }
            UserDefaults.standard.removeObject(forKey: self.originKey)
            self.panel.setFrameOrigin(self.initialOrigin(for: self.panel.frame.size))
            self.panel.orderFrontRegardless()
        })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(strings.menu.quit) { NSApp.terminate(nil) })
        return menu
    }

    // MARK: 言語設定

    private func buildLanguageMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: L10n.current.menu.language, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for lang in [nil] + AppLanguage.allCases.map(Optional.some) {
            let i = ActionMenuItem(lang?.nativeName ?? L10n.current.menu.languageAuto) { [weak self] in
                L10n.selected = lang
                self?.model.greet()
            }
            i.state = (L10n.selected == lang) ? .on : .off
            sub.addItem(i)
        }
        item.submenu = sub
        return item
    }

    // MARK: サウンド設定

    private func buildSoundMenuItem() -> NSMenuItem {
        let strings = L10n.current.menu
        let item = NSMenuItem(title: alarm.isEnabled ? strings.alarm : strings.alarmOff,
                              action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.autoenablesItems = false

        let toggle = ActionMenuItem(strings.soundOn) { [weak self] in
            guard let self else { return }
            self.alarm.isEnabled.toggle()
            if self.alarm.isEnabled { self.alarm.preview(self.alarm.soundName) }
        }
        toggle.state = alarm.isEnabled ? .on : .off
        sub.addItem(toggle)
        sub.addItem(.separator())

        sub.addItem(ActionMenuItem(strings.lengthHeader, enabled: false) {})
        for len in AlarmPlayer.Length.allCases {
            let i = ActionMenuItem("　" + len.label, enabled: alarm.isEnabled) { [weak self] in
                self?.alarm.length = len
            }
            i.state = (alarm.length == len) ? .on : .off
            sub.addItem(i)
        }
        sub.addItem(.separator())

        sub.addItem(ActionMenuItem(strings.soundHeader, enabled: false) {})
        for name in AlarmPlayer.soundNames {
            let i = ActionMenuItem("　" + name, enabled: alarm.isEnabled) { [weak self] in
                self?.alarm.soundName = name
                self?.alarm.preview(name)
            }
            i.state = (alarm.soundName == name) ? .on : .off
            sub.addItem(i)
        }
        sub.addItem(.separator())
        sub.addItem(ActionMenuItem(strings.testSound, enabled: alarm.isEnabled) { [weak self] in
            self?.alarm.start()
        })

        item.submenu = sub
        return item
    }

    // MARK: カスタム時間入力

    private func askCustomTime() {
        NSApp.activate(ignoringOtherApps: true)
        let strings = L10n.current.customTime
        let alert = NSAlert()
        alert.messageText = strings.title
        alert.informativeText = strings.message
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        field.stringValue = "10"
        alert.accessoryView = field
        alert.addButton(withTitle: strings.start)
        alert.addButton(withTitle: strings.cancel)
        alert.window.initialFirstResponder = field

        guard alert.runModal() == .alertFirstButtonReturn,
              let minutes = Self.parseMinutes(field.stringValue), minutes > 0 else { return }
        model.startCustom(minutes: minutes)
    }

    static func parseMinutes(_ raw: String) -> Double? {
        let s = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "：", with: ":")
        let parts = s.split(separator: ":")
        if parts.count == 2, let m = Double(parts[0]), let sec = Double(parts[1]) {
            return m + sec / 60
        }
        return Double(s.replacingOccurrences(of: ",", with: "."))
    }

    // MARK: 完了通知

    private func notifyFinished(_ kind: SessionKind) {
        alarm.start()
        panel.orderFrontRegardless()

        guard canNotify else { return }
        let content = UNMutableNotificationContent()
        let notices = L10n.current.notices
        let notice: Strings.Notice
        switch kind {
        case .work: notice = notices.work
        case .shortBreak, .longBreak: notice = notices.rest
        case .custom: notice = notices.custom
        }
        content.title = notice.title
        content.body = notice.body
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}
