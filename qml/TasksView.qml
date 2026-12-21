// The tasks of the to-do lists (notes with `type: todo`; of every note when "Include Checkboxes from All Notes" is on,
// or of one list), in the place of the list of notes: Overdue, Today, Upcoming and No Date, then Done (folded). A task is due on its 📅 date, else on its ⏳ date (the Tasks plugin of Obsidian). A click opens its note
// on its block; the box ticks it in its note (through the editor that has the note open, else in the file, only that
// line changing); a right click offers its due date, Agenda and a reminder.
pragma ComponentBehavior: Bound
import QtQuick
import Fili.Carnet
import Fili.UI

Item {
    id: view
    // The window (Main.qml): its panes and notes; the vault
    required property var host
    required property var vault
    property string query: ""
    // One list (its path), "" for all of them; the checkboxes of every note too (kept with the window)
    property string listPath: ""
    property string listTitle: ""
    property bool all: Fili.uiState("tasksAll") === "true"
    function setAll(on) {
        all = on;
        Fili.setUiState("tasksAll", on ? "true" : "false");
        reload();
    }
    function setList(path, title) {
        listPath = path;
        listTitle = title;
        reload();
    }
    // The tasks of the vault (bridge.rs tasks_json), and the groups folded
    property var tasks: []
    property var folded: ["done"]
    readonly property string today: Fili.today()
    readonly property var groups: [
        { id: "overdue", label: Fili.tr("Overdue") },
        { id: "today", label: Fili.tr("Today") },
        { id: "upcoming", label: Fili.tr("Upcoming") },
        { id: "none", label: Fili.tr("No Date") },
        { id: "done", label: Fili.tr("Done") }
    ]
    // Headers and tasks, in order: {header, label, count} or {task}
    readonly property var rows: {
        const out = [];
        for (const g of groups) {
            const mine = tasks.filter(t => t.group === g.id);
            if (mine.length === 0)
                continue;
            out.push({ header: g.id, label: g.label, count: mine.length });
            if (folded.indexOf(g.id) < 0)
                for (const t of mine)
                    out.push({ task: t });
        }
        return out;
    }
    readonly property int open: tasks.filter(t => !t.done).length
    // The task chosen with the keyboard or the mouse ("path#block")
    property string picked: ""
    signal menuAsked(var task, point at)
    // The button of the header: which lists to show
    signal listMenuAsked(point at)

    function key(t) { return t.path + "#" + t.block; }
    function reload() {
        tasks = JSON.parse(view.vault.tasks(query, listPath, all));
    }
    onQueryChanged: reload()
    onVisibleChanged: if (visible) reload()
    Component.onCompleted: {
        const f = Fili.uiState("tasksFolded");
        if (f !== "")
            try { folded = JSON.parse(f); } catch (e) {}
    }
    function fold(id) {
        const i = folded.indexOf(id);
        folded = i < 0 ? folded.concat([id]) : folded.filter(x => x !== id);
        Fili.setUiState("tasksFolded", JSON.stringify(folded));
    }

    // The editor of a pane that has the note open, null when none
    function editorOf(path) {
        const p = host.allPanes().find(p => p.note === path);
        return p ? p.editor : null;
    }
    // The index of the block of a task in an editor: where the list saw it, else the first task with its text; -1
    function blockIn(editor, t) {
        const m = editor.model;
        const same = i => i >= 0 && i < m.count && m.get(i).kind === "todo" && m.get(i).text === t.text;
        if (same(t.block))
            return t.block;
        for (let i = 0; i < m.count; i++)
            if (same(i))
                return i;
        return -1;
    }
    // Ticks or unticks a task where it is written: the editor holding its note does it (one writer), else the file
    function toggle(t, on) {
        const editor = editorOf(t.path);
        if (editor) {
            const i = blockIn(editor, t);
            if (i < 0) {
                host.problem = Fili.tr("This task changed since it was listed");
                reload();
                return false;
            }
            editor.setChecked(i, on);
            // After the done date (DoneStamp, called later too)
            Qt.callLater(() => { editor.saveNow(); host.rescan(); });
            return true;
        }
        const error = view.vault.toggleTask(t.path, t.block, t.text, on);
        if (error !== "")
            host.problem = error;
        host.reread();
        return error === "";
    }
    // Opens the note of a task, the cursor on its block
    function show(t) {
        picked = key(t);
        if (!host.openNote(t.path))
            return null;
        // A narrow window has no room for both: the note takes the place of the tasks
        if (!host.listShown)
            host.setFilter("");
        const editor = host.editor;
        const i = blockIn(editor, t);
        // A to-do list stays a list: the keyboard on the row of the task
        if (host.view === "list") {
            if (i >= 0)
                Qt.callLater(() => host.pane.list.focusUid(editor.model.get(i).uid, -1));
            return i >= 0 ? { editor: editor, index: i } : null;
        }
        if (host.view !== "blocks")
            host.showView("blocks");
        if (i >= 0) {
            editor.view.positionViewAtIndex(i, ListView.Center);
            editor.focusBlock(i, editor.model.get(i).text.length);
        }
        return i >= 0 ? { editor: editor, index: i } : null;
    }
    function step(n) {
        const listed = rows.filter(r => r.task).map(r => r.task);
        if (listed.length === 0)
            return;
        const at = listed.findIndex(t => key(t) === picked);
        const t = listed[Math.max(0, Math.min(listed.length - 1, at < 0 ? 0 : at + n))];
        picked = key(t);
        list.positionViewAtIndex(rows.findIndex(r => r.task && key(r.task) === picked), ListView.Contain);
    }
    function pickedTask() {
        const r = rows.find(r => r.task && key(r.task) === picked);
        return r ? r.task : null;
    }
    // "Today", "Tomorrow", "Yesterday", the day of the week within a week, else the date
    function dayLabel(day) {
        if (day === "")
            return "";
        if (day === today)
            return Fili.tr("Today");
        if (day === Fili.dayAfter(1))
            return Fili.tr("Tomorrow");
        if (day === Fili.dayAfter(-1))
            return Fili.tr("Yesterday");
        const d = new Date(+day.slice(0, 4), +day.slice(5, 7) - 1, +day.slice(8, 10), 12);
        const far = day > Fili.dayAfter(6) || day < Fili.dayAfter(-6);
        return d.toLocaleDateString(Qt.locale(), far ? (day.slice(0, 4) === today.slice(0, 4) ? "d MMM" : "d MMM yyyy") : "dddd");
    }
    readonly property var priorityLabels: ({ highest: Fili.tr("Highest"), high: Fili.tr("High"), medium: Fili.tr("Medium"), low: Fili.tr("Low"), lowest: Fili.tr("Lowest") })

    Item {
        id: head
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: 40
        Text {
            id: headTitle
            anchors { left: parent.left; leftMargin: FiliTheme.space3; right: picker.left; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
            text: view.listPath !== "" ? view.listTitle : view.all ? Fili.tr("All Tasks") : Fili.tr("All Lists")
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.size
            font.weight: FiliTheme.weightAccent
            color: FiliTheme.text
        }
        FiliIconButton {
            id: picker
            anchors { right: parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
            name: "filter"
            iconSize: 14
            toggled: view.listPath !== "" || view.all
            tip: Fili.tr("Show Lists")
            onClicked: view.listMenuAsked(mapToItem(null, 0, height))
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 1
            color: FiliTheme.divider
        }
    }
    ListView {
        id: list
        anchors { top: head.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
        clip: true
        model: view.rows
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        KineticScroll {}
        Keys.onUpPressed: view.step(-1)
        Keys.onDownPressed: view.step(1)
        Keys.onReturnPressed: { const t = view.pickedTask(); if (t) view.show(t); }
        Keys.onSpacePressed: { const t = view.pickedTask(); if (t) view.toggle(t, !t.done); }
        delegate: Loader {
            id: slot
            required property var modelData
            required property int index
            width: list.width
            sourceComponent: modelData.header ? headerRow : taskRow
            Component {
                id: headerRow
                Item {
                    width: slot.width
                    height: 32
                    readonly property bool foldable: slot.modelData.header === "done"
                    MouseArea {
                        anchors.fill: parent
                        enabled: parent.foldable
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: view.fold(slot.modelData.header)
                    }
                    Row {
                        anchors { left: parent.left; leftMargin: FiliTheme.space3; bottom: parent.bottom; bottomMargin: FiliTheme.space1 }
                        spacing: FiliTheme.space1
                        Text {
                            text: slot.modelData.label
                            textFormat: Text.PlainText
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.sizeSmall
                            font.weight: FiliTheme.weightAccent
                            color: slot.modelData.header === "overdue" ? FiliTheme.danger : FiliTheme.textSecondary
                        }
                        Text {
                            text: slot.modelData.count
                            textFormat: Text.PlainText
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.sizeSmall
                            color: FiliTheme.muted
                        }
                        FiliIcon {
                            visible: parent.parent.foldable
                            anchors.verticalCenter: parent.verticalCenter
                            name: view.folded.indexOf(slot.modelData.header) >= 0 ? "chevron-right" : "chevron-down"
                            size: 12
                            color: FiliTheme.muted
                        }
                    }
                    Accessible.role: Accessible.Heading
                    Accessible.name: slot.modelData.label
                }
            }
            Component {
                id: taskRow
                Rectangle {
                    id: row
                    readonly property var task: slot.modelData.task
                    readonly property bool current: view.key(task) === view.picked
                    readonly property string due: task.due !== "" ? task.due : task.scheduled
                    // The day, then the done date, the priority and the recurrence; the note comes last and takes what is left
                    readonly property string dayText: due === "" ? "" : (task.due !== "" ? "" : Fili.tr("Scheduled") + " ") + view.dayLabel(due)
                    readonly property string restText: {
                        const out = [];
                        if (task.done && task.doneDate !== "")
                            out.push(Fili.tr("Done %1").replace("%1", view.dayLabel(task.doneDate)));
                        if (task.priority !== "")
                            out.push(view.priorityLabels[task.priority] || task.priority);
                        if (task.recurrence !== "")
                            out.push("🔁 " + task.recurrence);
                        return out.join(" · ");
                    }
                    width: slot.width
                    height: 52
                    color: current ? (area.containsMouse ? FiliTheme.selectionHover : FiliTheme.selection) : area.containsMouse ? FiliTheme.hoverFill : "transparent"
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            view.picked = view.key(row.task);
                            if (mouse.button === Qt.RightButton) {
                                list.forceActiveFocus();
                                view.menuAsked(row.task, mapToItem(null, mouse.x, mouse.y));
                            } else {
                                view.show(row.task);
                            }
                        }
                    }
                    FiliCheckBox {
                        id: box
                        anchors { left: parent.left; leftMargin: FiliTheme.space3 + row.task.depth * FiliTheme.space3; top: parent.top; topMargin: FiliTheme.space2 - 2 }
                        checked: row.task.done
                        label: ""
                        width: 16
                        Accessible.name: row.task.title
                        onToggled: view.toggle(row.task, !row.task.done)
                    }
                    Column {
                        anchors { left: box.right; leftMargin: FiliTheme.space2; right: parent.right; rightMargin: FiliTheme.space3; top: parent.top; topMargin: FiliTheme.space2 }
                        spacing: FiliTheme.space1 - 2
                        Text {
                            width: parent.width
                            text: row.task.title !== "" ? row.task.title : Fili.tr("Untitled Task")
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            textFormat: Text.PlainText
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.size
                            font.strikeout: row.task.done
                            color: row.task.done ? FiliTheme.textSecondary : FiliTheme.text
                        }
                        Row {
                            width: parent.width
                            Text {
                                id: dayLine
                                text: row.dayText
                                visible: text !== ""
                                textFormat: Text.PlainText
                                font.family: FiliTheme.font
                                font.pixelSize: FiliTheme.sizeSmall
                                color: row.task.group === "overdue" ? FiliTheme.danger : row.task.group === "today" ? FiliTheme.accentColor : FiliTheme.textSecondary
                            }
                            Text {
                                id: restLine
                                text: (dayLine.visible ? " · " : "") + row.restText
                                visible: row.restText !== ""
                                textFormat: Text.PlainText
                                font.family: FiliTheme.font
                                font.pixelSize: FiliTheme.sizeSmall
                                color: FiliTheme.textSecondary
                            }
                            Text {
                                width: Math.max(0, parent.width - (dayLine.visible ? dayLine.implicitWidth : 0) - (restLine.visible ? restLine.implicitWidth : 0))
                                text: (dayLine.visible || restLine.visible ? " · " : "") + row.task.note
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                font.family: FiliTheme.font
                                font.pixelSize: FiliTheme.sizeSmall
                                color: FiliTheme.textSecondary
                            }
                        }
                    }
                    Accessible.role: Accessible.ListItem
                    Accessible.name: [row.task.title, row.dayText, row.restText, row.task.note].filter(x => x !== "").join(", ")
                }
            }
        }
    }
    FiliScrollBar { flick: list; anchors { top: list.top; bottom: list.bottom; right: list.right } }
    FiliEmptyState {
        anchors.fill: list
        visible: view.tasks.length === 0
        markWidth: 0
        text: view.query !== "" ? Fili.tr("No task matches this search") : view.all ? Fili.tr("No task yet: write “- [ ] ” in a note, or type [] at the start of a line")
                                                                                    : Fili.tr("No task in the lists: File > New List makes one")
    }
}
