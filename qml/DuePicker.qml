// The due date of a task (📅 of the Tasks plugin of Obsidian), chosen on the calendar of the kit. It writes into the
// editor that holds the block, as typing would: one undo step, saved by the editor. A block that is not a task yet
// becomes one. Cleared in the card, the date is taken out.
import QtQuick
import Fili.Carnet
import Fili.UI

FiliDatePicker {
    id: due
    // The editor and the uid of the block the card is for
    property var editor: null
    property var uid: null
    // The text the block starts with when it is empty (a task made from the "/" menu): the cursor goes before the date
    property bool fresh: false

    // Opens the card for block `i` of `editor`, at `point` of the window (or under the block)
    function ask(editor_, i, point) {
        if (!editor_ || i < 0 || i >= editor_.model.count)
            return false;
        const b = editor_.model.get(i);
        editor = editor_;
        uid = b.uid;
        fresh = b.text.trim() === "";
        let p = point;
        if (!p) {
            const it = editor_.view.itemAtIndex(i);
            p = it ? it.foot ? it.foot(null) : it.mapToItem(null, editor_.columnX || 0, it.height) : Qt.point(width / 2 - cardWidth / 2, 80);
        }
        const at = mapFromItem(null, p.x, p.y);
        open(at.x, at.y, b.kind === "todo" ? JSON.parse(Fili.taskFields(b.text)).due : "");
        return true;
    }
    // A click on a day of a block: true when that day is the due date of the task under `point` (window coordinates),
    // whose card then opens
    function clicked(editor_, day, point) {
        const v = editor_.view;
        const p = v.mapFromItem(null, point.x, point.y);
        const i = (editor_.columns || v).indexAt(p.x + v.contentX, p.y + v.contentY);
        if (i < 0)
            return false;
        const b = editor_.model.get(i);
        if (b.kind !== "todo" || JSON.parse(Fili.taskFields(b.text)).due !== day)
            return false;
        return ask(editor_, i, point);
    }

    onPicked: value => {
        if (!editor)
            return;
        const i = editor.indexOfUid(uid);
        if (i < 0)
            return;
        const b = editor.model.get(i);
        const day = value.slice(0, 10);
        const fields = { text: Fili.taskWithDate(b.text, "due", day) };
        if (fresh && day !== "")
            fields.text = " " + fields.text.trim();
        if (b.kind !== "todo") {
            fields.kind = "todo";
            fields.checked = false;
            if (["bullet", "number"].indexOf(b.kind) < 0) {
                Object.assign(fields, { marker: "-", indent: "", depth: 0 });
            } else {
                fields.marker = b.kind === "number" ? "-" : b.marker;
            }
        }
        editor.setFields(i, fields);
        editor.changed("struct", i);
        // The list view (TodoList.qml) keeps its editor hidden and its own rows
        if (editor.visible)
            editor.focusBlock(i, fresh ? 0 : fields.text.length);
    }
}
