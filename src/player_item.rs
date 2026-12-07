// The QML object `NoteScreen` (module Fili.Carnet): plays a file with src/player.rs. The pictures of a video go to the
// runtime folder (memory) as BMP files, two names in turn, that a QML Image reads. The QML calls `tick()` while it shows.
use crate::player::{Mpv, bmp};
use core::pin::Pin;
use cxx_qt::CxxQtType;
use cxx_qt_lib::QString;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU32, Ordering};

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }
    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qproperty(bool, playing)]
        #[qproperty(f64, position)]
        #[qproperty(f64, duration)]
        #[qproperty(QString, frame)]
        type NoteScreen = super::NoteScreenRust;

        // Starts a file; false when it cannot be played
        #[qinvokable]
        fn open(self: Pin<&mut NoteScreen>, path: &QString, video: bool) -> bool;
        // The state, and the picture at this size when there is a new one
        #[qinvokable]
        fn tick(self: Pin<&mut NoteScreen>, width: i32, height: i32);
        #[qinvokable]
        fn toggle(self: Pin<&mut NoteScreen>);
        #[qinvokable]
        fn seek(self: Pin<&mut NoteScreen>, seconds: f64);
    }
}

#[derive(Default)]
pub struct NoteScreenRust {
    playing: bool,
    position: f64,
    duration: f64,
    frame: QString,
    mpv: Option<Mpv>,
    // The two files of the pictures, without extension; empty before the first video
    files: Option<PathBuf>,
    turn: bool,
    size: (i32, i32),
}

impl NoteScreenRust {
    fn picture(&self, turn: bool) -> Option<PathBuf> {
        let name = self.files.as_ref()?;
        let mut file = name.clone().into_os_string();
        file.push(if turn { "-b.bmp" } else { "-a.bmp" });
        Some(PathBuf::from(file))
    }
}

impl Drop for NoteScreenRust {
    fn drop(&mut self) {
        for file in [self.picture(false), self.picture(true)]
            .into_iter()
            .flatten()
        {
            let _ = std::fs::remove_file(file);
        }
    }
}

/// A name of its own for the pictures of one player, in the runtime folder of the session
fn files() -> Option<PathBuf> {
    static NEXT: AtomicU32 = AtomicU32::new(0);
    let runtime = std::env::var_os("XDG_RUNTIME_DIR")?;
    let n = NEXT.fetch_add(1, Ordering::Relaxed);
    Some(PathBuf::from(runtime).join(format!("fili-notes-frame-{}-{n}", std::process::id())))
}

impl qobject::NoteScreen {
    pub fn open(mut self: Pin<&mut Self>, path: &QString, video: bool) -> bool {
        let mpv = Mpv::open(&path.to_string(), video);
        let ok = mpv.is_some();
        let mut rust = self.as_mut().rust_mut();
        rust.mpv = mpv;
        if video && rust.files.is_none() {
            rust.files = files();
        }
        self.set_playing(ok);
        ok
    }

    pub fn tick(mut self: Pin<&mut Self>, width: i32, height: i32) {
        let resized = (width, height) != self.size;
        let Some(mpv) = self.mpv.as_ref() else {
            return;
        };
        let number = |name| mpv.get(name).parse::<f64>().unwrap_or(0.0);
        let (position, duration) = (number(c"time-pos"), number(c"duration"));
        let ended = mpv.get(c"eof-reached") == "yes";
        let paused = mpv.get(c"pause") == "yes";
        let pixels = mpv.frame(width, height, resized && self.size != (0, 0));
        if let Some(pixels) = pixels {
            let turn = !self.turn;
            if let Some(file) = self.picture(turn)
                && std::fs::write(&file, bmp(width, height, &pixels)).is_ok()
            {
                let mut rust = self.as_mut().rust_mut();
                rust.turn = turn;
                rust.size = (width, height);
                let url = format!("file://{}", file.display());
                self.as_mut().set_frame(QString::from(&url));
            }
        }
        self.as_mut().set_position(position);
        self.as_mut().set_duration(duration);
        self.set_playing(!paused && !ended);
    }

    pub fn toggle(self: Pin<&mut Self>) {
        let playing = self.playing;
        if let Some(mpv) = self.mpv.as_ref() {
            // At the end, play starts over
            if mpv.get(c"eof-reached") == "yes" {
                mpv.command(&["seek", "0", "absolute"]);
                mpv.set(c"pause", c"no");
                self.set_playing(true);
            } else {
                mpv.set(c"pause", if playing { c"yes" } else { c"no" });
                self.set_playing(!playing);
            }
        }
    }

    pub fn seek(self: Pin<&mut Self>, seconds: f64) {
        if let Some(mpv) = self.mpv.as_ref() {
            mpv.command(&["seek", &format!("{seconds:.2}"), "absolute"]);
        }
    }
}
