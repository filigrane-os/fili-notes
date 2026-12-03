// fili-notes: Carnet, the notes of Filigrane. Markdown files edited as blocks (doc.rs reads and writes them, the QML
// shows one block per row). Prototype: one window opens the note given on the command line.
use fili_ui as _;

mod bridge;
mod doc;
mod theme;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QString, QUrl};

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if matches!(args.get(1).map(String::as_str), Some("-V" | "--version")) {
        println!("fili-notes {}", env!("CARGO_PKG_VERSION"));
        return;
    }
    // Development (`make run`): the QML is read from the source folder, so a change of a .qml file needs no build
    let qml_dir = std::env::var("FILI_QML_DIR").ok();
    // SAFETY: nothing else runs yet (single thread, before Qt starts)
    unsafe { std::env::remove_var("FILI_QML_DIR") };
    let mut app = QGuiApplication::new();
    QGuiApplication::set_desktop_file_name(&QString::from("fili-notes"));
    let mut engine = QQmlApplicationEngine::new();
    if let Some(engine) = engine.as_mut() {
        match qml_dir {
            Some(dir) => engine.load(&QUrl::from(&format!("file://{dir}/Main.qml"))),
            None => engine.load(&QUrl::from("qrc:/qt/qml/Fili/Carnet/qml/Main.qml")),
        }
    }
    if let Some(app) = app.as_mut() {
        std::process::exit(app.exec());
    }
}
