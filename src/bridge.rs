// Objects exposed to QML (module Fili.Carnet): Fili, the environment of the window (live theme, clipboard, the file given
// on the command line), the host of the Fili.UI kit; Note, the Markdown of a note as blocks (doc.rs) and the inline text
// of a block as rich text for the blocks that are not being edited.
#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(bool, light, READ, NOTIFY = theme_changed)]
        #[qproperty(QString, accent, READ, NOTIFY = theme_changed)]
        #[qproperty(i32, settings_rev, cxx_name = "settingsRev", READ, NOTIFY = theme_changed)]
        #[qproperty(bool, key_nav, cxx_name = "keyNav")]
        type Fili = super::FiliRust;

        #[qsignal]
        #[cxx_name = "themeChanged"]
        fn theme_changed(self: Pin<&mut Fili>);

        #[qinvokable]
        #[cxx_name = "themeJson"]
        fn theme_json(self: &Fili) -> QString;
        #[qinvokable]
        fn tr(self: &Fili, text: &QString) -> QString;
        // The note to open: the file given on the command line, else ~/Notes/Welcome.md (written the first time)
        #[qinvokable]
        #[cxx_name = "startFile"]
        fn start_file(self: &Fili) -> QString;
        #[qinvokable]
        #[cxx_name = "copyText"]
        fn copy_text(self: &Fili, text: &QString);
        // Plain text of the clipboard (wl-paste), empty when there is none
        #[qinvokable]
        #[cxx_name = "clipboardText"]
        fn clipboard_text(self: &Fili) -> QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        type Note = super::NoteRust;

        // The note at `path` as JSON {lead, no_final_newline, blocks: [...]} (doc.rs), or {"error": "..."}
        #[qinvokable]
        fn load(self: &Note, path: &QString) -> QString;
        // Writes the note (JSON as given by load, blocks edited) to `path`; the error, empty when written
        #[qinvokable]
        fn save(self: &Note, path: &QString, json: &QString) -> QString;
        // The file as it is, and the file written as given (the Markdown source view); the error, empty when written
        #[qinvokable]
        #[cxx_name = "readText"]
        fn read_text(self: &Note, path: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "writeText"]
        fn write_text(self: &Note, path: &QString, text: &QString) -> QString;
        // Markdown of the note or of some blocks (the same JSON)
        #[qinvokable]
        fn markdown(self: &Note, json: &QString) -> QString;
        // Markdown pasted or dropped, as a JSON list of blocks
        #[qinvokable]
        fn blocks(self: &Note, markdown: &QString) -> QString;
        // Inline Markdown of a block as the rich text of a Qt Text item
        #[qinvokable]
        fn html(self: &Note, text: &QString, accent: &QString) -> QString;
        // Inline Markdown of the block being edited as rich text with one character per source character: the formatting
        // shows while typing, the marks stay, greyed
        #[qinvokable]
        fn highlight(self: &Note, text: &QString, accent: &QString, muted: &QString) -> QString;
    }

    impl cxx_qt::Threading for Fili {}
    impl cxx_qt::Initialize for Fili {}
}

use std::{
    io::Write,
    path::PathBuf,
    pin::Pin,
    process::{Command, Stdio},
};

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;

use crate::{doc, theme};

fn state_dir() -> PathBuf {
    let home = std::env::var("HOME").unwrap_or_default();
    PathBuf::from(std::env::var("XDG_STATE_HOME").unwrap_or_else(|_| format!("{home}/.local/state"))).join("filigrane")
}

fn read_light() -> bool {
    std::fs::read_to_string(state_dir().join("theme")).is_ok_and(|t| t.trim() == "light")
}

fn read_accent() -> String {
    std::fs::read_to_string(state_dir().join("accent"))
        .map(|t| t.trim().to_string())
        .unwrap_or_else(|_| "default".into())
}

/// Waits for changes in a directory (inotify, blocked on read) and calls `then` until it returns false
fn watch_dir(dir: PathBuf, then: impl Fn() -> bool + Send + 'static) {
    std::thread::spawn(move || {
        let Ok(c) = std::ffi::CString::new(dir.as_os_str().as_encoded_bytes()) else {
            return;
        };
        // SAFETY: plain inotify calls on a descriptor owned by this thread
        let fd = unsafe { libc::inotify_init1(libc::IN_CLOEXEC) };
        if fd < 0
            || unsafe {
                libc::inotify_add_watch(fd, c.as_ptr(), libc::IN_CLOSE_WRITE | libc::IN_MOVED_TO | libc::IN_CREATE)
            } < 0
        {
            return;
        }
        let mut buf = [0u8; 4096];
        loop {
            if unsafe { libc::read(fd, buf.as_mut_ptr().cast(), buf.len()) } <= 0 || !then() {
                return;
            }
        }
    });
}

#[derive(Default)]
pub struct FiliRust {
    light: bool,
    accent: QString,
    settings_rev: i32,
    key_nav: bool,
}

