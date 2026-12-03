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
        Text {
            anchors.right: parent.right
            anchors.rightMargin: FiliTheme.margin
            anchors.verticalCenter: parent.verticalCenter
            text: editor.error !== "" ? editor.error : editor.pending ? Fili.tr("Edited") : Fili.tr("Saved")
            color: editor.error !== "" ? FiliTheme.danger : FiliTheme.muted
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
    }

    onClosing: editor.saveNow()
}
