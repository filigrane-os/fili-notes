// Window of Carnet (fili-notes), prototype: one note edited as blocks. A thin bar with the name of the note and whether
// it is saved, then the block editor. The full window anatomy (sidebar, footer, menu of the fili-bar) comes with the
// application (docs/plan-fili-notes.md of Filigrane, P1).
import QtQuick
import QtQuick.Controls.Basic
import Fili.Carnet
import Fili.UI

ApplicationWindow {
    id: win
    readonly property bool kitReady: { FiliHost.backend = Fili; return true; }
    FontLoader { source: "qrc:/qt/qml/Fili/Carnet/fonts/Jost-Variable.ttf" }
    FontLoader { source: "qrc:/qt/qml/Fili/Carnet/fonts/JetBrainsMono-Variable.ttf" }
    FontLoader { source: "qrc:/qt/qml/Fili/Carnet/fonts/FiliIcons.ttf" }
    width: 900
    height: 760
    minimumWidth: 420
    minimumHeight: 320
    visible: true
    color: FiliTheme.background
    title: editor.name + " — Carnet"

    // "blocks": the block editor; "source": the Markdown as plain text
    property string view: "blocks"
    function showView(v) {
        if (v === view)
            return;
        if (v === "source") {
            editor.saveNow();
            view = v;
            source.open();
        } else {
            source.saveNow();
            view = v;
            editor.reload();
        }
    }
    Shortcut {
        sequence: "Ctrl+Shift+E"
        onActivated: win.showView(win.view === "blocks" ? "source" : "blocks")
    }

    Rectangle {
        id: bar
        width: parent.width
        height: FiliTheme.toolbarHeight
        color: FiliTheme.background
        Text {
            anchors.left: parent.left
            anchors.leftMargin: FiliTheme.margin
            anchors.verticalCenter: parent.verticalCenter
            text: editor.name
            color: FiliTheme.text
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.size
            font.weight: FiliTheme.weightAccent
        }
        FiliViewSwitch {
            id: switcher
            anchors.right: status.left
            anchors.rightMargin: FiliTheme.space3
            anchors.verticalCenter: parent.verticalCenter
            mode: win.view
            modes: [
                { key: "blocks", icon: "layers", tip: Fili.tr("Blocks") + "  (Ctrl+Shift+E)" },
                { key: "source", icon: "type", tip: Fili.tr("Markdown source") + "  (Ctrl+Shift+E)" }
            ]
            onChose: m => win.showView(m)
        }
        Text {
            id: status
            readonly property var current: win.view === "blocks" ? editor : source
            anchors.right: parent.right
            anchors.rightMargin: FiliTheme.margin
            anchors.verticalCenter: parent.verticalCenter
            text: current.error !== "" ? current.error : current.pending ? Fili.tr("Edited") : Fili.tr("Saved")
            color: current.error !== "" ? FiliTheme.danger : FiliTheme.muted
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.sizeSmall
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: FiliTheme.divider
        }
    }

    BlockEditor {
        id: editor
        anchors.top: bar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        path: Fili.startFile()
        visible: win.view === "blocks"
    }
    SourceView {
        id: source
        anchors.fill: editor
        path: editor.path
        visible: win.view === "source"
    }

    onClosing: {
        editor.saveNow();
        source.saveNow();
    }
}
