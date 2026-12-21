// fili-notes: Carnet, the notes of Filigrane. Markdown files edited as blocks (doc.rs reads and writes them, the QML
// shows one block per row), in a folder of notes (vault.rs). `fili-notes ctl` sends a command to an open window.
use fili_ui as _;

mod attach;
// The cxx-qt bridge: its generated glue is unsafe by nature (cxx-qt-build accepts no attribute on the bridge itself, hence
// on the module); the hand-written code of the file has no unsafe block. The generated constructor returns a Box.
#[allow(unsafe_code, clippy::unnecessary_box_returns)]
mod bridge;
mod cards;
mod ctl;
mod export;
mod i18n;
mod insert;
mod links;
mod logs;
// libmpv, loaded on the first play: calls through its C function table, each with a SAFETY comment
#[allow(unsafe_code)]
mod player;
// The cxx-qt bridge of the video item (generated glue, as for `bridge`)
// cxx-qt's generated property setters compare the old float with the new one
#[allow(unsafe_code, clippy::unnecessary_box_returns, clippy::float_cmp)]
mod player_item;
mod schema;
mod state;
// The FFI calls without a safe wrapper (libc, a Qt symbol): see the file
#[allow(unsafe_code)]
mod sys;
mod tasks;
mod theme;
mod trash;
mod vault;
mod views;
mod window;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QString, QUrl};

// the command-line dispatch, one arm per command
#[allow(clippy::too_many_lines)]
fn main() {
    let args: Vec<String> = std::env::args().collect();
    match args.get(1).map(String::as_str) {
        Some("-V" | "--version") => {
            println!("fili-notes {}", env!("CARGO_PKG_VERSION"));
            return;
        }
        Some("-h" | "--help") => {
            println!(
                "fili-notes {}: Carnet, notes as Markdown files\n\nUsage: fili-notes [--no-header] [--no-footer] [FILE.md]   open the window\n       fili-notes --tasks                                 open it on the Tasks view\n       fili-notes capture [TEXT]                          add a thought to the note of the day\n       fili-notes capture --open TEXT                     add it, and show it in Carnet\n       fili-notes capture --selection                     propose what is selected in the focused application\n       fili-notes vault                                   the folder of the notes\n       fili-notes ctl [--pid PID] action NAME [ARG] | state | actions | open FILE | capture TEXT",
                env!("CARGO_PKG_VERSION")
            );
            return;
        }
        Some("vault") => {
            println!("{}", bridge::vault_root().display());
            return;
        }
        Some("ctl") => {
            match ctl::client(&args[2..]) {
                Ok(answer) => println!("{answer}"),
                Err(e) => {
                    eprintln!("fili-notes ctl: {e}");
                    std::process::exit(1);
                }
            }
            return;
        }
        // `capture --open TEXT` (Add to Note of Facteur): added, then shown in Carnet, the cursor after it
        Some("capture") if args.len() > 3 && args[2] == "--open" => {
            if let Err(e) = bridge::capture_and_show(&args[3..].join(" ")) {
                eprintln!("fili-notes capture: {e}");
                std::process::exit(1);
            }
            return;
        }
        // A thought given on the command line is added at once; without one, the small window asks for it
        Some("capture") if args.len() > 2 && args[2] != "--selection" => {
            if let Err(e) = bridge::deliver_capture(&args[2..].join(" ")) {
                eprintln!("fili-notes capture: {e}");
                std::process::exit(1);
            }
            return;
        }
        _ => {}
    }
    let capture = args.get(1).is_some_and(|a| a == "capture");
    // `capture --selection`: asked now, while the application it comes from still has the focus
    if capture && args.get(2).is_some_and(|a| a == "--selection") {
        let _ = bridge::PREFILL.set(links::selection());
    }
    // One window: a second launch brings it to the front (on the note given)
    let new_window = args.iter().any(|a| a == "--new-window");
    if let Some(pid) = ctl::windows().first().filter(|_| !capture && !new_window) {
        let file = bridge::start_file_of(&args[1..]);
        if !file.is_empty() {
            let _ = ctl::client(&["--pid".into(), pid.to_string(), "open".into(), file]);
        }
        // `--tasks` (the Tasks entry of the launcher): the open window turns to the Tasks view
        if args.iter().any(|a| a == "--tasks") {
            let _ = ctl::client(&[
                "--pid".into(),
                pid.to_string(),
                "action".into(),
                "show-tasks".into(),
            ]);
        }
        if window::focus_pid(*pid) {
            return;
        }
    }
    // Development (`make run`): the QML is read from the source folders instead of the binary. FILI_QML_DIR holds
    // Main.qml, FILI_UI_QML the kit. Both leave the environment: the applications started from here read the same names.
    let (qml_dir, ui_dir) = (
        std::env::var("FILI_QML_DIR").ok(),
        std::env::var("FILI_UI_QML").ok(),
    );
    // Nothing else runs yet (single thread, before the log and Qt start)
    crate::sys::set_env("FILI_QML_DIR", None);
    crate::sys::set_env("FILI_UI_QML", None);
    logs::init(
        "fili-notes",
        "filigrane-os/fili-notes",
        env!("CARGO_PKG_VERSION"),
        theme::incidents_on(),
    );
    logs::capture_qt();
    fili_ui::init_editor();
    // Through the portal, a file dialog is the one of the desktop (Casier). Set before the application object exists
    if std::env::var_os("QT_QPA_PLATFORMTHEME").is_none() {
        // Nothing else runs yet (single thread, before Qt starts)
        crate::sys::set_env("QT_QPA_PLATFORMTHEME", Some("xdgdesktopportal".as_ref()));
    }
    let mut app = QGuiApplication::new();
    // Wayland app-id (niri rules, fili-notes.desktop)
    // The capture window has its own app-id: the bar does not give it the menu of the window of notes
    let app_id = if capture {
        "fili-notes-capture"
    } else {
        "fili-notes"
    };
    QGuiApplication::set_desktop_file_name(&QString::from(app_id));
    let main_qml = if capture { "Capture.qml" } else { "Main.qml" };
    let mut engine = QQmlApplicationEngine::new();
    if let Some(mut engine) = engine.as_mut() {
        if let Some(dir) = ui_dir {
            engine.as_mut().add_import_path(&QString::from(&dir));
        }
        match qml_dir {
            Some(dir) => engine.load(&QUrl::from(&format!("file://{dir}/{main_qml}"))),
            None => engine.load(&QUrl::from(&format!(
                "qrc:/qt/qml/Fili/Carnet/qml/{main_qml}"
            ))),
        }
    }
    if let Some(app) = app.as_mut() {
        std::process::exit(app.exec());
    }
}