impl cxx_qt::Initialize for qobject::Fili {
    fn initialize(mut self: Pin<&mut Self>) {
        self.as_mut().rust_mut().light = read_light();
        self.as_mut().rust_mut().accent = QString::from(&read_accent());
        let qt = self.qt_thread();
        if let Some(dir) = theme::path().parent() {
            watch_dir(dir.to_path_buf(), move || {
                qt.queue(|mut f| {
                    let rev = f.settings_rev.wrapping_add(1);
                    f.as_mut().rust_mut().settings_rev = rev;
                    f.as_mut().theme_changed();
                })
                .is_ok()
            });
        }
        let qt = self.qt_thread();
        watch_dir(state_dir(), move || {
            let (light, accent) = (read_light(), read_accent());
            qt.queue(move |mut f| {
                if f.light != light || f.accent.to_string() != accent {
                    f.as_mut().rust_mut().light = light;
                    f.as_mut().rust_mut().accent = QString::from(&accent);
                    f.as_mut().theme_changed();
                }
            })
            .is_ok()
        });
    }
}

const WELCOME: &str = include_str!("../data/Welcome.md");

impl qobject::Fili {
    pub fn theme_json(&self) -> QString {
        QString::from(&theme::theme_json())
    }

    pub fn tr(&self, text: &QString) -> QString {
        text.clone()
    }

    pub fn start_file(&self) -> QString {
        if let Some(f) = std::env::args().skip(1).find(|a| !a.starts_with("--")) {
            let p = std::path::absolute(&f).unwrap_or_else(|_| PathBuf::from(&f));
            return QString::from(&p.to_string_lossy().into_owned());
        }
        let home = std::env::var("HOME").unwrap_or_default();
        let path = PathBuf::from(home).join("Notes/Welcome.md");
        if !path.exists() {
            let _ = std::fs::create_dir_all(path.parent().unwrap_or(&path));
            let _ = std::fs::write(&path, WELCOME);
        }
        QString::from(&path.to_string_lossy().into_owned())
    }

    pub fn copy_text(&self, text: &QString) {
        if let Ok(mut child) = Command::new("wl-copy").stdin(Stdio::piped()).stdout(Stdio::null()).spawn() {
            if let Some(mut stdin) = child.stdin.take() {
                let _ = stdin.write_all(text.to_string().as_bytes());
            }
            // wl-copy forks to serve the clipboard: the parent ends at once
            let _ = child.wait();
        }
    }

    pub fn clipboard_text(&self) -> QString {
        Command::new("wl-paste")
            .args(["--no-newline", "--type", "text/plain"])
            .stderr(Stdio::null())
            .output()
            .ok()
            .filter(|o| o.status.success())
            .map(|o| QString::from(&String::from_utf8_lossy(&o.stdout).into_owned()))
            .unwrap_or_default()
    }
}

#[derive(Default)]
pub struct NoteRust;

fn doc_of(json: &QString) -> Result<doc::Doc, String> {
    serde_json::from_str(&json.to_string()).map_err(|e| e.to_string())
}

/// Written beside, then renamed: a crash never leaves half a note
fn write_atomic(path: &std::path::Path, text: &str) -> Result<(), String> {
    let tmp = path.with_extension("md.tmp");
    std::fs::write(&tmp, text).map_err(|e| e.to_string())?;
    std::fs::rename(&tmp, path).map_err(|e| e.to_string())
}

impl qobject::Note {
    pub fn load(&self, path: &QString) -> QString {
        let out = match std::fs::read_to_string(path.to_string()) {
            Ok(text) => serde_json::to_string(&doc::parse(&text)).unwrap_or_default(),
            Err(e) => serde_json::json!({ "error": e.to_string() }).to_string(),
        };
        QString::from(&out)
    }

    pub fn save(&self, path: &QString, json: &QString) -> QString {
        let result = doc_of(json).and_then(|d| write_atomic(&PathBuf::from(path.to_string()), &doc::write(&d)));
        QString::from(&result.err().unwrap_or_default())
    }

    pub fn read_text(&self, path: &QString) -> QString {
        QString::from(&std::fs::read_to_string(path.to_string()).unwrap_or_default())
    }

    pub fn write_text(&self, path: &QString, text: &QString) -> QString {
        QString::from(&write_atomic(&PathBuf::from(path.to_string()), &text.to_string()).err().unwrap_or_default())
    }

    pub fn markdown(&self, json: &QString) -> QString {
        QString::from(&doc_of(json).map(|d| doc::write(&d)).unwrap_or_default())
    }

    pub fn blocks(&self, markdown: &QString) -> QString {
        let d = doc::parse(&markdown.to_string());
        QString::from(&serde_json::to_string(&d.blocks).unwrap_or_default())
    }

    pub fn highlight(&self, text: &QString, accent: &QString, muted: &QString) -> QString {
        QString::from(&doc::highlight(&text.to_string(), &accent.to_string(), &muted.to_string()))
    }

    pub fn html(&self, text: &QString, accent: &QString) -> QString {
        QString::from(&doc::inline_html(&text.to_string(), &accent.to_string()))
    }
}
