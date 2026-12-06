// The trash: the notes and views of the vault that were thrown away, the last first, in the place of the list and of the
// note. A click chooses one, its button (or Enter) puts it back where it was; a right click also destroys it. "Empty
// Trash" destroys all of them (asked first, by the window).
pragma ComponentBehavior: Bound
import QtQuick
import Fili.Carnet
import Fili.UI

Item {
    id: bin
    // [Trashed] of trash.rs: {id, title, folder, deleted, view, directory}
    property var entries: []
    property string query: ""
    readonly property var listed: entries.filter(e => (e.title + " " + e.folder).toLowerCase().indexOf(query.toLowerCase()) >= 0)
    // The id of the one chosen, "" none (or no longer listed)
    property string picked: ""
    readonly property string chosen: listed.some(e => e.id === picked) ? picked : ""
    signal restored(string id)
    signal emptying()
    signal menuAsked(string id, point at)

    function reset() {
        picked = "";
        list.positionViewAtBeginning();
    }
    function step(n) {
        if (listed.length === 0)
            return;
        const at = listed.findIndex(e => e.id === picked);
        const next = Math.max(0, Math.min(listed.length - 1, at < 0 ? 0 : at + n));
        picked = listed[next].id;
        list.positionViewAtIndex(next, ListView.Contain);
    }

    Item {
        id: top
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: bin.entries.length > 0 ? 44 : 0
        visible: bin.entries.length > 0
        FiliButton {
            anchors { right: parent.right; rightMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
            iconName: "trash"
            label: Fili.tr("Empty Trash…")
            onClicked: bin.emptying()
        }
        Rectangle { anchors { bottom: parent.bottom; left: parent.left; right: parent.right } height: FiliTheme.borderWidth; color: FiliTheme.divider }
    }
    ListView {
        id: list
        anchors { top: top.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
        clip: true
        model: bin.listed
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        KineticScroll {}
        Keys.onUpPressed: bin.step(-1)
        Keys.onDownPressed: bin.step(1)
        Keys.onReturnPressed: if (bin.chosen !== "") bin.restored(bin.chosen)
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool current: modelData.id === bin.picked
            width: list.width
            height: 56
            color: current ? (area.containsMouse ? FiliTheme.selectionHover : FiliTheme.selection) : area.containsMouse ? FiliTheme.hoverFill : "transparent"
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    bin.picked = row.modelData.id;
                    list.forceActiveFocus();
                    if (mouse.button === Qt.RightButton)
                        bin.menuAsked(row.modelData.id, mapToItem(null, mouse.x, mouse.y));
                }
            }
            Column {
                anchors { left: parent.left; leftMargin: FiliTheme.space3; right: button.left; rightMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
                spacing: FiliTheme.space1
                Text {
                    width: parent.width
                    text: row.modelData.title
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.size
                    font.weight: FiliTheme.weightAccent
                    color: FiliTheme.text
                }
                Text {
                    width: parent.width
                    text: (row.modelData.directory ? Fili.tr("Folder") + " · " : row.modelData.view ? Fili.tr("View") + " · " : "") + (row.modelData.folder !== "" ? row.modelData.folder : Fili.tr("At the root")) + " · " + row.modelData.deleted
                    elide: Text.ElideMiddle
                    textFormat: Text.PlainText
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeSmall
                    color: FiliTheme.textSecondary
                }
            }
            FiliButton {
                id: button
                anchors { right: parent.right; rightMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
                label: Fili.tr("Restore")
                onClicked: bin.restored(row.modelData.id)
            }
            Accessible.role: Accessible.ListItem
            Accessible.name: row.modelData.title
        }
    }
    FiliScrollBar { flick: list; anchors { top: list.top; bottom: list.bottom; right: list.right } }
    FiliEmptyState {
        anchors.fill: list
        visible: bin.listed.length === 0
        markWidth: 0
        text: bin.query !== "" ? Fili.tr("No note matches this search") : Fili.tr("The trash holds no note of this folder")
    }
}
