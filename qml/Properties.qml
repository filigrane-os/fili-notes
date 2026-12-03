// The properties of a note (its front matter) as fields: a name and a value per line (text, date, list of chips, check
// box). What cannot be edited safely stays shown as source (the Markdown view changes it). Every change goes through
// the editor as the new text of the front matter (Note.editProperties), one undo step each.
import QtQuick
import Fili.Carnet
import Fili.UI

Column {
    id: panel
    property string source
    property var editor
    property int blockIndex: 0
    readonly property var props: JSON.parse(Note.properties(source))
    spacing: 2

    function change(edit) { editor.editProperties(blockIndex, edit); }
    // The name of property `i`, ready to be typed over
    function editName(i) {
        const line = rows.itemAt(i);
        if (line)
            line.editName();
    }

    component Field: TextInput {
        id: field
        // The value written; a field left or Enter gives the typed one
        property string value
        property string hint
        signal typed(string text)
        signal erase()
        text: value
        onValueChanged: text = value
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.size
        color: FiliTheme.text
        selectionColor: FiliTheme.selectionText
        selectedTextColor: FiliTheme.text
        selectByMouse: true
        activeFocusOnTab: true
        clip: true
        function commit() {
            if (text === value)
                return;
            typed(text);
            // Refused (a name already taken), or an "Add" field: back to what is written
            text = value;
        }
        onAccepted: commit()
        onActiveFocusChanged: if (!activeFocus) commit()
        Keys.onEscapePressed: { text = value; focus = false; }
        Text {
            visible: field.text === "" && field.preeditText === ""
            text: field.hint
            font: field.font
            color: FiliTheme.alpha(FiliTheme.muted, 0.7)
        }
    }

    Repeater {
        id: rows
        // A count, not the list: the fields live on through an edit, and Tab keeps the focus
        model: panel.props.length
        delegate: Item {
            id: line
            required property int index
            readonly property var modelData: panel.props[index] || ({ key: "", kind: "raw", value: "", items: [] })
            width: panel.width
            height: modelData.kind === "raw" ? raw.implicitHeight + 4 : Math.max(26, value.height + 4)
            function editName() { name.forceActiveFocus(); name.selectAll(); }
            HoverHandler { id: over }

            Text {
                id: raw
                visible: line.modelData.kind === "raw"
                width: parent.width - 24
                y: 2
                text: line.modelData.value
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
                font.family: FiliTheme.mono
                font.pixelSize: FiliTheme.sizeSmall
                color: FiliTheme.muted
            }
            Field {
                id: name
                visible: line.modelData.kind !== "raw"
                width: 130
                anchors.top: parent.top
                anchors.topMargin: 2
                value: line.modelData.key
                color: FiliTheme.muted
                Accessible.name: FiliHost.tr("Property name")
                onTyped: t => panel.change({ name: [line.index, t] })
            }
            Item {
                id: value
                visible: line.modelData.kind !== "raw"
                anchors { left: name.right; leftMargin: FiliTheme.space2; right: parent.right; rightMargin: 24; top: parent.top; topMargin: 2 }
                height: line.modelData.kind === "list" ? chips.height : 22

                Field {
                    visible: line.modelData.kind === "text" || line.modelData.kind === "date"
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    value: visible ? line.modelData.value : ""
                    hint: FiliHost.tr("Empty")
                    Accessible.name: line.modelData.key
                    onTyped: t => panel.change({ value: [line.index, t] })
                }
                FiliCheckBox {
                    visible: line.modelData.kind === "check"
                    anchors.verticalCenter: parent.verticalCenter
                    checked: line.modelData.value === "true"
                    onToggled: panel.change({ check: [line.index, line.modelData.value !== "true"] })
                }
                Flow {
                    id: chips
                    visible: line.modelData.kind === "list"
                    width: parent.width
                    spacing: FiliTheme.space1
                    Repeater {
                        model: line.modelData.items
                        delegate: Rectangle {
                            id: chip
                            required property string modelData
                            required property int index
                            width: Math.min(label.implicitWidth + 28, chips.width)
                            height: 22
                            radius: 11
                            color: FiliTheme.hoverFill
                            Text {
                                id: label
                                anchors { left: parent.left; leftMargin: FiliTheme.space2; right: cross.left; verticalCenter: parent.verticalCenter }
                                text: chip.modelData
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                font.family: FiliTheme.font
                                font.pixelSize: FiliTheme.sizeSmall
                                color: FiliTheme.text
                            }
                            Text {
                                id: cross
                                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                width: 12
                                horizontalAlignment: Text.AlignHCenter
                                text: "×"
                                font.pixelSize: FiliTheme.size
                                color: crossArea.containsMouse ? FiliTheme.text : FiliTheme.muted
                                MouseArea {
                                    id: crossArea
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    onClicked: panel.change({ items: [line.index, line.modelData.items.filter((x, k) => k !== chip.index)] })
                                }
                            }
                        }
                    }
                    Field {
                        width: 90
                        height: 22
                        verticalAlignment: TextInput.AlignVCenter
                        value: ""
                        hint: FiliHost.tr("Add…")
                        Accessible.name: line.modelData.key
                        onTyped: t => {
                            const more = t.split(",").map(x => x.trim().replace(/^#/, "")).filter(x => x !== "");
                            if (more.length > 0)
                                panel.change({ items: [line.index, line.modelData.items.concat(more)] });
                        }
                    }
                }
            }
            Text {
                anchors { right: parent.right; top: parent.top; topMargin: 3 }
                width: 18
                horizontalAlignment: Text.AlignHCenter
                // Transparent, not hidden: hiding what takes the pointer would loop with the hover of the line
                opacity: over.hovered || removeArea.containsMouse ? 1 : 0
                text: "×"
                font.pixelSize: FiliTheme.size + 2
                color: removeArea.containsMouse ? FiliTheme.danger : FiliTheme.muted
                MouseArea {
                    id: removeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: panel.change({ remove: line.index })
                }
                Accessible.role: Accessible.Button
                Accessible.name: FiliHost.tr("Remove property")
            }
        }
    }
    Text {
        text: "+ " + FiliHost.tr("Add property")
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.sizeSmall
        color: addArea.containsMouse ? FiliTheme.text : FiliTheme.muted
        topPadding: 2
        MouseArea {
            id: addArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: panel.editor.addProperty()
        }
    }
}