#[cfg(test)]
mod tests {
    use std::{collections::HashMap, fs};

    fn read(rel: &str) -> String {
        fs::read_to_string(format!("{}/{rel}", env!("CARGO_MANIFEST_DIR"))).unwrap()
    }

    fn qml_files() -> Vec<std::path::PathBuf> {
        fs::read_dir(format!("{}/qml", env!("CARGO_MANIFEST_DIR")))
            .unwrap()
            .map(|e| e.unwrap().path())
            .collect()
    }

    // A misspelled token does not fail at run time: the item just stays transparent
    #[test]
    fn every_theme_token_used_in_qml_is_defined() {
        let defined: Vec<String> = fs::read_to_string(env!("FILI_UI_THEME_QML"))
            .unwrap()
            .lines()
            .filter_map(|l| l.trim().strip_prefix("readonly property "))
            .filter_map(|l| Some(l.split(':').next()?.split_whitespace().last()?.to_string()))
            .chain(["alpha".to_string()])
            .collect();
        for path in qml_files() {
            let text = fs::read_to_string(&path).unwrap();
            for (i, _) in text.match_indices("FiliTheme.") {
                let name: String = text[i + 10..]
                    .chars()
                    .take_while(|c| c.is_alphanumeric() || *c == '_')
                    .collect();
                assert!(
                    defined.contains(&name),
                    "{}: FiliTheme.{name} is not defined",
                    path.display()
                );
            }
        }
    }

