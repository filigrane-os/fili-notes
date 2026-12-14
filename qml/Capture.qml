// The capture window (`fili-notes capture`): a small field for a thought, added to the note of the day. Enter keeps it,
// Shift+Enter makes a new line, Esc leaves. A fixed size, so that niri floats it over what the user is doing.
import QtQuick
import QtQuick.Controls.Basic
import Fili.Carnet
import Fili.UI

ApplicationWindow {
    id: win
    readonly property bool kitReady: { FiliHost.backend = Fili; return true; }
    FontLoader { source: "qrc:/qt/qml/Fili/Carnet/fonts/Jost-Variable.ttf" }
    FontLoader { source: "qrc:/qt/qml/Fili/Carnet/fonts/JetBrainsMono-Variable.ttf" }
    readonly property int fixedWidth: 520
    readonly property int fixedHeight: 190
    width: fixedWidth
    height: fixedHeight
    minimumWidth: fixedWidth
    maximumWidth: fixedWidth
    minimumHeight: fixedHeight
    maximumHeight: fixedHeight
    visible: true
    color: FiliTheme.background
    title: Fili.tr("Capture — Carnet")

    property string error: ""
    function keep() {
        if (field.text.trim() === "") {
            close();
            return;
        }
        error = Fili.sendCapture(field.text);
        if (error === "")
            close();
    }

    Shortcut { sequence: "Escape"; onActivated: win.close() }

    // Everything drawn, in one item (a picture of the window can be taken)
    Rectangle {
        anchors.fill: parent
        color: FiliTheme.background
        Rectangle {
            anchors { fill: parent; margins: FiliTheme.space3; bottomMargin: 52 }
            radius: FiliTheme.radiusControl
            color: FiliTheme.surface
            border.width: FiliTheme.borderWidth
            border.color: field.activeFocus ? FiliTheme.accentColor : FiliTheme.border
            Flickable {
                id: flick
                anchors { fill: parent; margins: FiliTheme.space2 }
                clip: true
                contentWidth: width
                contentHeight: field.height
                TextEdit {
                    id: field
                    // The selection proposed, the cursor above it for a word of one's own
                    Component.onCompleted: {
                        text = Fili.capturePrefill();
                        cursorPosition = 0;
                    }
                    width: flick.width
                    height: Math.max(flick.height, contentHeight)
                    focus: true
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    selectByMouse: true
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.size
                    color: FiliTheme.text
                    selectionColor: FiliTheme.selectionText
                    selectedTextColor: FiliTheme.text
                    onCursorRectangleChanged: {
                        if (cursorRectangle.y < flick.contentY)
                            flick.contentY = cursorRectangle.y;
                        else if (cursorRectangle.y + cursorRectangle.height > flick.contentY + flick.height)
                            flick.contentY = cursorRectangle.y + cursorRectangle.height - flick.height;
                    }
                    Keys.onPressed: e => {
                        if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !(e.modifiers & Qt.ShiftModifier)) {
                            e.accepted = true;
                            win.keep();
                        }
                    }
                    Accessible.name: Fili.tr("A thought for today's note")
                    Text {
                        visible: field.text === "" && field.preeditText === ""
                        text: Fili.tr("A thought for today's note")
                        font: field.font
                        color: FiliTheme.muted
                    }
                }
                KineticScroll {}
            }
            FiliScrollBar {
                flick: flick
                anchors.top: flick.top
                anchors.bottom: flick.bottom
                anchors.right: flick.right
            }
        }
        Text {
            anchors { left: parent.left; leftMargin: FiliTheme.space3; right: add.left; rightMargin: FiliTheme.space3; verticalCenter: add.verticalCenter }
            text: win.error !== "" ? win.error : Fili.tr("Enter to keep, Shift+Enter for a new line")
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.sizeSmall
            color: win.error !== "" ? FiliTheme.danger : FiliTheme.textSecondary
        }
        FiliButton {
            id: add
            anchors { right: parent.right; rightMargin: FiliTheme.space3; bottom: parent.bottom; bottomMargin: FiliTheme.space3 }
            label: Fili.tr("Add")
            filled: true
            onClicked: win.keep()
        }
    }
}
