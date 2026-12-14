// A view made or changed: its name, the folders and the tags it takes its notes from (any of those checked, in each
// list; both lists together), and conditions on their properties (all of them), with the number of notes this gives.
pragma ComponentBehavior: Bound
import QtQuick
import Fili.Carnet
import Fili.UI

FiliDialog {
    id: dlg
    // The view changed ("": a new one)
    property string rel: ""
    property var folderNames: []
    property var tagNames: []
    property var propertyNames: []
    property var folders: []
    property var tags: []
    // The vault, for the number of notes; the menu of the window the choices open in
    property var vault: null
    property var menu: null
    property int found: 0
    signal save(string rel, string name, string def)

    readonly property var operators: [
        { id: "is", label: Fili.tr("is") }, { id: "not", label: Fili.tr("is not") }, { id: "contains", label: Fili.tr("contains") },
        { id: "lacks", label: Fili.tr("does not contain") }, { id: "starts", label: Fili.tr("starts with") }, { id: "ends", label: Fili.tr("ends with") },
        { id: "gt", label: Fili.tr("is over") }, { id: "lt", label: Fili.tr("is under") },
        { id: "empty", label: Fili.tr("is empty") }, { id: "filled", label: Fili.tr("is not empty") }
    ]
    function valueless(op) { return op === "empty" || op === "filled"; }

    title: rel === "" ? Fili.tr("New View") : Fili.tr("Edit View")
    confirmLabel: rel === "" ? Fili.tr("Create") : Fili.tr("Save")
    confirmEnabled: nameField.text.trim() !== ""
    cardWidth: 520
    onAccepted: dlg.save(rel, nameField.text, def())

    ListModel { id: conditions }

    // The filters as the vault takes them; a condition not yet written is left out
    function def() {
        const list = [];
        for (let i = 0; i < conditions.count; i++) {
            const c = conditions.get(i);
            if (c.prop !== "" && (valueless(c.op) || c.value.trim() !== ""))
                list.push({ prop: c.prop, op: c.op, value: valueless(c.op) ? "" : c.value.trim() });
        }
        return JSON.stringify({ folders: folders, tags: tags, conditions: list });
    }
    function recount() {
        if (visible && vault)
            found = vault.count(def());
    }
    function show(viewRel, name, filters) {
        rel = viewRel;
        folders = (filters.folders || []).slice();
        tags = (filters.tags || []).slice();
        // A folder or a tag no note has any more stays in the list, to be unchecked
        folderNames = folderNames.concat(folders.filter(f => folderNames.indexOf(f) < 0));
        tagNames = tagNames.concat(tags.filter(t => tagNames.indexOf(t) < 0));
        conditions.clear();
        for (const c of filters.conditions || [])
            conditions.append({ prop: c.prop, op: c.op, value: c.value || "" });
        nameField.text = name;
        open();
        recount();
        nameField.forceActiveFocus();
    }
    function toggled(list, name) {
        return list.indexOf(name) >= 0 ? list.filter(x => x !== name) : list.concat([name]);
    }
    function addCondition() {
        conditions.append({ prop: propertyNames.length > 0 ? propertyNames[0] : "", op: "is", value: "" });
        recount();
    }
    // A choice among `entries` in the menu of the window, under `item`
    property var chosen: null
    function choose(item, entries, apply) {
        chosen = apply;
        const p = item.mapToItem(menu.parent, 0, item.height + 2);
        menu.open(p.x, p.y, entries);
    }
    Connections {
        target: dlg.menu
        function onActivated(id) {
            if (dlg.chosen)
                dlg.chosen(id);
            dlg.chosen = null;
            dlg.recount();
        }
        function onVisibleChanged() {
            if (!dlg.menu.visible && dlg.visible)
                dlg.forceActiveFocus();
        }
    }

    component Heading: Text {
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.sizeSmall
        font.weight: FiliTheme.weightAccent
        color: FiliTheme.textSecondary
        elide: Text.ElideRight
    }
    // A list of names to check, scrolling past six
    component Checks: Column {
        id: checks
        property string heading
        property var names: []
        property var checked: []
        property string prefix: ""
        signal flipped(string name)
        spacing: FiliTheme.space1
        Heading { text: checks.heading; width: checks.width }
        Item {
            width: checks.width
            height: Math.max(22, Math.min(rows.contentHeight, 22 * 6))
            ListView {
                id: rows
                anchors.fill: parent
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height
                model: checks.names
                KineticScroll {}
                delegate: Item {
                    id: line
                    required property string modelData
                    width: rows.width
                    height: 22
                    FiliCheckBox {
                        id: box
                        anchors.verticalCenter: parent.verticalCenter
                        checked: checks.checked.indexOf(line.modelData) >= 0
                        onToggled: checks.flipped(line.modelData)
                        Accessible.name: line.modelData
                    }
                    Text {
                        anchors { left: box.right; right: parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                        text: checks.prefix + line.modelData
                        elide: Text.ElideMiddle
                        textFormat: Text.PlainText
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.size
                        color: FiliTheme.text
                        MouseArea { anchors.fill: parent; onClicked: checks.flipped(line.modelData) }
                    }
                }
            }
            Text {
                visible: checks.names.length === 0
                text: Fili.tr("None yet")
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.sizeSmall
                color: FiliTheme.muted
            }
            FiliScrollBar { flick: rows; anchors { top: rows.top; bottom: rows.bottom; right: rows.right } }
        }
    }
    // A value chosen from a menu
    component Choice: Rectangle {
        id: choice
        property string text
        signal clicked()
        height: 26
        radius: FiliTheme.radiusControl
        color: choiceArea.containsMouse ? FiliTheme.surfaceHover : "transparent"
        border.width: FiliTheme.borderWidth
        border.color: FiliTheme.border
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: text
        Keys.onSpacePressed: clicked()
        FocusRing {}
        Text {
            anchors { left: parent.left; leftMargin: FiliTheme.space2; right: parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
            text: choice.text
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.sizeList
            color: FiliTheme.text
        }
        MouseArea { id: choiceArea; anchors.fill: parent; hoverEnabled: true; onClicked: choice.clicked() }
    }

    FiliTextField {
        id: nameField
        width: parent.width
        placeholder: Fili.tr("Name of the view")
    }
    Row {
        width: parent.width
        spacing: FiliTheme.space3
        Checks {
            width: (parent.width - parent.spacing) / 2
            heading: Fili.tr("Folders")
            names: dlg.folderNames
            checked: dlg.folders
            onFlipped: name => { dlg.folders = dlg.toggled(dlg.folders, name); dlg.recount(); }
        }
        Checks {
            width: (parent.width - parent.spacing) / 2
            heading: Fili.tr("Tags")
            prefix: "#"
            names: dlg.tagNames
            checked: dlg.tags
            onFlipped: name => { dlg.tags = dlg.toggled(dlg.tags, name); dlg.recount(); }
        }
    }
    Column {
        width: parent.width
        spacing: FiliTheme.space1
        Heading { text: Fili.tr("Filters"); width: parent.width }
        ListView {
            id: filterList
            width: parent.width
            height: Math.min(contentHeight, 30 * 4)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            model: conditions
            KineticScroll {}
            delegate: Item {
                id: row
                required property int index
                required property string prop
                required property string op
                required property string value
                width: filterList.width
                height: 30
                Choice {
                    id: propChoice
                    width: 150
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.prop === "" ? Fili.tr("Property") : row.prop === "file.name" ? Fili.tr("Title") : row.prop
                    onClicked: dlg.choose(propChoice, dlg.propertyNames.map(n => ({ id: n, label: n })), id => conditions.setProperty(row.index, "prop", id))
                }
                Choice {
                    id: opChoice
                    anchors { left: propChoice.right; leftMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                    width: 140
                    text: (dlg.operators.find(o => o.id === row.op) || dlg.operators[0]).label
                    onClicked: dlg.choose(opChoice, dlg.operators, id => conditions.setProperty(row.index, "op", id))
                }
                FiliTextField {
                    visible: !dlg.valueless(row.op)
                    anchors { left: opChoice.right; leftMargin: FiliTheme.space2; right: remove.left; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                    height: 26
                    placeholder: Fili.tr("Value")
                    Component.onCompleted: text = row.value
                    onTextChanged: if (text !== row.value) { conditions.setProperty(row.index, "value", text); dlg.recount(); }
                }
                FiliButton {
                    id: remove
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    label: "×"
                    Accessible.name: Fili.tr("Remove filter")
                    onClicked: { conditions.remove(row.index); dlg.recount(); }
                }
            }
        }
        FiliButton {
            visible: dlg.propertyNames.length > 0
            iconName: "plus"
            label: Fili.tr("Add Filter")
            onClicked: dlg.addCondition()
        }
        Text {
            visible: dlg.propertyNames.length === 0
            width: parent.width
            wrapMode: Text.Wrap
            text: Fili.tr("Filters take the properties of your notes: none has one yet.")
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.sizeSmall
            color: FiliTheme.muted
        }
    }
    Text {
        width: parent.width
        horizontalAlignment: Text.AlignRight
        text: dlg.found === 1 ? Fili.tr("1 note") : Fili.tr("%1 notes").replace("%1", dlg.found)
        font.family: FiliTheme.mono
        font.pixelSize: FiliTheme.sizeSmall
        color: FiliTheme.muted
    }
}
