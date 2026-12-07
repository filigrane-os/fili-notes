// A view: the notes as the rows of a table, their name and their properties as columns. A click on a column sorts by it
// (again: the other way), a drag moves it, a click on a title opens the note, a click on a cell changes its property
// (typed: Enter or a click elsewhere writes, Esc leaves it; a select, a status or a list: chosen among its options). A
// right click on a column filters, types, moves or hides it. The filters of the view are above (FilterBar).
pragma ComponentBehavior: Bound
import QtQuick
import Fili.Carnet
import Fili.UI

Item {
    id: table
    // Table of vault.rs: {columns, kinds, rows: [{path, title, values: {column: {text, items, kind}}}], sort, descending,
    // partial, editable, conditions}
    property var data_: ({ columns: [], kinds: {}, rows: [], sort: "", descending: false, partial: false, editable: false, conditions: [] })
    // The types and options of the properties: {key: {type, options}}
    property var schema: ({})
    // Every property of the vault, for "+ Filter"
    property var properties: []
    // The address book behind the cells of type person, email and phone: function (type, text) → [{name, hint}], null none
    property var contacts: null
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
    signal itemsChanged(string path, string column, var items)
    signal filtered(var conditions)
    signal optionChanged(string key, string name, string color)
    signal optionRemoved(string key, string name)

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
        bar.reset();
        picker.close();
        across.contentX = 0;
        rows.positionViewAtBeginning();
    }

    FiliPropertyTypes { id: types }
    function typeOf(column) {
        if (column === "file.name")
            return "text";
        if (column === "file.mtime" || column === "file.ctime")
            return "date";
        return ((schema || {})[column] || {}).type || types.inferred((data_.kinds || {})[column] || "text");
    }
    function labelOf(column) {
        return column === "file.name" ? Fili.tr("Title") : column === "file.mtime" ? Fili.tr("Updated At") : column === "file.ctime" ? Fili.tr("Created At") : column;
    }
    function optionsOf(column) {
        return ((schema || {})[column] || {}).options || [];
    }
    // The type of one cell: the one chosen for the column, else what its note writes
    function cellType(row, column) {
        return ((schema || {})[column] || {}).type || types.inferred(kindOf(row, column));
    }
    function pills(row, column) {
        if (column.startsWith("file."))
            return false;
        const type = cellType(row, column);
        return types.chosen(type) || type === "files" || kindOf(row, column) === "list";
    }
    function valuesOf(row, column) {
        const v = row.values[column];
        if (!v)
            return [];
        return v.kind === "list" ? v.items : v.text !== "" ? [v.text] : [];
    }
    function colourOf(column, name) {
        const o = optionsOf(column).find(o => o.name === name);
        return o ? o.color : "";
    }
    // "[name](url)" and "[[note]]" show their name
    function shortName(v) {
        const m = v.match(/^\[([^\]]*)\]\([^)]*\)$/) || v.match(/^\[\[(?:[^\]|]*\|)?([^\]]*)\]\]$/);
        return m ? m[1] : v;
    }
    function addFilter(column) {
        commit();
        bar.add(column);
    }
    function pickFilter() {
        bar.pick();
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
    // Dropped before the column at `to` (the count: at the end)
    function moveTo(column, to) {
        const list = columns.slice(), i = list.indexOf(column);
        if (i < 0 || to === i || to === i + 1)
            return;
        list.splice(i, 1);
        list.splice(to > i ? to - 1 : to, 0, column);
        arranged(list, sortBy, descending);
    }
    function sortAs(column, down) {
        commit();
        sortBy = column;
        descending = down;
        if (data_.editable)
            arranged(data_.ordered ? data_.columns : [], sortBy, descending);
    }
    function hide(column) {
        arranged(columns.filter(c => c !== column), sortBy === column ? "" : sortBy, descending);
    }

    // The cell being typed in is written
    function commit() {
        if (editorItem)
            editorItem.commit();
    }
    function press(row, column, item) {
        commit();
        if (column === "file.name" || column.startsWith("file.")) {
            opened(row.path);
            return;
        }
        const kind = kindOf(row, column);
        const addressed = cellType(row, column) === "email" || cellType(row, column) === "phone";
        if (kind !== "raw" && (pills(row, column) || addressed) && cellType(row, column) !== "files") {
            const type = cellType(row, column), values = valuesOf(row, column);
            const single = type === "select" || type === "status" || addressed;
            const known = addressed ? [] : optionsOf(column);
            // The address book offers its people, addresses or numbers, as they are typed too
            const booked = contacts !== null && (type === "person" || addressed);
            const asOption = x => ({ name: x.name, color: "", hint: x.hint || "", person: x.person || x.name, photo: x.photo || "" });
            const book = booked ? contacts(type, "").map(asOption).filter(b => !known.some(o => o.name === b.name)) : [];
            const at = item.mapToItem(table, 0, item.height + 2);
            picker.target = { path: row.path, column: column, single: single };
            picker.multi = !single;
            picker.dot = type === "status";
            picker.editable = !addressed;
            picker.canCreate = type !== "status";
            picker.lookup = booked ? q => contacts(type, q).map(asOption) : null;
            picker.open(at.x, at.y, known.concat(book).concat(values.filter(v => !known.some(o => o.name === v) && !book.some(b => b.name === v)).map(v => ({ name: v, color: "" }))), values);
        } else if (kind === "raw" || cellType(row, column) === "files")
            opened(row.path);
        else if (kind === "check")
            changed(row.path, column, "check", cell(row, column) === "true" ? "false" : "true");
        else
            editing = { path: row.path, column: column };
    }

    function widthOf(column) {
        return column === "file.name" ? 240 : 170;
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
        anchors { top: parent.top; topMargin: bar.barHeight + FiliTheme.space2; left: parent.left; right: parent.right; leftMargin: FiliTheme.space2; rightMargin: FiliTheme.space2 }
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
        anchors { top: warning.visible ? warning.bottom : parent.top; topMargin: warning.visible ? 0 : bar.barHeight; bottom: sideways.top; left: parent.left; right: parent.right }
        clip: true
        contentWidth: Math.max(width, table.fullWidth)
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentWidth > width

        Row {
            id: head
            height: 32
            // The column being dragged, and the place it would go
            property string dragged: ""
            property int dropAt: -1
            function placeAt(x) {
                let left = 0;
                for (let i = 0; i < table.columns.length; i++) {
                    const w = table.widthOf(table.columns[i]);
                    if (x < left + w / 2)
                        return i;
                    left += w;
                }
                return table.columns.length;
            }
            function leftOf(index) {
                return table.columns.slice(0, index).reduce((a, c) => a + table.widthOf(c), 0);
            }
            Repeater {
                model: table.columns
                Rectangle {
                    id: title
                    required property string modelData
                    width: table.widthOf(modelData)
                    height: head.height
                    color: head.dragged === modelData ? FiliTheme.selection : press.containsMouse ? FiliTheme.hoverFill : "transparent"
                    FiliIcon {
                        id: kindIcon
                        anchors { left: parent.left; leftMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
                        name: types.of(table.typeOf(title.modelData)).icon
                        size: 13
                        color: FiliTheme.muted
                    }
                    Cell {
                        anchors { left: kindIcon.right; right: parent.right; top: parent.top; bottom: parent.bottom }
                        leftPadding: FiliTheme.space1
                        text: table.labelOf(title.modelData) + (table.sortBy === title.modelData ? (table.descending ? "  ↓" : "  ↑") : "")
                        font.weight: FiliTheme.weightAccent
                        color: FiliTheme.textSecondary
                    }
                    MouseArea {
                        id: press
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        // The table does not scroll while a column is dragged
                        preventStealing: true
                        property real from: 0
                        property bool moved: false
                        onPressed: mouse => { from = mouse.x; moved = false; }
                        onPositionChanged: mouse => {
                            if (!(pressedButtons & Qt.LeftButton) || !table.data_.editable || (!moved && Math.abs(mouse.x - from) < 8))
                                return;
                            moved = true;
                            head.dragged = title.modelData;
                            head.dropAt = head.placeAt(mapToItem(head, mouse.x, 0).x);
                        }
                        onReleased: {
                            const column = head.dragged, to = head.dropAt;
                            head.dragged = "";
                            head.dropAt = -1;
                            if (column !== "") {
                                table.commit();
                                // The header is made again by the change: after this event
                                Qt.callLater(table.moveTo, column, to);
                            }
                        }
                        onCanceled: { head.dragged = ""; head.dropAt = -1; }
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                table.columnMenu(title.modelData, mapToItem(null, mouse.x, mouse.y));
                            else if (!moved)
                                table.sort(title.modelData);
                        }
                    }
                    Accessible.role: Accessible.ColumnHeader
                    Accessible.name: table.labelOf(title.modelData)
                }
            }
        }
        Rectangle {
            visible: head.dropAt >= 0
            x: Math.max(0, head.leftOf(head.dropAt) - 1)
            z: 1
            width: 2
            height: across.height
            color: FiliTheme.accentColor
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
                            readonly property bool chips: modelData !== "file.name" && table.pills(line.modelData, modelData)
                            clip: true
                            Cell {
                                visible: !box.typing && !box.chips && box.kind !== "check"
                                anchors.fill: parent
                                text: box.value.replace(/\n/g, " ")
                            }
                            Row {
                                visible: box.chips
                                anchors { left: parent.left; leftMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
                                spacing: FiliTheme.space1
                                Repeater {
                                    model: box.chips ? table.valuesOf(line.modelData, box.modelData) : []
                                    FiliChip {
                                        required property string modelData
                                        // The row may be gone first while the table is drawn again
                                        readonly property bool file: !!line && table.cellType(line.modelData, box.modelData) === "files"
                                        text: file ? table.shortName(modelData) : modelData
                                        hue: file ? "gray" : table.colourOf(box.modelData, modelData)
                                        dot: !!line && table.cellType(line.modelData, box.modelData) === "status"
                                        maxWidth: box.width - 2 * FiliTheme.space3
                                    }
                                }
                            }
                            FiliCheckBox {
                                visible: box.kind === "check"
                                anchors { left: parent.left; leftMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
                                checked: box.value === "true"
                                Accessible.name: box.modelData
                                onToggled: table.press(line.modelData, box.modelData, box)
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: !box.typing
                                cursorShape: box.modelData === "file.name" ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: table.press(line.modelData, box.modelData, box)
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
    FiliHScrollBar { id: sideways; flick: across; anchors { bottom: parent.bottom; left: parent.left; right: parent.right } }
    FiliScrollBar {
        flick: rows
        anchors { top: across.top; topMargin: head.height; bottom: across.bottom; right: parent.right }
    }
    FiliEmptyState {
        anchors.fill: across
        anchors.topMargin: head.height
        visible: table.sorted.length === 0
        markWidth: 0
        text: Fili.tr("No note here")
    }
    FilterBar {
        id: bar
        anchors.fill: parent
        z: 2
        saved: table.data_.conditions || []
        editable: table.data_.editable === true
        columns: ["file.name"].concat(table.properties)
        typeOf: column => table.typeOf(column)
        labelOf: column => table.labelOf(column)
        optionsOf: column => table.optionsOf(column)
        onChanged: conditions => table.filtered(conditions)
    }
    FiliOptionPicker {
        id: picker
        z: 3
        onPicked: values => {
            const t = target;
            if (t.single)
                table.changed(t.path, t.column, "option", values.length > 0 ? values[0] : "");
            else
                table.itemsChanged(t.path, t.column, values);
        }
        onOptionChanged: (name, color) => table.optionChanged(target.column, name, color)
        onOptionRemoved: name => table.optionRemoved(target.column, name)
    }
}
