# PetTimer 🐾

**English** | [日本語](README.ja.md)

<img src="docs/images/characters.gif" alt="The five characters: Mochi, Muffler, Fuwari, Pico and Sabo" width="100%">

A timer with a little pet that lives on your desktop.

<img src="docs/images/demo.gif" alt="Demo on a desktop: choosing a character from the right-click menu, starting a Pomodoro, the alarm, a nap during the break, petting, and shaking until it gets dizzy" width="100%">

*An illustrated desktop with the pet running on the app's real code. The timer is fast-forwarded.*

## Download

Get the latest version from [Releases](https://github.com/ogison/pet-timer/releases/latest).

| | File | How to install |
| --- | --- | --- |
| Mac (macOS 11 or later) | `PetTimer_x.y.z_universal.dmg` | Open it and drag PetTimer into Applications |
| Windows (10 / 11) | `PetTimer_x.y.z_x64-setup.exe` | Run it |

PetTimer isn't signed with a paid developer certificate, so your computer shows a warning the first time you open it. If you're happy to go ahead:

- **Mac**: Try to open PetTimer once, then go to System Settings → Privacy & Security and click "Open Anyway" in the Security section
- **Windows**: On "Windows protected your PC", click "More info" → "Run anyway"

## How to use

The first time you open PetTimer, your pet appears at the bottom right of your desktop.

| Action | What it does |
| --- | --- |
| Click | Pet it (or stop the alarm while it's ringing) |
| Double-click | Start a Pomodoro / pause / resume |
| Drag | Move it (its position is remembered) |
| Grab it and shake | Make it dizzy |
| Right-click | Open the menu |

You can also open the menu from the icon in the menu bar (system tray on Windows). Use that one to show or hide the pet.

- **🍅 Pomodoro**: 25 minutes of focus, then a 5-minute break, with a 15-minute break after every 4 sessions. Breaks start automatically. When a break ends, double-click to start the next focus session
- **⏱ Timer**: Pick from 1 to 60 minutes, or choose "Custom…" and type a time such as `12` (12 minutes) or `1:30` (1 minute 30 seconds)
- **🔔 Alarm**: Turn it on or off, set how long it rings (once / 10 seconds / until stopped, up to 1 minute), and choose from 6 sounds

## Languages

PetTimer is available in English and Japanese. It follows your system language at first (falling back to English if yours isn't supported), and you can switch at any time from "🌐 Language" in the menu. Your choice is remembered.

To add a language:

- Desktop version: add a block for the language code to `LOCALES` in `app/src/i18n.js` (missing translations are listed under `i18nProblems` in the `PET_TIMER_SELFTEST=1` log)
- Native macOS version: add it to `AppLanguage` and `Strings` in `Sources/PetTimer/Localization.swift` (missing translations are compile errors), and add the code to `CFBundleLocalizations` in `scripts/bundle.sh`

## Characters

Right-click → "🐾 Character" to switch. Your choice is remembered.

From left to right: idle, focus, paused, break, finished, petted, dizzy.

### Mochi

A round pixel-art pet with lots of expressions.

<img src="docs/images/mochi.gif" alt="Mochi in all seven states" width="100%">

### Muffler

A round head, a blank face and a purple scarf. Mostly deadpan, even when the timer finishes. Looks away and blushes when petted.

<img src="docs/images/muffler.gif" alt="Muffler in all seven states" width="100%">

### Fuwari

A shy, easily startled ghost that always floats a little. Fades while paused and hides its cheeks when petted.

<img src="docs/images/fuwari.gif" alt="Fuwari in all seven states" width="100%">

### Pico

A dutiful robot. Its LED eyes and chest lamp show the timer's state, and it recharges during breaks.

<img src="docs/images/pico.gif" alt="Pico in all seven states" width="100%">

### Sabo

An easygoing cactus. Ties on a headband only while focusing, and its flower blooms when it's happy.

<img src="docs/images/sabo.gif" alt="Sabo in all seven states" width="100%">

## Desktop version (Tauri / Mac & Windows) — `app/`

A timer that lives on your desktop as just a character, in a transparent window with no background.

```bash
cd app
npm install
npm run dev      # Run in development (set PET_TIMER_SELFTEST=1 to print a self-test log)
npm run build    # Build for distribution (Mac: .app / .dmg, Windows: .msi / .exe, built on Windows)
```

- Requirements: Node.js and Rust (with `~/.cargo/bin` on your PATH)
- Layout: `app/src/` (UI: index.html / style.css / app.js / i18n.js), `app/src-tauri/` (Rust side and window settings)
- Fast-forward for testing: set `localStorage.debugSpm = 1` in the developer tools, then reload (1 minute = 1 second)
- Releasing: update `version` in `app/src-tauri/tauri.conf.json`, then push a matching tag such as `v0.1.0`. GitHub Actions builds the Mac and Windows files and attaches them to a draft release, which you publish by hand

---

## Native macOS version (Swift) — legacy

A tiny pet with a timer that lives on your macOS desktop.
Its expressions and movements change with the state of the timer.

| State | What the pet does |
| --- | --- |
| Idle | Sways and blinks (dozes off after 2 minutes) |
| Focus (Pomodoro / timer) | Looks determined, jitters and sweats |
| Break | Sleeps soundly (Zzz) |
| Paused | "…" |
| Finished | Hops and sparkles, with a sound and a notification |
| Clicked | Enjoys being petted ♥ |

### Getting started

```bash
# For development (sound only, no Notification Center alerts)
swift run

# Bundle as an .app and launch it (with notifications; runs in the background without a Dock icon)
./scripts/bundle.sh
open build/PetTimer.app
```

You can fast-forward time for testing (1 minute = 1 second):

```bash
PET_TIMER_SECONDS_PER_MINUTE=1 swift run
```

### Controls

- **Drag**: Move the pet (its position is remembered)
- **Shake it around**: Makes it dizzy (spiral eyes and circling stars; it stays wobbly for a while after you let go)
- **Click**: Pet it
- **Double-click**: Pause / resume (starts a Pomodoro if nothing is running)
- **Right-click**, or the 🐾 in the menu bar: Open the menu
  - 🍅 Start Pomodoro (25 min focus / 5 min break, with a 15 min long break after every 4)
  - ⏱ Timer (presets from 1 to 60 minutes, or custom input such as `12` or `1:30`)
  - Pause, resume, skip, stop
  - 🔔 Alarm: on/off, duration (once / 10 seconds / until stopped, up to 1 min), sound (14 built-in macOS sounds; select to preview)
  - 🌐 Language: auto / 日本語 / English
  - Show / hide the pet

When the alarm rings, click the pet or open the menu to stop it.

In Pomodoro mode, the break starts automatically when a focus session ends. When the break is over, double-click to start the next focus session.

## License

[MIT](LICENSE)
