// The note as its Markdown source, edited as plain text (the switch of the header, Ctrl+Shift+E). Shows the file exactly
// as it is and writes what is typed, shortly after; back in the block view, the editor reads the file again.
import QtQuick
import Fili.Carnet
import Fili.UI

Item {
    id: view
    property string path
    property string error: ""
    property bool pending: false

    // Reads the file; called each time the view is shown
    function open() {
        edit.ready = false;
        edit.text = Note.readText(path);
        edit.ready = true;
        pending = false;
        edit.forceActiveFocus();
    }
    function saveNow() {
        if (!pending)
            return;
        error = Note.writeText(path, edit.text);
        pending = error !== "";
    }
    Timer {
        id: saveTimer
        interval: 600
        onTriggered: view.saveNow()
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: edit.contentHeight + 28 + 120
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        TextEdit {
            id: edit
            property bool ready: false
            readonly property int columnWidth: Math.min(flick.width - 2 * 64, 760)
            x: Math.round((flick.width - columnWidth) / 2)
            y: 28
            width: columnWidth
            color: FiliTheme.text
            font.family: FiliTheme.mono
            font.pixelSize: FiliTheme.size + 1
            wrapMode: TextEdit.Wrap
            textFormat: TextEdit.PlainText
            selectByMouse: true
            selectionColor: FiliTheme.selectionText
            selectedTextColor: FiliTheme.text
            tabStopDistance: 4 * fm.averageCharacterWidth
            onTextChanged: if (ready) { view.pending = true; saveTimer.restart(); }
            onCursorRectangleChanged: {
                const top = y + cursorRectangle.y - flick.contentY, bottom = top + cursorRectangle.height;
                if (top < 0)
                    flick.contentY += top - 12;
                else if (bottom > flick.height)
                    flick.contentY += bottom - flick.height + 12;
            }
            FontMetrics {
                id: fm
                font: edit.font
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
