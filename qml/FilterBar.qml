// The conditions of a view above its table, as chips ("Property contains x"), and "+ Filter". A chip opens a card: the
// operator, the value (typed, or chosen among the options), "…" to remove. Each complete condition is written in the
// view at once; one still without a value stays here until it has one.
pragma ComponentBehavior: Bound
import QtQuick
import Fili.Carnet
import Fili.UI

Item {
    id: filters
    // The conditions of the view, as written: [{prop, op, value}]
    property var saved: []
    property bool editable: false
    // Of a column: its type, its name and the options of its values
    property var typeOf: column => "text"
    property var labelOf: column => column
    property var optionsOf: column => []
    // The properties a condition can be added on
    property var columns: []
    signal changed(var conditions)

    // Those shown: the saved ones and those not yet complete
    property var items: []
    property int current: -1
    readonly property int barHeight: items.length > 0 ? 36 : 0
    readonly property var shown: current >= 0 && current < items.length ? items[current] : null

    function valueless(op) { return op === "empty" || op === "filled"; }
    function complete(c) { return valueless(c.op) || c.value !== ""; }
    function plain(list) { return JSON.stringify(list.filter(complete).map(c => [c.prop, c.op, valueless(c.op) ? "" : c.value])); }
    onSavedChanged: if (plain(items) !== plain(saved)) {
        close();
        items = saved.map(c => ({ prop: c.prop, op: c.op, value: c.value || "" }));
    }
    // Another view
    function reset() {
        close();
        items = saved.map(c => ({ prop: c.prop, op: c.op, value: c.value || "" }));
    }
    function write() {
        writing.stop();
        if (plain(items) !== plain(saved))
            changed(items.filter(complete).map(c => ({ prop: c.prop, op: c.op, value: valueless(c.op) ? "" : c.value })));
    }
    Timer { id: writing; interval: 300; onTriggered: filters.write() }
    function change(index, field, value, later) {
        const list = items.slice();
        const c = { prop: list[index].prop, op: list[index].op, value: list[index].value };
        c[field] = value;
        list[index] = c;
        items = list;
        if (later)
            writing.restart();
        else
            write();
    }
    function remove(index) {
        const list = items.slice();
        list.splice(index, 1);
        close();
        items = list;
        write();
    }

    readonly property var names: ({
        "is": Fili.tr("is"), "not": Fili.tr("is not"), "contains": Fili.tr("contains"), "lacks": Fili.tr("does not contain"),
        "starts": Fili.tr("starts with"), "ends": Fili.tr("ends with"), "gt": Fili.tr("is over"), "lt": Fili.tr("is under"),
        "after": Fili.tr("is after"), "before": Fili.tr("is before"), "empty": Fili.tr("is empty"), "filled": Fili.tr("is not empty")
    })
    function nameOf(column, op) {
        if (typeOf(column) === "date" && (op === "gt" || op === "lt"))
            return names[op === "gt" ? "after" : "before"];
        return names[op] || op;
    }
    function operators(type) {
        const ops = type === "number" ? ["is", "not", "gt", "lt"]
                  : type === "date" ? ["is", "gt", "lt"]
                  : type === "select" || type === "status" || type === "check" ? ["is", "not"]
                  : type === "multi" || type === "person" ? ["contains", "lacks"]
                  : type === "files" ? []
                  : ["is", "not", "contains", "lacks", "starts", "ends"];
        return type === "check" ? ops : ops.concat(["empty", "filled"]);
    }
    function chosenValue(type) { return type === "select" || type === "status" || type === "multi" || type === "person" || type === "check"; }
    function valueText(c) {
        if (valueless(c.op))
            return "";
        if (typeOf(c.prop) === "check")
            return c.value === "true" ? Fili.tr("Checked") : c.value === "false" ? Fili.tr("Unchecked") : "";
        return c.value;
    }

    // A new condition on `column`, its card open
    function add(column) {
        const type = typeOf(column);
        const op = type === "check" ? "is" : type === "files" ? "filled"
                 : type === "select" || type === "status" || type === "number" || type === "date" ? "is" : "contains";
        items = items.concat([{ prop: column, op: op, value: type === "check" ? "true" : "" }]);
        write();
        // The chip is made first
        Qt.callLater(() => filters.openAt(filters.items.length - 1));
    }
    function openAt(index) {
        const chip = chips.itemAt(index);
        if (!chip)
            return;
        current = index;
        const p = chip.mapToItem(filters, 0, chip.height + 4);
        card.x = Math.max(FiliTheme.space1, Math.min(p.x, width - card.width - FiliTheme.space1));
        card.y = p.y;
        value.text = items[index].value;
        if (!chosenValue(typeOf(items[index].prop)) && !valueless(items[index].op))
            value.focusField();
        else
            card.forceActiveFocus();
    }
    function close() {
        if (writing.running)
            write();
        current = -1;
    }
    // The choice of a menu under `item`
    property var apply: null
    function choose(item, entries, then) {
        apply = then;
        const p = item.mapToItem(filters, 0, item.height + 2);
        menu.open(p.x, p.y, entries);
    }
    function addMenu(item) {
        choose(item, columns.map(c => ({ id: c, label: labelOf(c) })), id => add(id));
    }
    // The same choice, from the menu of the application
    function pick() {
        apply = id => add(id);
        menu.open(FiliTheme.space3, Math.max(barHeight, FiliTheme.space2), columns.map(c => ({ id: c, label: labelOf(c) })));
    }

    component Pill: Rectangle {
        id: pill
        property string text
        property bool chevron: true
        property real maxWidth: 260
        signal clicked()
        width: Math.min(maxWidth, Math.ceil(measure.advanceWidth) + 1 + 2 * FiliTheme.space2 + (chevron ? 12 + FiliTheme.space1 : 0))
        height: 24
        radius: height / 2
        color: area.containsMouse ? FiliTheme.surfaceHover : "transparent"
        border.width: FiliTheme.borderWidth
        border.color: FiliTheme.border
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: text
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        FocusRing {}
        TextMetrics { id: measure; font: label.font; text: pill.text }
        Text {
            id: label
            anchors { left: parent.left; leftMargin: FiliTheme.space2; right: arrow.visible ? arrow.left : parent.right; rightMargin: arrow.visible ? FiliTheme.space1 : FiliTheme.space2; verticalCenter: parent.verticalCenter }
            text: pill.text
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.sizeSmall
            color: FiliTheme.text
        }
        FiliIcon {
            id: arrow
            visible: pill.chevron
            anchors { right: parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
            name: "chevron-down"
            size: 12
            color: FiliTheme.textSecondary
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: pill.clicked() }
    }

    Flickable {
        visible: filters.items.length > 0
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: FiliTheme.space3; rightMargin: FiliTheme.space3 }
        height: filters.barHeight
        clip: true
        contentWidth: line.width
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentWidth > width
        Row {
            id: line
            height: parent.height
            spacing: FiliTheme.space2
            Repeater {
                id: chips
                model: filters.items.length
                Pill {
                    required property int index
                    readonly property var c: filters.items[index] || ({ prop: "", op: "is", value: "" })
                    // Null while the delegate is taken away
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    // A condition without its value says only its property
                    text: filters.complete(c) ? filters.labelOf(c.prop) + " " + filters.nameOf(c.prop, c.op) + " " + filters.valueText(c) : filters.labelOf(c.prop)
                    opacity: filters.editable ? 1 : 0.6
                    onClicked: if (filters.editable) filters.openAt(index)
                }
            }
            Pill {
                id: more
                visible: filters.editable
                anchors.verticalCenter: parent.verticalCenter
                chevron: false
                border.width: 0
                text: "+ " + Fili.tr("Filter")
                onClicked: filters.addMenu(more)
            }
        }
    }

    // A click elsewhere closes the card
    MouseArea {
        anchors.fill: parent
        visible: filters.current >= 0
        acceptedButtons: Qt.AllButtons
        onPressed: filters.close()
        onWheel: w => w.accepted = true
    }
    Rectangle {
        id: card
        visible: filters.shown !== null
        width: 260
        height: body.implicitHeight + 2 * FiliTheme.space2
        radius: FiliTheme.radiusControl + 2
        color: FiliTheme.surface
        border.width: FiliTheme.borderWidth
        border.color: FiliTheme.border
        readonly property string type: filters.shown ? filters.typeOf(filters.shown.prop) : "text"
        Keys.onEscapePressed: filters.close()
        Keys.onReturnPressed: filters.close()
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        Column {
            id: body
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: FiliTheme.space2 }
            spacing: FiliTheme.space2
            Item {
                width: parent.width
                height: 24
                Text {
                    id: name
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    width: Math.min(implicitWidth, 90)
                    text: filters.shown ? filters.labelOf(filters.shown.prop) : ""
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeSmall
                    color: FiliTheme.textSecondary
                }
                Pill {
                    id: operator
                    anchors { left: name.right; leftMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                    maxWidth: parent.width - name.width - dots.width - 2 * FiliTheme.space2
                    text: filters.shown ? filters.nameOf(filters.shown.prop, filters.shown.op) : ""
                    onClicked: filters.choose(operator, filters.operators(card.type).map(op => ({ id: op, label: filters.nameOf(filters.shown.prop, op), checked: op === filters.shown.op })),
                                              op => filters.change(filters.current, "op", op))
                }
                Rectangle {
                    id: dots
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 24
                    height: 22
                    radius: FiliTheme.radiusControl
                    color: dotsArea.containsMouse ? FiliTheme.surfaceHover : "transparent"
                    FiliIcon { anchors.centerIn: parent; name: "more"; size: 14; color: FiliTheme.textSecondary }
                    MouseArea {
                        id: dotsArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: filters.choose(dots, [{ id: "remove", label: Fili.tr("Remove filter"), iconName: "trash", danger: true }], () => filters.remove(filters.current))
                    }
                    Accessible.role: Accessible.Button
                    Accessible.name: Fili.tr("More")
                }
            }
            FiliTextField {
                id: value
                visible: filters.shown !== null && !filters.chosenValue(card.type) && !filters.valueless(filters.shown.op)
                width: parent.width
                height: 28
                placeholder: card.type === "date" ? Fili.tr("YYYY-MM-DD") : Fili.tr("Type a value…")
                onTextChanged: if (filters.shown && !filters.chosenValue(card.type) && text !== filters.shown.value) filters.change(filters.current, "value", text, true)
                onAccepted: filters.close()
                Keys.onEscapePressed: filters.close()
            }
            Pill {
                id: pick
                visible: filters.shown !== null && filters.chosenValue(card.type) && !filters.valueless(filters.shown.op)
                maxWidth: parent.width
                text: filters.shown && filters.valueText(filters.shown) !== "" ? filters.valueText(filters.shown) : Fili.tr("Choose a value…")
                onClicked: {
                    const c = filters.shown;
                    const entries = card.type === "check"
                        ? [{ id: "true", label: Fili.tr("Checked") }, { id: "false", label: Fili.tr("Unchecked") }]
                        : filters.optionsOf(c.prop).map(o => ({ id: o.name, label: o.name }));
                    filters.choose(pick, entries.map(e => ({ id: e.id, label: e.label, checked: e.id === c.value })), v => filters.change(filters.current, "value", v));
                }
            }
        }
    }
    FiliMenu {
        id: menu
        onActivated: id => {
            if (filters.apply)
                filters.apply(id);
            filters.apply = null;
        }
        onVisibleChanged: if (!visible && filters.current >= 0) Qt.callLater(() => card.forceActiveFocus())
    }
}
