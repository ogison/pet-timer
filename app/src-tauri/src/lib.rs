use tauri::{AppHandle, Manager};

/// アプリを終了する（メニューの「終了」）
#[tauri::command]
fn quit(app: AppHandle) {
    app.exit(0);
}

/// 開発時のログ出力用
#[tauri::command]
fn debug_log(msg: String) {
    println!("[pet] {msg}");
}

/// PET_TIMER_SELFTEST=1 で起動すると、フロント側が自己テストを実行する
#[tauri::command]
fn selftest_enabled() -> bool {
    std::env::var("PET_TIMER_SELFTEST").map(|v| v == "1").unwrap_or(false)
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .setup(|app| {
            // macOS: Dock に出さない常駐アプリにする
            #[cfg(target_os = "macos")]
            app.set_activation_policy(tauri::ActivationPolicy::Accessory);
            let _ = app.get_webview_window("pet");
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![quit, debug_log, selftest_enabled])
        .run(tauri::generate_context!())
        .expect("error while running PetTimer");
}