    // Name used from QML -> exposed or not, for every `fn` declared in the extern blocks of the bridge
    // rust and rest are the parsed line and its remainder
    #[allow(clippy::similar_names)]
    fn exposed_in(source: &str) -> HashMap<String, bool> {
        let lines: Vec<&str> = source.lines().map(str::trim).collect();
        let mut exposed = HashMap::new();
        for (i, l) in lines.iter().enumerate() {
            let Some(rest) = l
                .strip_prefix("fn ")
                .or_else(|| l.strip_prefix("unsafe fn "))
                // One line, or a long one cut after its "("
                .filter(|_| l.ends_with(';') || l.ends_with('('))
            else {
                continue;
            };
            let rust = rest.split('(').next().unwrap_or("");
            let mut attrs = Vec::new();
            let mut j = i;
            while j > 0 && lines[j - 1].starts_with("#[") {
                j -= 1;
                attrs.push(lines[j]);
            }
            let cxx = attrs.iter().find_map(|a| {
                a.strip_prefix("#[cxx_name = \"")
                    .and_then(|r| r.strip_suffix("\"]"))
            });
            let mut camel = String::new();
            let mut up = false;
            for c in rust.chars() {
                if c == '_' {
                    up = true;
                } else if up {
                    camel.extend(c.to_uppercase());
                    up = false;
                } else {
                    camel.push(c);
                }
            }
            let ok = attrs
                .iter()
                .any(|a| *a == "#[qinvokable]" || a.starts_with("#[qsignal"));
            exposed.insert(cxx.map(String::from).unwrap_or(camel), ok);
        }
        exposed
    }

    // A function the QML calls on Fili or the book but that is not exposed (#[qinvokable]) is a run-time TypeError that no
    // other test sees: the button just does nothing
    #[test]
    fn every_function_called_by_the_qml_is_exposed() {
        let exposed = exposed_in(&read("src/bridge.rs"));
        for obj in ["Fili.", "vault."] {
            for path in qml_files() {
                let text = fs::read_to_string(&path).unwrap();
                for (i, _) in text.match_indices(obj) {
                    if i > 0
                        && text[..i]
                            .chars()
                            .last()
                            .is_some_and(|c| c.is_alphanumeric() || c == '_' || c == '.')
                    {
                        continue;
                    }
                    let name: String = text[i + obj.len()..]
                        .chars()
                        .take_while(|c| c.is_alphanumeric() || *c == '_')
                        .collect();
                    if text[i + obj.len() + name.len()..].starts_with('(') {
                        assert!(
                            exposed.get(&name) == Some(&true),
                            "{}: {obj}{name}() is called but not exposed to QML (missing #[qinvokable])",
                            path.display()
                        );
                    }
                }
            }
        }
    }

    // The tour (data/Welcome.md) is what a new user reads: a shortcut added to the menu goes there too
    #[test]
    fn the_tour_names_every_shortcut_of_the_menu() {
        let tour = read("data/Welcome.md");
        let menu = read("shell/appmenu/fili-notes.json");
        let keys: Vec<&str> = menu
            .split("\"keys\": \"")
            .skip(1)
            .filter_map(|r| r.split('"').next())
            .collect();
        assert!(keys.len() > 10, "no shortcuts read from the menu");
        for k in keys {
            // The window panel is every application's, not a thing of Carnet
            assert!(
                k == "Ctrl+Shift+W" || tour.contains(k),
                "data/Welcome.md does not name {k}"
            );
        }
    }

    // What shows on hover is made transparent, not hidden: an item that takes the pointer as it appears ends the hover
    // that shows it, and Qt reports a binding loop on "visible"
    #[test]
    fn nothing_is_hidden_by_the_hover_that_shows_it() {
        for path in qml_files() {
            let text = fs::read_to_string(&path).unwrap();
            for line in text.lines().map(str::trim) {
                assert!(
                    !(line.starts_with("visible:") && line.contains(".hovered")),
                    "{}: use opacity instead: {line}",
                    path.display()
                );
            }
        }
    }

    // A QML file that build.rs does not list is "type not found" at run time
    #[test]
    fn every_qml_file_is_listed_in_build_rs() {
        let build = read("build.rs");
        for path in qml_files() {
            let name = path.file_name().unwrap().to_string_lossy().into_owned();
            assert!(
                build.contains(&format!("\"qml/{name}\"")),
                "{name} is not listed in build.rs"
            );
        }
    }
}
