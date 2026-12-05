// A view: the notes as the rows of a table, their name and their properties as columns. A click on a column sorts by it
// (again: the other way), a click on a title opens the note, a click on a cell changes its property (Enter or a click
// elsewhere writes, Esc leaves it). A right click on a column moves or hides it.
pragma ComponentBehavior: Bound
import QtQuick
import Fili.Carnet
import Fili.UI

Item {
    id: table
    // Table of vault.rs: {columns, kinds, rows: [{path, title, values: {column: {text, kind}}}], sort, descending,
    // partial, editable}
    property var data_: ({ columns: [], kinds: {}, rows: [], sort: "", descending: false, partial: false, editable: false })
    property string sortBy: ""
    property bool descending: false
    // The cell being typed in: {path, column}
    property var editing: null
    property Item editorItem: null
    signal opened(string path)
    signal changed(string path, string column, string kind, string value)
    // The columns and the sort, to be written in the view
    signal arranged(var order, string sort, bool descending)
    signal columnMenu(string column, point at)

    readonly property var columns: data_.columns || []
    onData_Changed: {
        const y = rows.contentY - rows.originY;
        if (data_.editable) {
            sortBy = data_.sort || "";
            descending = data_.descending === true;
        }
        Qt.callLater(() => rows.contentY = rows.originY + Math.max(0, Math.min(y, rows.contentHeight - rows.height)));
    }
    // Another view: nothing of the previous one stays
    function reset() {
        editing = null;
        sortBy = data_.sort || "";
        descending = data_.descending === true;
        across.contentX = 0;
        rows.positionViewAtBeginning();
    }

    function cell(row, column) {
        if (column === "file.name")
            return row.title;
        const v = row.values[column];
        return v ? v.text : "";
    }
    function kindOf(row, column) {
        const v = row.values[column];
        // A property the note does not have, or left empty, is what the column mostly is
        if (v && (v.kind !== "text" || v.text !== ""))
            return v.kind;
        return (data_.kinds || {})[column] || "text";
    }
    readonly property var sorted: {
        const list = (data_.rows || []).slice();
        const by = sortBy;
        if (by === "")
            return list;
        const way = descending ? -1 : 1;
        list.sort((a, b) => {
            const x = cell(a, by), y = cell(b, by);
            // Empty cells stay last, whatever the way
            if (x === "" || y === "")
                return x === y ? 0 : x === "" ? 1 : -1;
            const n = Number(x), m = Number(y);
            return way * (isNaN(n) || isNaN(m) ? x.localeCompare(y) : n - m);
        });
        return list;
    }
    function sort(column) {
        commit();
        descending = sortBy === column && !descending;
        sortBy = column;
        if (data_.editable)
            // The columns stay free if none was chosen
            arranged(data_.ordered ? data_.columns : [], sortBy, descending);
    }
    function move(column, delta) {
        const list = columns.slice(), i = list.indexOf(column), j = i + delta;
        if (i < 0 || j < 0 || j >= list.length)
            return;
        list.splice(i, 1);
        list.splice(j, 0, column);
        arranged(list, sortBy, descending);
    }
    function hide(column) {
        arranged(columns.filter(c => c !== column), sortBy === column ? "" : sortBy, descending);
    }

    // The cell being typed in is written
    function commit() {
        if (editorItem)
            editorItem.commit();
    }
    function press(row, column) {
        commit();
        if (column === "file.name" || column.startsWith("file.")) {
            opened(row.path);
            return;
        }
        const kind = kindOf(row, column);
        if (kind === "raw")
            opened(row.path);
        else if (kind === "check")
            changed(row.path, column, "check", cell(row, column) === "true" ? "false" : "true");
        else
            editing = { path: row.path, column: column };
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
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => mouse.button === Qt.RightButton
                                   ? table.columnMenu(title.modelData, mapToItem(null, mouse.x, mouse.y))
                                   : table.sort(title.modelData)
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
            // A click under the rows writes the cell being typed in
            MouseArea {
                anchors.fill: parent
                z: -1
                onClicked: table.commit()
            }
            delegate: Rectangle {
                id: line
                required property var modelData
                width: rows.width
                height: 30
                color: ListView.isCurrentItem ? FiliTheme.selection : over.hovered ? FiliTheme.hoverFill : "transparent"
                HoverHandler { id: over }
                Row {
                    height: parent.height
                    Repeater {
                        model: table.columns
                        Item {
                            id: box
                            required property string modelData
                            readonly property string value: table.cell(line.modelData, modelData)
                            readonly property string kind: modelData === "file.name" ? "title" : table.kindOf(line.modelData, modelData)
                            readonly property bool typing: table.editing !== null && table.editing.path === line.modelData.path && table.editing.column === modelData
                            width: table.widthOf(modelData)
                            height: line.height
                            Cell {
                                visible: !box.typing && box.kind !== "check"
                                anchors.fill: parent
                                text: box.value.replace(/\n/g, " ")
                            }
                            FiliCheckBox {
                                visible: box.kind === "check"
                                anchors { left: parent.left; leftMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
                                checked: box.value === "true"
                                Accessible.name: box.modelData
                                onToggled: table.press(line.modelData, box.modelData)
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: !box.typing
                                cursorShape: box.modelData === "file.name" ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: table.press(line.modelData, box.modelData)
                            }
                            Loader {
                                anchors.fill: parent
                                anchors.margins: 2
                                active: box.typing
                                sourceComponent: Rectangle {
                                    id: field
                                    radius: FiliTheme.radiusControl
                                    color: FiliTheme.surface
                                    border.width: FiliTheme.borderWidth
                                    border.color: FiliTheme.accentColor
                                    property bool done: false
                                    function commit() {
                                        if (done)
                                            return;
                                        done = true;
                                        const path = line.modelData.path, column = box.modelData, kind = box.kind, text = input.text, same = text === box.value;
                                        table.editorItem = null;
                                        table.editing = null;
                                        if (!same)
                                            table.changed(path, column, kind, text);
                                    }
                                    TextInput {
                                        id: input
                                        anchors { fill: parent; leftMargin: FiliTheme.space3 - 2; rightMargin: FiliTheme.space2 }
                                        verticalAlignment: TextInput.AlignVCenter
                                        clip: true
                                        selectByMouse: true
                                        font.family: FiliTheme.font
                                        font.pixelSize: FiliTheme.size
                                        color: FiliTheme.text
                                        selectionColor: FiliTheme.selectionText
                                        selectedTextColor: FiliTheme.text
                                        Accessible.name: box.modelData
                                        onAccepted: field.commit()
                                        onActiveFocusChanged: if (!activeFocus) Qt.callLater(field.commit)
                                        Keys.onEscapePressed: {
                                            field.done = true;
                                            table.editorItem = null;
                                            table.editing = null;
                                        }
                                    }
                                    Component.onCompleted: {
                                        input.text = box.value;
                                        table.editorItem = field;
                                        input.forceActiveFocus();
                                        input.selectAll();
                                    }
                                }
                            }
                        }
                    }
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
        anchors.topMargin: head.height
        visible: table.sorted.length === 0
        markWidth: 0
        text: Fili.tr("No note here")
    }
}
