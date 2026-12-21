// A to-do list (a note with `type: todo` in its front matter) shown as a list, like Reminders: its `- [ ]` items as rows
// with a box, their words written in place; its `##` headings as sections; the tasks done folded at the bottom of each
// section. It reads and writes the blocks of the pane's editor (hidden while the list is shown), so the editor keeps
// saving, undoing and reloading the note: one writer, the same undo, the other panes kept in step. Only the blocks
// touched are written again; every other byte of the file stays. The text that is not a task is shown, muted, as it is.
pragma ComponentBehavior: Bound
import QtQuick
import Fili.Carnet
import Fili.UI

FocusScope {
    id: todo
    // The FiliBlockEditor of the pane: its model is the note
    required property var editor
    property string title: ""
    // Sections folded (heading uid -> true) and sections whose done tasks are shown ("top" for the one before any heading)
    property var folded: ({})
    property var shownDone: ({})
    // Tasks just ticked stay in place a moment before they join the done ones
    property var recent: ({})
    property int openCount: 0
    property int doneCount: 0
    // The row to give the keyboard to once the rows are up to date: {uid, pos}
    property var wanted: null
    readonly property string today: Fili.today()
    // A row asks for its menu, or for the calendar of its due date (block index of the editor, window coordinates)
    signal menuAsked(int index, point at)
    signal dueAsked(int index, point at)

    ListModel { id: rows }
    readonly property alias rowModel: rows
    readonly property alias listView: view

    // ---- The rows, from the blocks ------------------------------------------------------------------------------
    property bool queued: false
    function later() {
        if (queued)
            return;
        queued = true;
        Qt.callLater(sync);
    }
    Connections {
        target: todo.editor.model
        function onDataChanged() { todo.later(); }
        function onRowsInserted() { todo.later(); }
        function onRowsRemoved() { todo.later(); }
        function onRowsMoved() { todo.later(); }
        function onModelReset() { todo.later(); }
    }
    onVisibleChanged: if (visible) sync()
    Component.onCompleted: sync()

    function entry(o) {
        return Object.assign({ key: "", type: "", uid: -1, text: "", full: "", checked: false, depth: 0, due: "", dueGroup: "",
                               priority: "", recurrence: "", count: 0, open: false, sec: "", level: 0 }, o);
    }
    property var fieldsCache: ({})
    function fieldsOf(text) {
        let f = fieldsCache[text];
        if (f === undefined) {
            f = JSON.parse(Fili.taskFields(text));
            fieldsCache[text] = f;
        }
        return f;
    }
    function dueGroup(day) {
        if (day === "")
            return "";
        return day < today ? "overdue" : day === today ? "today" : "later";
    }
    function sync() {
        queued = false;
        if (!visible && rows.count > 0)
            return;
        const m = editor.model;
        if (Object.keys(fieldsCache).length > 2000)
            fieldsCache = ({});
        const sections = [{ uid: "top", heading: null, items: [], done: [] }];
        let open = 0, done = 0;
        for (let i = 0; i < m.count; i++) {
            const b = m.get(i);
            if (i === 0 && b.kind === "front")
                continue;
            if (b.kind === "heading") {
                sections.push({ uid: String(b.uid), heading: b, items: [], done: [] });
                continue;
            }
            const s = sections[sections.length - 1];
            if (b.kind === "todo") {
                const f = fieldsOf(b.text);
                const head = Fili.taskHead(b.text);
                const e = entry({ key: "t" + b.uid, type: "task", uid: b.uid, text: head, full: b.text, checked: b.checked, depth: b.depth,
                                  due: f.due !== "" ? f.due : f.scheduled, dueGroup: dueGroup(f.due !== "" ? f.due : f.scheduled),
                                  priority: f.priority, recurrence: f.recurrence, sec: s.uid });
                if (b.checked)
                    done++;
                else
                    open++;
                if (b.checked && !recent[b.uid])
                    s.done.push(e);
                else
                    s.items.push(e);
            } else {
                const line = b.text.split("\n")[0];
                const shown = b.kind === "bullet" ? "• " + line : b.kind === "number" ? b.number + ". " + line : b.kind === "rule" ? "———" : line;
                s.items.push(entry({ key: "n" + b.uid, type: "note", uid: b.uid, text: shown, depth: b.depth || 0, sec: s.uid }));
            }
        }
        const out = [];
        const headings = sections.length > 1;
        for (const s of sections) {
            if (s.heading) {
                const n = s.items.filter(e => e.type === "task").length;
                out.push(entry({ key: "s" + s.uid, type: "section", uid: s.heading.uid, text: s.heading.text, level: s.heading.level,
                                 count: n, open: !folded[s.uid], sec: s.uid }));
                if (folded[s.uid])
                    continue;
            } else if (headings && s.items.length === 0 && s.done.length === 0) {
                continue;
            }
            for (const e of s.items)
                out.push(e);
            out.push(entry({ key: "a" + s.uid, type: "add", sec: s.uid }));
            if (s.done.length > 0) {
                const shown = !!shownDone[s.uid];
                out.push(entry({ key: "d" + s.uid, type: "done", count: s.done.length, open: shown, sec: s.uid }));
                if (shown)
                    for (const e of s.done)
                        out.push(e);
            }
        }
        out.push(entry({ key: "newsection", type: "newsection" }));
        patch(out);
        openCount = open;
        doneCount = done;
        if (wanted) {
            const w = wanted;
            wanted = null;
            focusUid(w.uid, w.pos);
        }
    }
    // The rows changed in place, so that a row being written keeps its field and its cursor
    function patch(out) {
        for (let i = 0; i < out.length; i++) {
            const e = out[i];
            if (i >= rows.count || rows.get(i).key !== e.key) {
                let j = -1;
                for (let k = i + 1; k < rows.count; k++)
                    if (rows.get(k).key === e.key) {
                        j = k;
                        break;
                    }
                if (j < 0) {
                    rows.insert(i, e);
                    continue;
                }
                rows.move(j, i, 1);
            }
            const r = rows.get(i);
            for (const k in e)
                if (r[k] !== e[k])
                    rows.setProperty(i, k, e[k]);
        }
        if (rows.count > out.length)
            rows.remove(out.length, rows.count - out.length);
    }

    // ---- Focus ----------------------------------------------------------------------------------------------
    function rowOf(uid) {
        for (let r = 0; r < rows.count; r++) {
            const e = rows.get(r);
            if (e.uid === uid && (e.type === "task" || e.type === "section"))
                return r;
        }
        return -1;
    }
    function focusUid(uid, pos) {
        const r = rowOf(uid);
        if (r < 0)
            return false;
        view.positionViewAtIndex(r, ListView.Contain);
        view.forceLayout();
        const it = view.itemAtIndex(r);
        if (!it || !it.item || !it.item.focusText)
            return false;
        it.item.focusText(pos === undefined ? -1 : pos);
        return true;
    }
    // The row that has the keyboard: its block index in the editor, -1
    function currentIndex() {
        for (let r = 0; r < rows.count; r++) {
            const it = view.itemAtIndex(r);
            if (it && it.item && it.item.typing)
                return editor.indexOfUid(rows.get(r).uid);
        }
        return -1;
    }
    // Under the row of block `i`, in window coordinates (the calendar of its due date opens there)
    function pointOf(i) {
        const r = rowOf(editor.model.get(i).uid);
        const it = r >= 0 ? view.itemAtIndex(r) : null;
        return it ? it.mapToItem(null, FiliTheme.space6, it.height) : Qt.point(FiliTheme.space6, FiliTheme.space6);
    }
    function focusedUid() {
        const i = currentIndex();
        return i >= 0 ? editor.model.get(i).uid : -1;
    }
    // The keyboard on the first task (a list just opened), or on the add row of an empty list
    function focusFirst() {
        for (let r = 0; r < rows.count; r++)
            if (rows.get(r).type === "task")
                return focusUid(rows.get(r).uid, -1);
        todo.forceActiveFocus();
        return false;
    }
    // Up and down: the next row that can be written
    function step(uid, n, pos) {
        let r = rowOf(uid);
        for (r += n; r >= 0 && r < rows.count; r += n) {
            const t = rows.get(r).type;
            if (t === "task" || t === "section")
                return focusUid(rows.get(r).uid, pos);
        }
        return false;
    }

    // ---- Edits, through the editor (one undo step each, saved by it) ------------------------------------------
    function isList(i) {
        return i >= 0 && i < editor.model.count && ["bullet", "number", "todo"].indexOf(editor.model.get(i).kind) >= 0;
    }
    // The words of a task written in its row: the fields at its end stay
    function typed(uid, head) {
        const i = editor.indexOfUid(uid);
        if (i < 0)
            return "";
        const b = editor.model.get(i);
        const tail = b.text.slice(Fili.taskHead(b.text).length).replace(/^\s+/, "");
        const text = tail === "" ? head : head.trim() === "" ? tail : head.replace(/\s+$/, "") + " " + tail;
        if (text !== b.text) {
            editor.setFields(i, { text: text });
            editor.changed("type", i);
        }
        return text;
    }
    function typedHeading(uid, text) {
        const i = editor.indexOfUid(uid);
        if (i < 0 || editor.model.get(i).text === text)
            return;
        editor.setFields(i, { text: text });
        editor.changed("type", i);
    }
    function setChecked(uid, on) {
        const i = editor.indexOfUid(uid);
        if (i < 0)
            return;
        if (on) {
            const r = Object.assign({}, recent);
            r[uid] = true;
            recent = r;
            settle.restart();
        }
        editor.setChecked(i, on);
    }
    Timer {
        id: settle
        interval: 1200
        onTriggered: { todo.recent = ({}); todo.sync(); }
    }
    // A new task at block index `at`, like the one at `like` (depth, indent, marker); the empty lines after the block
    // before it move to the new one, so a list stays tight
    function insertTask(at, like, text) {
        const m = editor.model;
        const nb = editor.blank("todo");
        nb.text = text;
        if (like >= 0 && like < m.count && isList(like)) {
            const l = m.get(like);
            nb.depth = l.depth;
            nb.indent = l.indent;
            nb.marker = l.kind === "number" ? "-" : l.marker;
        }
        const before = at - 1;
        if (before >= 0 && isList(before) && m.get(before).blanks > 0) {
            nb.blanks = m.get(before).blanks;
            m.setProperty(before, "blanks", 0);
        } else if (before >= 0 && at >= m.count && m.get(before).blanks >= 0 && !isList(before)) {
            // After a paragraph or a heading at the end of the note: a blank line between them
            nb.blanks = m.get(before).blanks;
            m.setProperty(before, "blanks", Math.max(1, m.get(before).blanks));
        }
        m.insert(at, nb);
        editor.changed("struct", at);
        return nb.uid;
    }
    // Return in a task: the words after the cursor go to a new task below
    function splitAt(uid, head, pos) {
        const i = editor.indexOfUid(uid);
        if (i < 0)
            return;
        const b = editor.model.get(i);
        const keep = head.slice(0, pos), moved = head.slice(pos);
        // An empty task: Return leaves the list of subtasks, then the list
        if (head.trim() === "" && b.depth > 0) {
            indent(uid, -1);
            return;
        }
        if (keep !== head) {
            typed(uid, keep);
            const row = view.itemAtIndex(rowOf(uid));
            if (row && row.item)
                row.item.resync();
        }
        const nu = insertTask(i + 1, i, moved);
        wanted = { uid: nu, pos: 0 };
        sync();
    }
    // Backspace in an empty task: it goes, the keyboard to the row above
    function removeTask(uid) {
        const i = editor.indexOfUid(uid);
        if (i < 0)
            return;
        const m = editor.model, b = m.get(i);
        const r = rowOf(uid);
        let above = -1;
        for (let k = r - 1; k >= 0; k--) {
            const t = rows.get(k).type;
            if (t === "task" || t === "section") {
                above = rows.get(k).uid;
                break;
            }
        }
        if (b.blanks > 0 && i > 0 && isList(i - 1))
            m.setProperty(i - 1, "blanks", b.blanks);
        m.remove(i);
        editor.changed("struct", Math.max(0, i - 1));
        wanted = above >= 0 ? { uid: above, pos: -1 } : null;
        sync();
    }
    // The blocks under the one at `i` (its subtasks and their notes): how many follow it
    function subtree(i) {
        const m = editor.model, d = m.get(i).depth;
        let n = 0;
        for (let k = i + 1; k < m.count && isList(k) && m.get(k).depth > d; k++)
            n++;
        return n;
    }
    // Tab / Shift+Tab: a level deeper or higher, never deeper than one under the task above; its subtasks follow
    function indent(uid, delta) {
        const i = editor.indexOfUid(uid);
        if (i < 0 || !isList(i))
            return;
        const m = editor.model, b = m.get(i);
        const max = isList(i - 1) ? m.get(i - 1).depth + 1 : 0;
        const depth = Math.max(0, Math.min(b.depth + delta, max));
        if (depth === b.depth)
            return;
        let ws = "\t".repeat(depth);
        for (let j = i - 1; j >= 0 && isList(j); j--)
            if (m.get(j).depth === depth) {
                ws = m.get(j).indent;
                break;
            }
        const n = subtree(i), shift = depth - b.depth, old = b.indent;
        for (let k = i + 1; k <= i + n; k++) {
            const c = m.get(k);
            const d = Math.max(0, c.depth + shift);
            editor.setFields(k, { depth: d, indent: c.indent.startsWith(old) ? ws + c.indent.slice(old.length) : "\t".repeat(d) });
        }
        editor.setFields(i, { depth: depth, indent: ws });
        editor.changed("struct", i);
        sync();
    }
    // The end of the section `sec` (the index of its next heading, or the end of the note)
    function sectionEnd(sec) {
        const m = editor.model;
        let k = sec === "top" ? 0 : editor.indexOfUid(+sec) + 1;
        if (k === 0 && m.count > 0 && m.get(0).kind === "front")
            k = 1;
        while (k < m.count && m.get(k).kind !== "heading")
            k++;
        return k;
    }
    function addTask(sec) {
        const end = sectionEnd(sec);
        // Like the last task of the section, at its depth only if it is the first level
        let like = -1;
        for (let k = end - 1; k >= 0 && editor.model.get(k).kind !== "heading"; k--)
            if (isList(k) && editor.model.get(k).depth === 0) {
                like = k;
                break;
            }
        const nu = insertTask(end, like, "");
        wanted = { uid: nu, pos: 0 };
        sync();
    }
    // Return in a section title: a first task under it
    function addFirst(uid) {
        const i = editor.indexOfUid(uid);
        if (i < 0)
            return;
        const f = Object.assign({}, folded);
        delete f[String(uid)];
        folded = f;
        const nu = insertTask(i + 1, i + 1 < editor.model.count && isList(i + 1) ? i + 1 : -1, "");
        wanted = { uid: nu, pos: 0 };
        sync();
    }
    function addSection() {
        const m = editor.model;
        const nb = editor.blank("heading");
        nb.level = 2;
        const at = m.count;
        if (at > 0 && m.get(at - 1).kind !== "front") {
            nb.blanks = Math.max(0, m.get(at - 1).blanks);
            m.setProperty(at - 1, "blanks", Math.max(1, m.get(at - 1).blanks));
        }
        m.insert(at, nb);
        editor.changed("struct", at);
        wanted = { uid: nb.uid, pos: 0 };
        sync();
    }
    // Backspace in an empty section title: the heading goes, its tasks join the section above
    function removeSection(uid) {
        const i = editor.indexOfUid(uid);
        if (i < 0)
            return;
        const m = editor.model;
        if (i > 0 && m.get(i).blanks >= 0 && i === m.count - 1)
            m.setProperty(i - 1, "blanks", m.get(i).blanks);
        m.remove(i);
        editor.changed("struct", Math.max(0, i - 1));
        const r = rowOf(uid);
        let above = -1;
        for (let k = r - 1; k >= 0; k--)
            if (rows.get(k).type === "task" || rows.get(k).type === "section") {
                above = rows.get(k).uid;
                break;
            }
        wanted = above >= 0 ? { uid: above, pos: -1 } : null;
        sync();
    }
    function deleteTask(uid) {
        const i = editor.indexOfUid(uid);
        if (i < 0)
            return;
        const m = editor.model;
        if (m.get(i).blanks > 0 && i > 0 && isList(i - 1))
            m.setProperty(i - 1, "blanks", m.get(i).blanks);
        m.remove(i);
        editor.changed("struct", Math.max(0, i - 1));
        sync();
    }
    function fold(sec) {
        const f = Object.assign({}, folded);
        if (f[sec])
            delete f[sec];
        else
            f[sec] = true;
        folded = f;
        sync();
    }
    function toggleDone(sec) {
        const s = Object.assign({}, shownDone);
        if (s[sec])
            delete s[sec];
        else
            s[sec] = true;
        shownDone = s;
        sync();
    }
    function undo(redo) {
        const uid = focusedUid();
        if (redo)
            editor.redo();
        else
            editor.undo();
        // The editor would give the keyboard to its hidden block: back to the row
        editor.pendingFocus = null;
        Qt.callLater(() => { todo.sync(); if (!todo.focusUid(uid, -1)) todo.focusFirst(); });
    }
    // A task dragged by its handle, dropped before the row `r` (or after it): its subtasks go with it
    function moveTask(uid, r, after) {
        const m = editor.model;
        const s = editor.indexOfUid(uid);
        if (s < 0 || r < 0 || r >= rows.count)
            return;
        const n = 1 + subtree(s);
        const e = rows.get(r);
        let dest, depth = 0;
        if (e.type === "task" || e.type === "note") {
            const t = editor.indexOfUid(e.uid);
            dest = after ? t + 1 + (e.type === "task" ? subtree(t) : 0) : t;
            depth = e.type === "task" ? m.get(t).depth : 0;
            // Below a task: a sibling of it
        } else if (e.type === "section") {
            const h = editor.indexOfUid(e.uid);
            dest = after ? h + 1 : h;
        } else if (e.type === "add" || e.type === "done") {
            dest = sectionEnd(e.sec);
        } else {
            dest = m.count;
        }
        if (dest >= s && dest <= s + n)
            return;
        if (m.count > 0 && m.get(0).kind === "front")
            dest = Math.max(1, dest);
        // The depth: never deeper than one under the task above where it lands
        const above = dest - 1;
        const max = above >= 0 && isList(above) && !(above >= s && above < s + n) ? m.get(above).depth + 1 : 0;
        depth = Math.min(depth, max);
        const from = s > 0 ? s - 1 : -1;
        const to = dest > s ? dest - n : dest;
        m.move(s, to, n);
        const shift = depth - m.get(to).depth;
        if (shift !== 0)
            for (let k = to; k < to + n; k++) {
                const d = Math.max(0, m.get(k).depth + shift);
                editor.setFields(k, { depth: d, indent: "\t".repeat(d) });
            }
        // The empty lines around it are chosen again: a list stays tight, a blank line before a heading
        const fix = k => { if (k >= 0 && k < m.count && m.get(k).kind === "todo") m.setProperty(k, "blanks", -1); };
        fix(to + n - 1);
        fix(to - 1);
        if (from >= 0)
            fix(from < to ? from : from + n);
        if (to + n >= m.count && m.get(m.count - 1).blanks < 0)
            m.setProperty(m.count - 1, "blanks", 0);
        editor.changed("struct", to);
        wanted = { uid: uid, pos: -1 };
        sync();
    }

    // ---- The view -----------------------------------------------------------------------------------------------
    readonly property int rowHeight: 32
    readonly property int depthStep: 24
    readonly property var priorityMarks: ({ highest: "!!!!", high: "!!!", medium: "!!", low: "↓", lowest: "↓↓" })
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

    // Drag of a task: the row under the pointer and the side, shown as a line
    property int dropRow: -1
    property bool dropAfter: false
    property int dragged: -1
    function dragTo(y) {
        const r = view.indexAt(FiliTheme.space4, y + view.contentY);
        if (r < 0) {
            dropRow = rows.count - 1;
            dropAfter = false;
            return;
        }
        const it = view.itemAtIndex(r);
        dropRow = r;
        dropAfter = it ? (y + view.contentY - it.y) > it.height / 2 : false;
    }

    Rectangle {
        anchors.fill: parent
        color: FiliTheme.background
    }
    ListView {
        id: view
        anchors.fill: parent
        clip: true
        model: rows
        boundsBehavior: Flickable.StopAtBounds
        topMargin: FiliTheme.space5
        bottomMargin: FiliTheme.space5
        KineticScroll {}
        header: Item {
            width: view.width
            height: titleText.implicitHeight + FiliTheme.space3
            Text {
                id: titleText
                anchors { left: parent.left; leftMargin: FiliTheme.space6; right: countText.left; rightMargin: FiliTheme.space3 }
                text: todo.title
                elide: Text.ElideRight
                textFormat: Text.PlainText
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.sizeTitle + 6
                font.weight: Font.Bold
                color: FiliTheme.accentColor
                Accessible.role: Accessible.Heading
            }
            Text {
                id: countText
                anchors { right: parent.right; rightMargin: FiliTheme.space6; baseline: titleText.baseline }
                text: todo.openCount
                textFormat: Text.PlainText
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.sizeTitle + 6
                font.weight: Font.Bold
                color: FiliTheme.accentColor
                Accessible.name: Fili.tr("%1 open").replace("%1", todo.openCount)
            }
        }
        delegate: Loader {
            id: slot
            required property int index
            required property string key
            required property string type
            required property int uid
            required property string text
            required property string full
            required property bool checked
            required property int depth
            required property string due
            required property string dueGroup
            required property string priority
            required property string recurrence
            required property int count
            required property bool open
            required property string sec
            required property int level
            width: view.width
            sourceComponent: type === "task" ? taskRow : type === "section" ? sectionRow : type === "note" ? noteRow
                           : type === "done" ? doneRow : addRow
            Rectangle {
                visible: todo.dropRow === slot.index && todo.dragged >= 0
                anchors { left: parent.left; leftMargin: FiliTheme.space6; right: parent.right; rightMargin: FiliTheme.space6 }
                y: todo.dropAfter ? parent.height - 1 : -1
                height: 2
                radius: 1
                color: FiliTheme.accentColor
                z: 2
            }

            Component {
                id: taskRow
                Item {
                    id: row
                    width: slot.width
                    height: todo.rowHeight
                    readonly property bool typing: input.activeFocus
                    // The text this row wrote last: its echo from the model does not move the cursor
                    property string wrote: ""
                    function focusText(pos) {
                        input.forceActiveFocus();
                        input.cursorPosition = pos < 0 ? input.length : Math.min(pos, input.length);
                    }
                    function resync() {
                        if (input.text !== slot.text)
                            input.text = slot.text;
                    }
                    Connections {
                        target: slot
                        function onFullChanged() {
                            if (slot.full !== row.wrote)
                                row.resync();
                        }
                    }
                    HoverHandler { id: hover }
                    Rectangle {
                        anchors { fill: parent; leftMargin: FiliTheme.space3; rightMargin: FiliTheme.space3 }
                        radius: FiliTheme.radiusControl
                        color: row.typing ? FiliTheme.hoverFill : "transparent"
                    }
                    // The handle to drag it, on hover
                    FiliIcon {
                        id: grip
                        anchors { right: box.left; rightMargin: FiliTheme.space1; verticalCenter: parent.verticalCenter }
                        name: "menu"
                        size: 12
                        color: FiliTheme.muted
                        opacity: hover.hovered || todo.dragged === slot.uid ? 1 : 0
                        MouseArea {
                            anchors { fill: parent; margins: -FiliTheme.space1 }
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            preventStealing: true
                            onPressed: todo.dragged = slot.uid
                            onPositionChanged: mouse => todo.dragTo(mapToItem(view, mouse.x, mouse.y).y)
                            onReleased: {
                                const r = todo.dropRow, after = todo.dropAfter, uid = slot.uid;
                                todo.dragged = -1;
                                todo.dropRow = -1;
                                if (r >= 0 && r !== slot.index)
                                    todo.moveTask(uid, r, after);
                            }
                            onCanceled: { todo.dragged = -1; todo.dropRow = -1; }
                        }
                    }
                    FiliCheckBox {
                        id: box
                        anchors { left: parent.left; leftMargin: FiliTheme.space6 + slot.depth * todo.depthStep; verticalCenter: parent.verticalCenter }
                        width: 16
                        label: ""
                        checked: slot.checked
                        activeFocusOnTab: false
                        Accessible.name: slot.text
                        onToggled: todo.setChecked(slot.uid, !slot.checked)
                    }
                    TextInput {
                        id: input
                        anchors { left: box.right; leftMargin: FiliTheme.space2; right: chips.left; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                        text: slot.text
                        clip: true
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.size
                        color: slot.checked ? FiliTheme.textSecondary : FiliTheme.text
                        selectionColor: FiliTheme.selectionText
                        selectedTextColor: FiliTheme.text
                        selectByMouse: true
                        activeFocusOnTab: true
                        Accessible.role: Accessible.EditableText
                        Accessible.name: slot.text !== "" ? slot.text : Fili.tr("New Task")
                        onTextEdited: row.wrote = todo.typed(slot.uid, text)
                        onEditingFinished: row.resync()
                        Text {
                            visible: input.text === ""
                            text: Fili.tr("New Task")
                            font: input.font
                            color: FiliTheme.muted
                        }
                        Keys.onPressed: e => {
                            const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier;
                            if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && ctrl) {
                                todo.setChecked(slot.uid, !slot.checked);
                            } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                                todo.splitAt(slot.uid, input.text, input.cursorPosition);
                            } else if (e.key === Qt.Key_Backspace && input.text === "") {
                                todo.removeTask(slot.uid);
                            } else if (e.key === Qt.Key_Tab) {
                                todo.indent(slot.uid, 1);
                            } else if (e.key === Qt.Key_Backtab) {
                                todo.indent(slot.uid, -1);
                            } else if (e.key === Qt.Key_Up && !ctrl) {
                                todo.step(slot.uid, -1, input.cursorPosition);
                            } else if (e.key === Qt.Key_Down && !ctrl) {
                                todo.step(slot.uid, 1, input.cursorPosition);
                            } else if (ctrl && e.key === Qt.Key_Z) {
                                todo.undo(shift);
                            } else if (ctrl && e.key === Qt.Key_Y) {
                                todo.undo(true);
                            } else if (e.key === Qt.Key_Escape) {
                                todo.forceActiveFocus();
                            } else {
                                return;
                            }
                            e.accepted = true;
                        }
                    }
                    Row {
                        id: chips
                        anchors { right: more.left; rightMargin: FiliTheme.space1; verticalCenter: parent.verticalCenter }
                        spacing: FiliTheme.space2
                        Text {
                            visible: slot.priority !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: todo.priorityMarks[slot.priority] || ""
                            textFormat: Text.PlainText
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.sizeSmall
                            font.weight: FiliTheme.weightAccent
                            color: slot.priority === "highest" || slot.priority === "high" ? FiliTheme.danger : FiliTheme.textSecondary
                        }
                        FiliIcon {
                            visible: slot.recurrence !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            name: "refresh"
                            size: 12
                            color: FiliTheme.textSecondary
                        }
                        Item {
                            visible: slot.due !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            width: dueText.implicitWidth + 12 + FiliTheme.space1
                            height: todo.rowHeight
                            FiliIcon {
                                id: dueIcon
                                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                name: "calendar"
                                size: 12
                                color: dueText.color
                            }
                            Text {
                                id: dueText
                                anchors { left: dueIcon.right; leftMargin: FiliTheme.space1; verticalCenter: parent.verticalCenter }
                                text: todo.dayLabel(slot.due)
                                textFormat: Text.PlainText
                                font.family: FiliTheme.font
                                font.pixelSize: FiliTheme.sizeSmall
                                color: slot.checked ? FiliTheme.muted : slot.dueGroup === "overdue" ? FiliTheme.danger : slot.dueGroup === "today" ? FiliTheme.accentColor : FiliTheme.textSecondary
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => todo.dueAsked(todo.editor.indexOfUid(slot.uid), mapToItem(null, 0, height))
                            }
                        }
                    }
                    FiliIconButton {
                        id: more
                        anchors { right: parent.right; rightMargin: FiliTheme.space5; verticalCenter: parent.verticalCenter }
                        name: "more"
                        iconSize: 14
                        tip: Fili.tr("Task Options")
                        opacity: hover.hovered || row.typing ? 1 : 0
                        onClicked: todo.menuAsked(todo.editor.indexOfUid(slot.uid), mapToItem(null, 0, height))
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: (point) => todo.menuAsked(todo.editor.indexOfUid(slot.uid), row.mapToItem(null, point.position.x, point.position.y))
                    }
                }
            }
            Component {
                id: sectionRow
                Item {
                    id: srow
                    width: slot.width
                    height: todo.rowHeight + (slot.index > 0 ? FiliTheme.space4 : 0)
                    readonly property bool typing: heading.activeFocus
                    function focusText(pos) {
                        heading.forceActiveFocus();
                        heading.cursorPosition = pos < 0 ? heading.length : Math.min(pos, heading.length);
                    }
                    function resync() {
                        if (heading.text !== slot.text)
                            heading.text = slot.text;
                    }
                    Connections {
                        target: slot
                        function onTextChanged() {
                            if (!heading.activeFocus)
                                srow.resync();
                        }
                    }
                    TextInput {
                        id: heading
                        anchors { left: parent.left; leftMargin: FiliTheme.space6; right: secCount.left; rightMargin: FiliTheme.space2; bottom: parent.bottom; bottomMargin: FiliTheme.space2 }
                        text: slot.text
                        clip: true
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.sizeTitle
                        font.weight: Font.Bold
                        color: FiliTheme.accentColor
                        selectionColor: FiliTheme.selectionText
                        selectedTextColor: FiliTheme.text
                        selectByMouse: true
                        Accessible.role: Accessible.Heading
                        Accessible.name: slot.text !== "" ? slot.text : Fili.tr("New Section")
                        onTextEdited: todo.typedHeading(slot.uid, text)
                        onEditingFinished: srow.resync()
                        Text {
                            visible: heading.text === ""
                            text: Fili.tr("New Section")
                            font: heading.font
                            color: FiliTheme.muted
                        }
                        Keys.onPressed: e => {
                            const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier;
                            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)
                                todo.addFirst(slot.uid);
                            else if (e.key === Qt.Key_Backspace && heading.text === "")
                                todo.removeSection(slot.uid);
                            else if (e.key === Qt.Key_Up && !ctrl)
                                todo.step(slot.uid, -1, heading.cursorPosition);
                            else if (e.key === Qt.Key_Down && !ctrl)
                                todo.step(slot.uid, 1, heading.cursorPosition);
                            else if (ctrl && e.key === Qt.Key_Z)
                                todo.undo(shift);
                            else if (ctrl && e.key === Qt.Key_Y)
                                todo.undo(true);
                            else if (e.key === Qt.Key_Escape)
                                todo.forceActiveFocus();
                            else
                                return;
                            e.accepted = true;
                        }
                    }
                    Text {
                        id: secCount
                        visible: !slot.open && slot.count > 0
                        anchors { right: chevron.left; rightMargin: FiliTheme.space2; verticalCenter: heading.verticalCenter }
                        text: slot.count
                        textFormat: Text.PlainText
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.sizeSmall
                        color: FiliTheme.muted
                    }
                    FiliIconButton {
                        id: chevron
                        anchors { right: parent.right; rightMargin: FiliTheme.space5; verticalCenter: heading.verticalCenter }
                        name: slot.open ? "chevron-down" : "chevron-right"
                        iconSize: 14
                        tip: slot.open ? Fili.tr("Collapse Section") : Fili.tr("Expand Section")
                        onClicked: todo.fold(slot.sec)
                    }
                    Rectangle {
                        anchors { left: parent.left; leftMargin: FiliTheme.space6; right: parent.right; rightMargin: FiliTheme.space6; bottom: parent.bottom }
                        height: 1
                        color: FiliTheme.divider
                    }
                }
            }
            Component {
                id: noteRow
                Item {
                    width: slot.width
                    height: 26
                    Text {
                        anchors { left: parent.left; leftMargin: FiliTheme.space6 + slot.depth * todo.depthStep; right: parent.right; rightMargin: FiliTheme.space6; verticalCenter: parent.verticalCenter }
                        text: slot.text
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        textFormat: Text.PlainText
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.sizeSmall
                        color: FiliTheme.textSecondary
                    }
                }
            }
            Component {
                id: addRow
                Item {
                    width: slot.width
                    height: 28
                    readonly property bool sectionAdd: slot.type === "newsection"
                    HoverHandler { id: addHover; cursorShape: Qt.PointingHandCursor }
                    FiliIcon {
                        id: plus
                        anchors { left: parent.left; leftMargin: FiliTheme.space6; verticalCenter: parent.verticalCenter }
                        name: "plus"
                        size: 14
                        color: addHover.hovered ? FiliTheme.accentColor : FiliTheme.muted
                    }
                    Text {
                        anchors { left: plus.right; leftMargin: FiliTheme.space2; right: parent.right; rightMargin: FiliTheme.space6; verticalCenter: parent.verticalCenter }
                        text: parent.sectionAdd ? Fili.tr("New Section") : Fili.tr("New Task")
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.size
                        color: addHover.hovered ? FiliTheme.accentColor : FiliTheme.muted
                    }
                    TapHandler { onTapped: parent.sectionAdd ? todo.addSection() : todo.addTask(slot.sec) }
                    Accessible.role: Accessible.Button
                    Accessible.name: sectionAdd ? Fili.tr("New Section") : Fili.tr("New Task")
                }
            }
            Component {
                id: doneRow
                Item {
                    width: slot.width
                    height: 28
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    Text {
                        id: doneText
                        anchors { left: parent.left; leftMargin: FiliTheme.space6; verticalCenter: parent.verticalCenter }
                        text: (slot.count === 1 ? Fili.tr("1 done") : Fili.tr("%1 done").replace("%1", slot.count)) + "  ·  " + (slot.open ? Fili.tr("Hide") : Fili.tr("Show"))
                        textFormat: Text.PlainText
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.sizeSmall
                        color: FiliTheme.textSecondary
                    }
                    FiliIcon {
                        anchors { left: doneText.right; leftMargin: FiliTheme.space1; verticalCenter: parent.verticalCenter }
                        name: slot.open ? "chevron-down" : "chevron-right"
                        size: 12
                        color: FiliTheme.muted
                    }
                    TapHandler { onTapped: todo.toggleDone(slot.sec) }
                    Accessible.role: Accessible.Button
                    Accessible.name: doneText.text
                }
            }
        }
    }
    FiliScrollBar { flick: view; anchors { top: view.top; bottom: view.bottom; right: view.right } }
}
