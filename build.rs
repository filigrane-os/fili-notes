// QML interface compiled into the binary (module Fili.Carnet, qrc:/qt/qml/Fili/Carnet/qml/), Rust objects of src/bridge.rs.
use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    // Tokens of the shared kit (Fili.UI), for the test that checks the FiliTheme.* names used in the QML
    if let Ok(p) = std::env::var("DEP_FILI_UI_THEME_QML") {
        println!("cargo::rustc-env=FILI_UI_THEME_QML={p}");
    }
    // Version of the About card: tag or commit of the repository (absent outside a repository)
    if let Ok(o) = std::process::Command::new("git")
        .args(["describe", "--tags", "--always", "--dirty"])
        .output()
        && o.status.success()
    {
        println!(
            "cargo:rustc-env=FILI_NOTES_GIT={}",
            String::from_utf8_lossy(&o.stdout).trim()
        );
    }
    CxxQtBuilder::new_qml_module(
        QmlModule::new("Fili.Carnet")
            .qml_files([
                "qml/Main.qml",
                "qml/SourceView.qml",
                "qml/ListFilter.qml",
                "qml/NoteTable.qml",
                "qml/NoteChart.qml",
                "qml/NoteBoard.qml",
                "qml/FilterBar.qml",
                "qml/TrashView.qml",
                "qml/TasksView.qml",
                "qml/TodoList.qml",
                "qml/DuePicker.qml",
                "qml/DoneStamp.qml",
                "qml/ViewDialog.qml",
                "qml/Capture.qml",
                "qml/NotePlayer.qml",
            ])
            .depend("Fili.UI")
            .depend("QtQuick")
            .depend("QtQuick.Controls"),
    )
    .qrc_resources([
        "fonts/Jost-Variable.ttf",
        "fonts/JetBrainsMono-Variable.ttf",
        "fonts/FiliIcons.ttf",
        "icons/fili-notes.svg",
    ])
    .qt_module("Quick")
    .files(["src/bridge.rs", "src/player_item.rs"])
    .build();
}
