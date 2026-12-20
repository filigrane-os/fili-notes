import QtQuick
import Fili.Carnet

// The done date of the tasks of an editor, as the Tasks plugin of Obsidian writes it: a task ticked gets "✅ YYYY-MM-DD"
// at the end of its text (unless it has one), a task unticked loses it. It follows the `checked` of the blocks: a tick
// from the box, a key, the Tasks view or `ctl toggle-task` all go through the editor. The date goes into the same undo
// step as the tick. A note opened, a block made or an undo only teaches it what is ticked.
QtObject {
    id: stamp
    required property var editor
    // uid -> checked, as last seen
    property var known: ({})
    property var waiting: []

    function learn() {
        const k = {};
        const m = editor.model;
        for (let i = 0; i < m.count; i++) {
            const b = m.get(i);
            if (b.kind === "todo")
                k[b.uid] = b.checked;
        }
        known = k;
    }
    function seen(row) {
        const m = editor.model;
        if (row < 0 || row >= m.count)
            return;
        const b = m.get(row);
        if (b.kind !== "todo")
            return;
        const before = known[b.uid];
        known[b.uid] = b.checked;
        if (before !== undefined && before !== b.checked) {
            waiting.push(b.uid);
            Qt.callLater(stamp.apply);
        }
    }
    function apply() {
        const uids = waiting;
        waiting = [];
        let any = false;
        for (const uid of uids) {
            const i = editor.indexOfUid(uid);
            if (i < 0)
                continue;
            const b = editor.model.get(i);
            if (b.kind !== "todo")
                continue;
            const has = JSON.parse(Fili.taskFields(b.text)).doneDate !== "";
            if (b.checked === has)
                continue;
            editor.setFields(i, { text: Fili.taskWithDate(b.text, "done", b.checked ? Fili.today() : "") });
            any = true;
        }
        if (any) {
            // The step the tick pushed now holds the date too
            editor.stable = editor.snapshot();
            editor.touched();
        }
    }

    property Connections watch: Connections {
        target: stamp.editor.model
        function onDataChanged(from, to) {
            for (let r = from.row; r <= to.row; r++)
                stamp.seen(r);
        }
        function onRowsInserted() { Qt.callLater(stamp.learn); }
        function onModelReset() { Qt.callLater(stamp.learn); }
    }
    Component.onCompleted: learn()
}
