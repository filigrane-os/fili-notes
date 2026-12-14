// A view as a board: one column per value of a status or select property, a card per note. Dragging a card to another
// column writes the new value in the note. Like the chart it is a presentation: nothing of it is written in the `.base`
// file (the choice of the property is kept in the state of use).
pragma ComponentBehavior: Bound
import QtQuick
import Fili.Carnet
import Fili.UI

Item {
    id: board
    // Table of vault.rs, as for NoteTable
    property var data_: ({ columns: [], kinds: {}, rows: [] })
    property var schema: ({})
    // The property that makes the columns ("" = the first that suits)
    property string by: ""
    signal pickColumn(point at)
    signal opened(string path)
    // A card moved to a column: the value is "" for the "No value" column
    signal moved(string path, string column, string value)

    readonly property var candidates: (data_.columns || []).filter(c => !c.startsWith("file.") && ["status", "select"].indexOf(((schema || {})[c] || {}).type) >= 0)
    readonly property string column: candidates.indexOf(by) >= 0 ? by : (candidates.find(c => ((schema || {})[c] || {}).type === "status") || candidates[0] || "")

    function valueOf(row) {
        const v = (row.values || {})[column];
        if (!v)
            return "";
        return v.kind === "list" ? (v.items[0] || "") : v.text;
    }
    function colourOf(name) {
        const o = (((schema || {})[column] || {}).options || []).find(o => o.name === name);
        return o ? o.color : "";
    }
    // [{name, none, cards}]: the options in their order, the values found in the notes after them, "No value" last
    readonly property var lanes: {
        if (column === "")
            return [];
        const names = (((schema || {})[column] || {}).options || []).map(o => o.name);
        const groups = {};
        const none = [];
        for (const row of (data_.rows || [])) {
            const v = valueOf(row);
            if (v === "") {
                none.push(row);
                continue;
            }
            if (names.indexOf(v) < 0)
                names.push(v);
            (groups[v] = groups[v] || []).push(row);
        }
        const list = names.map(n => ({ name: n, none: false, cards: groups[n] || [] }));
        list.push({ name: Fili.tr("No value"), none: true, cards: none });
        return list;
    }
    readonly property real laneWidth: 240

    Rectangle { anchors.fill: parent; color: FiliTheme.background }

    Row {
        id: head
        anchors { left: parent.left; leftMargin: FiliTheme.margin; top: parent.top; topMargin: FiliTheme.space3 }
        spacing: FiliTheme.space2
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Fili.tr("Board by")
            color: FiliTheme.muted
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.size
        }
        FiliButton {
            anchors.verticalCenter: parent.verticalCenter
            label: board.column === "" ? Fili.tr("Choose…") : board.column
            enabled: board.candidates.length > 0
            onClicked: board.pickColumn(mapToItem(null, 0, height))
        }
    }

    Text {
        visible: board.candidates.length === 0
        anchors.centerIn: parent
        width: parent.width - FiliTheme.margin * 2
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: Fili.tr("A board needs a status or select property in this view")
        color: FiliTheme.muted
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.size
    }

    Flickable {
        id: scroller
        anchors { top: head.bottom; topMargin: FiliTheme.space3; bottom: sideways.top; left: parent.left; right: parent.right }
        clip: true
        contentWidth: lanes.width + FiliTheme.margin * 2
        contentHeight: height
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick
        KineticScroll {}

        Row {
            id: lanes
            x: FiliTheme.margin
            height: scroller.height - FiliTheme.space3
            spacing: FiliTheme.space3
            Repeater {
                model: board.lanes
                delegate: Rectangle {
                    id: lane
                    required property var modelData
                    required property int index
                    width: board.laneWidth
                    height: lanes.height
                    radius: FiliTheme.radiusControl
                    color: FiliTheme.backgroundDeep
                    // The card being dragged is over this column
                    property bool over: false

                    Row {
                        id: laneHead
                        x: FiliTheme.space3
                        y: FiliTheme.space2
                        height: 28
                        spacing: FiliTheme.space2
                        FiliChip {
                            anchors.verticalCenter: parent.verticalCenter
                            text: lane.modelData.name
                            hue: lane.modelData.none ? "gray" : board.colourOf(lane.modelData.name)
                            maxWidth: board.laneWidth - FiliTheme.space3 * 2 - 36
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(lane.modelData.cards.length)
                            color: FiliTheme.muted
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.size
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: "transparent"
                        border.width: lane.over ? 2 : 0
                        border.color: FiliTheme.accentColor
                    }
                    ListView {
                        id: cards
                        anchors { top: laneHead.bottom; topMargin: FiliTheme.space2; bottom: parent.bottom; left: parent.left; right: parent.right; margins: FiliTheme.space2 }
                        // A card being dragged leaves its column, the others stay inside while they scroll
                        property bool dragging: false
                        clip: !dragging
                        spacing: FiliTheme.space2
                        model: lane.modelData.cards
                        boundsBehavior: Flickable.StopAtBounds
                        KineticScroll {}
                        delegate: Rectangle {
                            id: card
                            required property var modelData
                            width: cards.width
                            height: label.implicitHeight + FiliTheme.space3 * 2
                            radius: FiliTheme.radiusControl
                            color: FiliTheme.background
                            border.width: 1
                            border.color: dragger.active ? FiliTheme.accentColor : FiliTheme.border
                            z: dragger.active ? 10 : 0
                            Text {
                                id: label
                                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: FiliTheme.space3 }
                                text: card.modelData.title
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                                color: FiliTheme.text
                                font.family: FiliTheme.font
                                font.pixelSize: FiliTheme.size
                            }
                            TapHandler { onTapped: board.opened(card.modelData.path) }
                            DragHandler {
                                id: dragger
                                cursorShape: Qt.ClosedHandCursor
                                onActiveChanged: {
                                    cards.dragging = active;
                                    if (active)
                                        return;
                                    // The column under the middle of the card
                                    const mid = card.mapToItem(lanes, card.width / 2, card.height / 2);
                                    const i = Math.floor(mid.x / (board.laneWidth + lanes.spacing));
                                    const target = board.lanes[i];
                                    card.x = 0;
                                    card.y = 0;
                                    if (target !== undefined && i !== lane.index && mid.y >= 0 && mid.y <= lanes.height)
                                        board.moved(card.modelData.path, board.column, target.none ? "" : target.name);
                                }
                            }
                            Accessible.role: Accessible.Button
                            Accessible.name: card.modelData.title
                            Accessible.onPressAction: board.opened(card.modelData.path)
                        }
                    }
                    FiliScrollBar { flick: cards; anchors { top: cards.top; bottom: cards.bottom; right: parent.right } }
                }
            }
        }
    }
    FiliHScrollBar { id: sideways; flick: scroller; step: board.laneWidth; anchors { bottom: parent.bottom; left: parent.left; right: parent.right } }
}
