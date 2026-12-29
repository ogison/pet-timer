'use strict';
/*
 * 画面に出る文字列（多言語対応）
 *
 * 言語を追加するには、LOCALES に言語コード（'ko' など）のブロックを 1 つ足すだけでよい。
 * メニューの「言語」とシステム言語の自動判定には、ここにある言語がそのまま使われる。
 * キーの過不足は PET_TIMER_SELFTEST=1 の自己テスト（i18nProblems）で確認できる。
 *
 * セリフの吹き出しは折り返さないので、1 行は幅 190px（英字で 25 文字くらい）までにして、
 * 長いときは \n で改行する。
 */

const FALLBACK_LANG = 'en';

const LOCALES = {
  ja: {
    langName: '日本語',
    kinds: { work: '集中', shortBreak: '休憩', longBreak: '長い休憩', custom: 'タイマー' },
    status: {
      ringing: '🔔 鳴っています（クリックで止める）',
      running: (kind, time) => `${kind}中  残り ${time}`,
      paused: (kind, time) => `${kind}（一時停止）  残り ${time}`,
      awaitingNext: '休憩おわり — 次の集中を始めよう',
      idle: '待機中',
    },
    menu: {
      doneToday: (n) => `今日の🍅 × ${n}`,
      startPomodoro: (work, rest) => `🍅 ポモドーロ開始（${work}分 / ${rest}分）`,
      timer: '⏱ タイマー',
      minutes: (n) => `${n}分`,
      custom: 'カスタム…',
      pause: '⏸ 一時停止',
      resume: '▶︎ 再開',
      skip: '⏭ スキップ',
      stop: '⏹ 停止',
      character: '🐾 キャラクター',
      alarm: '🔔 アラーム',
      alarmOff: '🔕 アラーム（オフ）',
      soundOn: '鳴らす',
      lengthHeader: '鳴らし方',
      soundHeader: '音の種類（選ぶと試聴）',
      testSound: '▶︎ テスト再生',
      language: '🌐 言語 / Language',
      languageAuto: '自動（システムの言語）',
      togglePet: 'ペットを表示 / 隠す',
      resetPosition: 'ペットを右下に戻す',
      quit: '終了',
    },
    lengths: { once: '1回だけ', ten: '10秒間', until: '止めるまで（最大1分）' },
    sounds: { chime: 'チャイム', bell: 'ベル', beep: 'ピピピ', marimba: 'マリンバ', clock: '目覚まし', pop: 'ぽこぽこ' },
    clickToStop: '🔔 クリックで止める',
    customPlaceholder: '分 or 分:秒',
    characters: {
      mochi: {
        name: 'もち',
        lines: {
          greet: 'やあ！\n右クリックでメニューだよ',
          startWork: '集中モード！がんばろう',
          startCustom: (t) => `${t} はかるね`,
          pause: 'ひとやすみ…',
          resume: '再開！',
          stop: 'ストップしたよ',
          pet: ['えへへ', '♪', 'なでなで', 'もっと！'],
          shortBreak: 'おつかれ！休憩しよう',
          longBreak: '4回達成！ゆっくり休もう',
          breakOver: '休憩おわり！\nダブルクリックで再開',
          timeUp: '時間だよ！',
          dizzy: ['め、目がまわる〜', 'ぐるぐる〜', 'ふらふら…'],
          summon: 'よばれて飛び出て！',
        },
      },
      muffler: {
        name: 'マフラーくん',
        lines: {
          greet: '…どうも。\n右クリックでメニュー',
          startWork: '…やるか',
          startCustom: (t) => `…${t}ね`,
          pause: '…止めた',
          resume: '…続き',
          stop: '…やめるのね',
          pet: ['…なに', '…べつに', '………', '…悪くない'],
          shortBreak: '…おつかれ。休め',
          longBreak: '4回か。…やるじゃん',
          breakOver: '…休憩おわり。\nダブルクリックで再開',
          timeUp: '…時間',
          dizzy: ['…やめろ', '…おえ', '…世界がまわってる'],
          summon: '…呼んだ？',
        },
      },
      fuwari: {
        name: 'ふわり',
        lines: {
          greet: 'ひゃっ…こ、こんにちは\n右クリックでメニューだよ',
          startWork: 'こわいけど、がんばる！',
          startCustom: (t) => `${t}、見守ってるね`,
          pause: '消えちゃいそう…',
          resume: 'た、ただいま！',
          stop: 'おしまい？ほっ…',
          pet: ['ひゃっ', 'て、照れちゃう', 'ふわぁ…', 'さわれるの！？'],
          shortBreak: 'おつかれさま。ふわっと休憩',
          longBreak: '4回も！？\nゆっくり休んでね',
          breakOver: '休憩おわりみたい…\nダブルクリックで再開',
          timeUp: 'わっ！じ、時間だよ！',
          dizzy: ['ひゃあ〜', 'とんでっちゃう〜', 'ふわふわする…'],
        },
      },
      pico: {
        name: 'ピコ',
        lines: {
          greet: 'ピピッ！起動シマシタ\n右クリックでメニュー',
          startWork: '集中モード、起動！',
          startCustom: (t) => `${t} 計測開始`,
          pause: '一時停止中デス',
          resume: '処理ヲ再開シマス',
          stop: 'タイマー終了。了解！',
          pet: ['ピコッ♪', '好感度 +1', 'アタタカイ…', 'ピピピピ！'],
          shortBreak: '充電タイム デス',
          longBreak: '4回達成ヲ確認！\nフル充電シマショウ',
          breakOver: '充電カンリョウ！\nダブルクリックで再開',
          timeUp: 'ピピッ！時間デス！',
          dizzy: ['ジャイロ異常！', 'エラー…エラー…', '視界ガ回転中'],
        },
      },
      sabo: {
        name: 'サボ',
        lines: {
          greet: 'やあ〜、のんびりいこ\n右クリックでメニューね',
          startWork: 'サボ…らないよ！',
          startCustom: (t) => `${t}ね〜、りょうかい`,
          pause: 'ちょっとひなたぼっこ',
          resume: 'さて、ぼちぼち',
          stop: 'ま、そんな日もあるさ',
          pet: ['とげ、気をつけて〜', 'くすぐったいな〜', '花、咲いちゃう', 'お水もほしいな'],
          shortBreak: 'おつかれ〜。水のもう',
          longBreak: '4回も！えらい〜\nたっぷり休も',
          breakOver: '休憩おわりだって〜\nダブルクリックで再開',
          timeUp: '時間だよ〜',
          dizzy: ['鉢から抜ける〜', '土がこぼれる〜', 'おっとっと…'],
        },
      },
    },
  },

  en: {
    langName: 'English',
    kinds: { work: 'Focus', shortBreak: 'Break', longBreak: 'Long break', custom: 'Timer' },
    status: {
      ringing: '🔔 Ringing (click to stop)',
      running: (kind, time) => `${kind} — ${time} left`,
      paused: (kind, time) => `${kind} (paused) — ${time} left`,
      awaitingNext: 'Break over — ready for the next focus?',
      idle: 'Idle',
    },
    menu: {
      doneToday: (n) => `Today's 🍅 × ${n}`,
      startPomodoro: (work, rest) => `🍅 Start Pomodoro (${work} min / ${rest} min)`,
      timer: '⏱ Timer',
      minutes: (n) => `${n} min`,
      custom: 'Custom…',
      pause: '⏸ Pause',
      resume: '▶︎ Resume',
      skip: '⏭ Skip',
      stop: '⏹ Stop',
      character: '🐾 Character',
      alarm: '🔔 Alarm',
      alarmOff: '🔕 Alarm (off)',
      soundOn: 'Play sound',
      lengthHeader: 'Duration',
      soundHeader: 'Sound (select to preview)',
      testSound: '▶︎ Test alarm',
      language: '🌐 Language',
      languageAuto: 'Auto (system language)',
      togglePet: 'Show / hide pet',
      resetPosition: 'Move pet to bottom right',
      quit: 'Quit',
    },
    lengths: { once: 'Once', ten: '10 seconds', until: 'Until stopped (up to 1 min)' },
    sounds: { chime: 'Chime', bell: 'Bell', beep: 'Beep', marimba: 'Marimba', clock: 'Alarm clock', pop: 'Pop' },
    clickToStop: '🔔 Click to stop',
    customPlaceholder: 'min or m:ss',
    characters: {
      mochi: {
        name: 'Mochi',
        lines: {
          greet: 'Hi there!\nRight-click for menu',
          startWork: "Focus time! Let's go!",
          startCustom: (t) => `Timing ${t}!`,
          pause: 'Little breather…',
          resume: 'Back to it!',
          stop: 'Okay, stopped!',
          pet: ['Hehe', '♪', 'Pat pat', 'More!'],
          shortBreak: 'Nice work! Break time',
          longBreak: '4 done!\nTake a good long rest',
          breakOver: "Break's over!\nDouble-click to resume",
          timeUp: "Time's up!",
          dizzy: ['S-so dizzy~', 'Round and round~', 'Wobbly…'],
          summon: 'You called? Here I am!',
        },
      },
      muffler: {
        name: 'Muffler',
        lines: {
          greet: '…Hey.\nRight-click for menu',
          startWork: "…Let's do this",
          startCustom: (t) => `…${t}. Got it`,
          pause: '…Paused',
          resume: '…Continuing',
          stop: '…Giving up, huh',
          pet: ['…What', '…Whatever', '………', '…Not bad'],
          shortBreak: '…Good work. Rest',
          longBreak: '4, huh. …Impressive',
          breakOver: "…Break's over.\nDouble-click to resume",
          timeUp: '…Time',
          dizzy: ['…Stop it', '…Ugh', "…World's spinning"],
          summon: '…You called?',
        },
      },
      fuwari: {
        name: 'Fuwari',
        lines: {
          greet: 'Eek! Oh, h-hello…\nRight-click for menu',
          startWork: "Scary, but I'll try!",
          startCustom: (t) => `I'll watch over ${t}`,
          pause: "I'm fading…",
          resume: "I-I'm back!",
          stop: 'All done? Phew…',
          pet: ['Eep!', "I'm blushing…", 'Floaty…', 'You can touch me?!'],
          shortBreak: 'Well done. Float a while',
          longBreak: '4 already?!\nPlease rest well',
          breakOver: 'Um, break is over…\nDouble-click to resume',
          timeUp: "Boo! I-I mean, time's up!",
          dizzy: ['Eeeek~', 'Floating away~', 'So swirly…'],
        },
      },
      pico: {
        name: 'Pico',
        lines: {
          greet: 'Beep! Pico online\nRight-click for menu',
          startWork: 'Focus mode: ON',
          startCustom: (t) => `Counting down ${t}`,
          pause: 'Process paused',
          resume: 'Resuming process',
          stop: 'Timer ended. Roger!',
          pet: ['Bleep♪', 'Affection +1', 'Warmth detected', 'Beep beep!'],
          shortBreak: 'Time to recharge',
          longBreak: '4 sessions confirmed!\nFull recharge advised',
          breakOver: 'Recharge complete!\nDouble-click to resume',
          timeUp: "Beep! Time's up!",
          dizzy: ['Gyro malfunction!', 'Error… error…', 'Vision: spinning'],
        },
      },
      sabo: {
        name: 'Sabo',
        lines: {
          greet: 'Heya~ Take it easy\nRight-click for menu',
          startWork: 'No slacking… I promise!',
          startCustom: (t) => `${t}? Sure thing~`,
          pause: 'Soaking up some sun',
          resume: 'Welp, back at it',
          stop: 'Eh, one of those days',
          pet: ['Mind the spines~', 'That tickles~', "I'm blooming!", 'Got any water?'],
          shortBreak: 'Nice~ Grab some water',
          longBreak: '4 done, wow~\nTake a long one',
          breakOver: "Break's over, I guess~\nDouble-click to resume",
          timeUp: "Time's up~",
          dizzy: ["I'm coming unpotted~", 'Spilling my soil~', 'Whoa, whoa…'],
        },
      },
    },
  },
};

/** システムの優先言語から、対応している最初の言語を選ぶ（'en-US' → 'en'） */
function detectLang(preferred = navigator.languages || [navigator.language]) {
  for (const tag of preferred) {
    const base = String(tag).toLowerCase().split('-')[0];
    if (LOCALES[base]) return base;
  }
  return FALLBACK_LANG;
}

/** ja を基準に、各言語のキーの過不足と型違いを列挙する（自己テスト用） */
function i18nProblems() {
  const problems = [];
  const typeOf = (v) => (Array.isArray(v) ? 'array' : typeof v);
  const compare = (base, other, path) => {
    for (const key of new Set([...Object.keys(base), ...Object.keys(other)])) {
      const p = `${path}.${key}`;
      if (!(key in other)) problems.push(`missing ${p}`);
      else if (!(key in base)) problems.push(`unknown ${p}`);
      else if (typeOf(base[key]) !== typeOf(other[key])) problems.push(`type ${p}`);
      else if (typeOf(base[key]) === 'object') compare(base[key], other[key], p);
    }
  };
  for (const [lang, locale] of Object.entries(LOCALES)) compare(LOCALES.ja, locale, lang);
  return problems;
}
