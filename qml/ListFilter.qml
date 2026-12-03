// The filter above the list of notes: a bare input, no frame and no background, only a rule under it. Esc clears it,
// then leaves it; Enter and Down go to the list.
import QtQuick
import Fili.UI

Item {
    id: f
    property alias text: input.text
    property string placeholder
    signal accepted()
    signal down()
    function focusField() { input.forceActiveFocus(); input.selectAll(); }

    height: 34

    TextInput {
        id: input
        anchors { left: parent.left; leftMargin: FiliTheme.space3; right: clear.left; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
        clip: true
        activeFocusOnTab: true
        selectByMouse: true
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.sizeList
        color: FiliTheme.text
        selectionColor: FiliTheme.selectionText
        selectedTextColor: FiliTheme.text
        onAccepted: f.accepted()
        Keys.onDownPressed: f.down()
        Keys.onEscapePressed: {
            if (text !== "")
                clear();
            else
                focus = false;
        }
        Accessible.name: f.placeholder
        Text {
            anchors.fill: parent
            visible: input.text === "" && input.preeditText === ""
            text: f.placeholder
            elide: Text.ElideRight
            font: input.font
            color: FiliTheme.muted
        }
    }
    Text {
        id: clear
        anchors { right: parent.right; rightMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
        width: input.text !== "" ? 12 : 0
        horizontalAlignment: Text.AlignHCenter
        visible: input.text !== ""
        text: "×"
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.sizeList + 3
        color: area.containsMouse ? FiliTheme.text : FiliTheme.muted
        MouseArea { id: area; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; onClicked: input.clear() }
    }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: FiliTheme.borderWidth; color: FiliTheme.divider }
}
