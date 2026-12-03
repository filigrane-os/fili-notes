// One block of a note. The block being edited shows its Markdown with the formatting applied as you type and the marks
// greyed (Note.highlight, one character of rich text per character of source); the others show it clean (Note.html). Left of the block, while the mouse is over it, a "+" adds a block below and the handle drags the block
// (or the selected blocks) elsewhere; a click on the handle selects the block. Every change goes through the editor
// (BlockEditor.qml), which keeps the blocks, the undo history and the file.
import QtQuick
import Fili.Carnet
import Fili.UI

Item {
    id: row
    required property int index
    required property var model
    property var editor
    readonly property alias editItem: edit

    readonly property string kind: model.kind
    readonly property bool mono: kind === "code" || kind === "table" || kind === "front"
    readonly property bool properties: kind === "front"
    readonly property bool listy: kind === "bullet" || kind === "number" || kind === "todo"
    readonly property bool boxed: kind === "code" || kind === "callout" || kind === "front"
    readonly property bool selected: editor.blockMode && index >= editor.selFrom && index <= editor.selTo
    readonly property bool editing: edit.activeFocus
    readonly property int markerWidth: listy ? 26 : kind === "quote" ? 18 : 0
    // Lists and quotes sit inside the column, their marker before the text
    readonly property int indentPx: (listy ? model.depth * 26 : 0) + markerWidth
    readonly property int padTop: kind === "heading" ? (model.level <= 2 ? 20 : 12) : boxed ? 8 : 3
    readonly property int padBottom: boxed ? 8 : 3
    readonly property int fontSize: {
        if (kind !== "heading")
            return mono ? editor.bodySize - 1 : editor.bodySize;
        return Math.round(editor.bodySize * [1.75, 1.45, 1.2, 1.08, 1.0, 1.0][model.level - 1]);
    }
    readonly property color textColor: kind === "todo" && model.checked ? FiliTheme.muted : FiliTheme.text
    // Middle of the first line, where the marker and the handle sit
    readonly property real firstLine: padTop + (boxed ? box.inner : 0) + metrics.height / 2

    // A change made by the editor (merge, conversion, undo) reaches the TextEdit; its own typing is already there
    readonly property string source: model.text
    onSourceChanged: if (edit.ready && plain() !== source) render()
    onMonoChanged: if (edit.ready) render()
    // The text of the TextEdit as Markdown source (the rich text holds the same characters)
    function plain() {
        if (mono)
            return edit.text;
        return edit.getText(0, edit.length).replace(/\u2028/g, "\n").replace(/\u00a0/g, " ").replace(/\ufffc/g, "");
    }
    // Puts the source back in the TextEdit, formatted, keeping the cursor and the selection
    function render() {
        const a = edit.selectionStart, b = edit.selectionEnd, p = edit.cursorPosition;
        edit.updating = true;
        edit.text = mono ? source : Note.highlight(source, FiliTheme.accentColor.toString(), FiliTheme.muted.toString());
        edit.updating = false;
        if (a !== b)
            edit.select(Math.min(a, edit.length), Math.min(b, edit.length));
        else
            edit.cursorPosition = Math.min(p, edit.length);
    }

    width: ListView.view ? ListView.view.width : 0
    height: Math.ceil(padTop + body.height + padBottom)
    // Blocks being dragged stay in place, faded, while their image follows the mouse
    opacity: editor.dragging && editor.ghostUrl != "" && selected ? 0.35 : 1

    FontMetrics {
        id: metrics
        font.family: row.mono ? FiliTheme.mono : FiliTheme.font
        font.pixelSize: row.fontSize
        font.weight: row.kind === "heading" ? FiliTheme.weightAccent : Font.Normal
    }

    HoverHandler { id: hover }

    // Selected (block selection): one shape over the selected blocks, rounded only at its top and its bottom
    Rectangle {
        readonly property bool first: row.index === row.editor.selFrom
        readonly property bool last: row.index === row.editor.selTo
        readonly property real r: FiliTheme.radiusControl
        x: row.editor.columnX - 6
        y: first ? row.padTop - 3 : 0
        width: row.editor.columnWidth + 12
        height: (last ? row.padTop + body.height + 3 : row.height) - y
        topLeftRadius: first ? r : 0
        topRightRadius: first ? r : 0
        bottomLeftRadius: last ? r : 0
        bottomRightRadius: last ? r : 0
        color: FiliTheme.selection
        visible: row.selected
    }

    // ---- Gutter: + and the handle --------------------------------------------------------------------------
    Row {
        id: gutter
        x: row.editor.columnX + row.indentPx - row.markerWidth - width - 6
        y: row.firstLine - height / 2
        spacing: 0
        visible: !row.properties
        opacity: (hover.hovered && !row.editor.dragging) || drag.active ? 1 : 0
        Text {
            width: 22
            height: 24
            text: "+"
            color: plus.containsMouse ? FiliTheme.text : FiliTheme.muted
            font.family: FiliTheme.font
            font.pixelSize: 20
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            MouseArea {
                id: plus
                anchors.fill: parent
                hoverEnabled: true
                onClicked: row.editor.addBelow(row.index)
            }
        }
        Rectangle {
            width: 18
            height: 24
            radius: FiliTheme.radiusMark
            color: handleHover.hovered || drag.active ? FiliTheme.hoverFill : "transparent"
            Grid {
                anchors.centerIn: parent
                columns: 2
                spacing: 3
                Repeater {
                    model: 6
                    Rectangle {
                        width: 3
                        height: 3
                        radius: 1.5
                        color: handleHover.hovered || drag.active ? FiliTheme.text : FiliTheme.muted
                    }
                }
            }
            HoverHandler {
                id: handleHover
                cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            }
            TapHandler {
                onTapped: row.editor.selectBlocks(row.index, row.index)
            }
            DragHandler {
                id: drag
                target: null
                dragThreshold: 4
                onActiveChanged: active ? row.editor.dragStart(row.index, centroid.scenePosition) : row.editor.dragEnd()
                onCentroidChanged: if (active) row.editor.dragMove(centroid.scenePosition)
            }
        }
    }

    // ---- Body ----------------------------------------------------------------------------------------------
    Item {
        id: body
        x: row.editor.columnX + row.indentPx
        y: row.padTop
        width: row.editor.columnWidth - row.indentPx
        height: row.kind === "rule" ? 21 : box.height

        // Divider
        Rectangle {
            visible: row.kind === "rule"
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 1
            color: FiliTheme.border
        }
        TapHandler {
            enabled: row.kind === "rule"
            onTapped: row.editor.selectBlocks(row.index, row.index)
        }

        // Code, callout, properties: a box around the text
        Rectangle {
            id: box
            visible: row.kind !== "rule"
            readonly property int inner: row.boxed ? FiliTheme.space2 + (row.kind === "code" ? 0 : 0) : 0
            width: parent.width
            height: row.kind === "rule" ? 0 : column.height + 2 * inner
            radius: FiliTheme.radiusControl
            color: !row.boxed ? "transparent" : row.kind === "callout" ? FiliTheme.alpha(FiliTheme.accentColor, 0.08) : FiliTheme.surface
            border.color: row.boxed ? FiliTheme.divider : "transparent"
            border.width: row.boxed ? 1 : 0

            Column {
                id: column
                x: box.inner
                y: box.inner
                width: box.width - 2 * box.inner
                spacing: FiliTheme.space1

                // Header of a callout (type and title), of the properties, the language of a code block
                Row {
                    visible: row.kind === "callout" || row.kind === "front" || row.kind === "code" && row.model.lang !== ""
                    spacing: FiliTheme.space2
                    width: parent.width
                    Text {
                        id: label
                        text: row.kind === "front" ? FiliHost.tr("Properties") : row.kind === "code" ? row.model.lang
                            : row.model.lang.charAt(0).toUpperCase() + row.model.lang.slice(1)
                        color: row.kind === "callout" ? FiliTheme.accentColor : FiliTheme.muted
                        font.family: row.kind === "code" ? FiliTheme.mono : FiliTheme.font
                        font.pixelSize: FiliTheme.sizeSmall
                        font.weight: row.kind === "callout" ? FiliTheme.weightAccent : Font.Normal
                    }
                    TextEdit {
                        id: title
                        visible: row.kind === "callout"
                        width: parent.width - label.width - FiliTheme.space2
                        text: row.model.title
                        color: FiliTheme.text
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.sizeSmall
                        font.weight: FiliTheme.weightAccent
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                        onTextChanged: if (text !== row.model.title) row.editor.setTitle(row.index, text)
                        Keys.onReturnPressed: row.focusAt(0)
                    }
                }

                Loader {
                    id: fields
                    width: parent.width
                    active: row.properties
                    visible: active
                    sourceComponent: Properties {
                        width: fields.width
                        source: row.model.text
                        editor: row.editor
                        blockIndex: row.index
                    }
                }

                Item {
                    id: textBox
                    visible: !row.properties
                    width: parent.width
                    height: Math.max(metrics.height, row.editing || row.mono ? edit.contentHeight : preview.contentHeight)

                    // Marker of a list item: dot, number, checkbox
                    Item {
                        visible: row.listy
                        x: -row.markerWidth
                        width: row.markerWidth
                        height: metrics.height
                        Rectangle {
                            visible: row.kind === "bullet"
                            anchors.centerIn: parent
                            width: 6
                            height: 6
                            radius: 3
                            color: row.model.depth % 2 === 0 ? FiliTheme.text : "transparent"
                            border.color: FiliTheme.text
                            border.width: 1
                        }
                        Text {
                            visible: row.kind === "number"
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.editor.displayNumber(row.index, row.model.number, row.model.depth) + (row.model.marker === ")" ? ")" : ".")
                            color: FiliTheme.text
                            font.family: FiliTheme.font
                            font.pixelSize: row.fontSize
                            font.features: { "tnum": 1 }
                        }
                        Rectangle {
                            visible: row.kind === "todo"
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            radius: FiliTheme.radiusMark
                            color: row.model.checked ? FiliTheme.accentColor : "transparent"
                            border.color: row.model.checked ? FiliTheme.accentColor : FiliTheme.muted
                            border.width: 1.5
                            Text {
                                anchors.centerIn: parent
                                visible: row.model.checked
                                text: "✓"
                                color: FiliTheme.background
                                font.pixelSize: 12
                                font.bold: true
                            }
                            TapHandler {
                                onTapped: row.editor.setChecked(row.index, !row.model.checked)
                            }
                        }
                    }
                    // Bar of a quote
                    Rectangle {
                        visible: row.kind === "quote"
                        x: -row.markerWidth + 4
                        width: 3
                        height: parent.height
                        radius: 1.5
                        color: FiliTheme.border
                    }

                    TextEdit {
                        id: edit
                        width: parent.width
                        visible: row.editing || row.mono && !row.properties
                        color: row.textColor
                        font.family: row.mono ? FiliTheme.mono : FiliTheme.font
                        font.pixelSize: row.fontSize
                        font.weight: row.kind === "heading" ? FiliTheme.weightAccent : Font.Normal
                        wrapMode: row.mono ? TextEdit.WrapAnywhere : TextEdit.Wrap
                        textFormat: row.mono ? TextEdit.PlainText : TextEdit.RichText
                        selectByMouse: true
                        selectionColor: row.editor.blockMode ? "transparent" : FiliTheme.selectionText
                        selectedTextColor: row.textColor
                        persistentSelection: false
                        tabStopDistance: metrics.averageCharacterWidth * 4
                        property bool ready: false
                        property bool updating: false
                        onTextChanged: {
                            if (!ready || updating)
                                return;
                            const t = row.plain();
                            if (t !== row.model.text)
                                row.editor.typed(row.index, t, edit);
                            // The formatting follows the typing (not in the middle of a composed character)
                            if (!row.mono && preeditText === "")
                                Qt.callLater(row.reformat);
                        }
                        onPreeditTextChanged: if (preeditText === "" && !row.mono) Qt.callLater(row.reformat)
                        onActiveFocusChanged: if (activeFocus) { row.editor.current = row.index; row.editor.clearSelection(); }
                        onCursorRectangleChanged: if (activeFocus) row.editor.ensureVisible(row, cursorRectangle)
                        Keys.onPressed: e => { if (row.editor.key(row.index, e, edit)) e.accepted = true; }
                        Component.onCompleted: { row.render(); ready = true; }

                        // The hint of an empty block being edited
                        Text {
                            visible: row.editing && edit.length === 0 && !edit.preeditText
                            text: row.kind === "para" ? FiliHost.tr("Type / for blocks") : row.kind === "heading" ? FiliHost.tr("Heading") : ""
                            color: FiliTheme.alpha(FiliTheme.muted, 0.7)
                            font: edit.font
                        }
                    }
                    Text {
                        id: preview
                        width: parent.width
                        visible: !row.editing && !row.mono
                        text: row.mono ? "" : Note.html(row.model.text, FiliTheme.accentColor.toString())
                        textFormat: Text.RichText
                        wrapMode: Text.Wrap
                        color: row.textColor
                        linkColor: FiliTheme.accentColor
                        font.family: FiliTheme.font
                        font.pixelSize: row.fontSize
                        font.weight: row.kind === "heading" ? FiliTheme.weightAccent : Font.Normal
                        font.strikeout: row.kind === "todo" && row.model.checked
                    }
                    // A press on the rich text starts editing at that place; the drag that follows selects
                    MouseArea {
                        anchors.fill: parent
                        enabled: !row.mono
                        z: row.editing ? -1 : 1
                        cursorShape: Qt.IBeamCursor
                        property int from: 0
                        onPressed: mouse => {
                            // A click on a link of the rich text opens it: the web and mail in their application, a link to a
                            // note ([[name]], or a relative one) through the editor
                            const link = row.editing ? "" : preview.linkAt(mouse.x, mouse.y);
                            if (/^(https?|mailto|tel):/.test(link)) {
                                Qt.openUrlExternally(link);
                                return;
                            }
                            // A day of Agenda, a person of Rolodex, a file of the computer
                            if (link.startsWith("date:")) {
                                Fili.openDay(link.slice(5));
                                return;
                            }
                            if (link.startsWith("person:")) {
                                Fili.openPerson(link.slice(7));
                                return;
                            }
                            if (link.startsWith("localfile:")) {
                                Qt.openUrlExternally("file:" + link.slice(10));
                                return;
                            }
                            if (link !== "" && !/^[a-z][a-z0-9+.-]*:/i.test(link)) {
                                let target = link;
                                try { target = decodeURIComponent(link); } catch (e) {}
                                row.editor.openLink(target);
                                return;
                            }
                            row.editor.clearSelection();
                            edit.forceActiveFocus();
                            from = edit.positionAt(mouse.x, mouse.y);
                            edit.cursorPosition = from;
                        }
                        onPositionChanged: mouse => { if (pressed) edit.select(from, edit.positionAt(mouse.x, mouse.y)); }
                    }
                }
            }
        }
    }

    // ---- Used by the editor --------------------------------------------------------------------------------
    // Edit at a character position (-1: the end); a divider has no text: it is selected instead
    function editName(i) {
        if (fields.item)
            fields.item.editName(i);
    }
    function focusAt(pos) {
        // The properties have their own fields: the keys that arrive here go on to the text
        if (properties) {
            if (editor.model.count > index + 1)
                editor.focusBlock(index + 1, 0);
            return;
        }
        if (kind === "rule") {
            editor.selectBlocks(index, index);
            return;
        }
        edit.forceActiveFocus();
        edit.cursorPosition = pos < 0 ? edit.length : Math.min(pos, edit.length);
    }
    // Edit at the horizontal place `x` (editor coordinates), on the first or the last line
    function focusAtX(x, last) {
        if (properties) {
            focusAt(0);
            return;
        }
        if (kind === "rule") {
            editor.selectBlocks(index, index);
            return;
        }
        edit.forceActiveFocus();
        const p = edit.mapFromItem(editor, x, 0);
        edit.cursorPosition = edit.positionAt(p.x, last ? edit.contentHeight - 2 : 1);
    }
    function cursorX() {
        return edit.mapToItem(editor, edit.cursorRectangle.x, 0).x;
    }
    // Delayed calls (Qt.callLater) can reach a row the editor has just replaced (undo rebuilds the list)
    property bool alive: true
    Component.onDestruction: alive = false
    function reformat() {
        if (alive && edit.preeditText === "" && plain() === source)
            render();
    }
    function cursor() {
        return edit.cursorPosition;
    }
}
