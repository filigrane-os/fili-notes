// QML interface compiled into the binary (module Fili.Carnet, qrc:/qt/qml/Fili/Carnet/qml/), Rust objects of src/bridge.rs.
use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    CxxQtBuilder::new_qml_module(
        QmlModule::new("Fili.Carnet")
            .qml_files(["qml/Main.qml", "qml/BlockEditor.qml", "qml/BlockRow.qml", "qml/SlashMenu.qml", "qml/SourceView.qml"])
            .depend("Fili.UI")
            .depend("QtQuick")
            .depend("QtQuick.Controls"),
    )
    .qrc_resources([
        "fonts/Jost-Variable.ttf",
        "fonts/JetBrainsMono-Variable.ttf",
        "fonts/FiliIcons.ttf",
    ])
    .qt_module("Quick")
    .files(["src/bridge.rs"])
    .build();
}
