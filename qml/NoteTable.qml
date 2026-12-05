// A view: the notes as the rows of a table, their name and their properties as columns. A click on a column sorts by it
// (again: the other way), a click on a row opens the note. Read only: a property is changed in its note.
pragma ComponentBehavior: Bound
import QtQuick
import Fili.Carnet
import Fili.UI

Item {
    id: table
    // {name, columns: [..], rows: [{path, title, values: {column: text}}], partial}
    property var data_: ({ columns: [], rows: [], partial: false })
    property string sortBy: ""
    property bool descending: false
    signal opened(string path)

    readonly property var columns: data_.columns || []
    function cell(row, column) {
        return column === "file.name" ? row.title : (row.values[column] || "");
    }
    readonly property var sorted: {
        const rows = (data_.rows || []).slice();
        const by = sortBy;
        if (by === "")
            return rows;
        const way = descending ? -1 : 1;
        rows.sort((a, b) => {
            const x = cell(a, by), y = cell(b, by);
            // Empty cells stay last, whatever the way
            if (x === "" || y === "")
                return x === y ? 0 : x === "" ? 1 : -1;
            const n = Number(x), m = Number(y);
            return way * (isNaN(n) || isNaN(m) ? x.localeCompare(y) : n - m);
        });
        return rows;
    }
    function sort(column) {
        descending = sortBy === column && !descending;
        sortBy = column;
    }
    function widthOf(column) {
        return column === "file.name" ? 240 : 160;
    }
    readonly property real fullWidth: columns.reduce((a, c) => a + widthOf(c), 0)

    component Cell: Text {
        leftPadding: FiliTheme.space3
        rightPadding: FiliTheme.space3
        elide: Text.ElideRight
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.size
        color: FiliTheme.text
    }

    Text {
        id: warning
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: FiliTheme.space2 }
        visible: table.data_.partial === true
        height: visible ? implicitHeight : 0
        wrapMode: Text.Wrap
        text: Fili.tr("This view asks for filters that Carnet does not apply: more notes may show than in Obsidian.")
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.sizeSmall
        color: FiliTheme.muted
    }
    Flickable {
        id: across
        anchors { top: warning.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
        clip: true
        contentWidth: Math.max(width, table.fullWidth)
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentWidth > width

        Row {
            id: head
            height: 32
            Repeater {
                model: table.columns
                Rectangle {
                    id: title
                    required property string modelData
                    width: table.widthOf(modelData)
                    height: head.height
                    color: press.containsMouse ? FiliTheme.hoverFill : "transparent"
                    Cell {
                        anchors.fill: parent
                        text: (title.modelData === "file.name" ? Fili.tr("Title") : title.modelData) + (table.sortBy === title.modelData ? (table.descending ? "  ↓" : "  ↑") : "")
                        font.weight: FiliTheme.weightAccent
                        color: FiliTheme.textSecondary
                    }
                    MouseArea {
                        id: press
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: table.sort(title.modelData)
                    }
                    Accessible.role: Accessible.ColumnHeader
                    Accessible.name: title.modelData
                }
            }
        }
        Rectangle { y: head.height; width: across.contentWidth; height: FiliTheme.borderWidth; color: FiliTheme.divider }
        ListView {
            id: rows
            y: head.height + FiliTheme.borderWidth
            width: across.contentWidth
            height: across.height - y
            clip: true
            model: table.sorted
            boundsBehavior: Flickable.StopAtBounds
            activeFocusOnTab: true
            currentIndex: -1
            // A new model would choose the first row
            onModelChanged: currentIndex = -1
            Keys.onUpPressed: currentIndex = Math.max(0, currentIndex - 1)
            Keys.onDownPressed: currentIndex = Math.min(count - 1, currentIndex + 1)
            Keys.onReturnPressed: if (currentIndex >= 0) table.opened(table.sorted[currentIndex].path)
            KineticScroll {}
            delegate: Rectangle {
                id: line
                required property var modelData
                required property int index
                width: rows.width
                height: 30
                color: ListView.isCurrentItem ? FiliTheme.selection : area.containsMouse ? FiliTheme.hoverFill : "transparent"
                Row {
                    height: parent.height
                    Repeater {
                        model: table.columns
                        Cell {
                            required property string modelData
                            width: table.widthOf(modelData)
                            height: line.height
                            text: table.cell(line.modelData, modelData).replace(/\n/g, " ")
                        }
                    }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: table.opened(line.modelData.path)
                }
                Accessible.role: Accessible.Row
                Accessible.name: line.modelData.title
            }
        }
    }
    FiliScrollBar {
        flick: rows
        anchors { top: across.top; topMargin: head.height; bottom: parent.bottom; right: parent.right }
    }
    FiliEmptyState {
        anchors.fill: across
        visible: table.sorted.length === 0
        markWidth: 0
        text: Fili.tr("No note here")
    }
}
