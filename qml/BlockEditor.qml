// The block editor: a note as a list of blocks (doc.rs reads and writes the Markdown, BlockRow.qml shows one block).
// It owns every change, so that undo and redo cover the whole note: typing (grouped while it goes on in one block),
// splitting with Enter, merging with Backspace, Markdown shortcuts ("# ", "- ", "1. ", "[] ", "> ", "```", "---"), the "/"
// menu, indenting lists, moving blocks by their handle, block selection (a drag across blocks, Esc, Shift+Up/Down at
// the edge of a block) with copy, cut, delete, paste of Markdown. The note is saved shortly after each change.
// Meant to move into the Fili.UI kit (FiliBlockEditor) once proven, for Facteur and the others.
import QtQuick
import Fili.Carnet
import Fili.UI

FocusScope {
    id: ed
    property string path
    readonly property string name: path.split("/").pop().replace(/\.md$/, "")
    property string error: ""
    property bool pending: false
    // The blocks are those of the file at `path`: nothing is written otherwise
    property bool loaded: false
    // Date and size of the file as last read or written here
    property string stamp: ""
    // The name of the note above its blocks, edited to rename it
    property bool showTitle: true
    // Names offered after "[[", and the notes that link to this one: [{path, title, folder}]
    property var titles: []
    property var backlinks: []
    signal renameRequested(string name)
    signal openLink(string target)
    signal openNote(string path)
    signal saved()
    // The file changed outside while edits were waiting: they were kept in `copy`
    signal conflicted(string copy)
    property var meta: ({ lead: "", no_final_newline: false })
    property int uidSeq: 0

    // Block selection, from block selA to block selB (either order); -1 when there is none
    property int selA: -1
    property int selB: -1
    readonly property int selFrom: Math.min(selA, selB)
    readonly property int selTo: Math.max(selA, selB)
    readonly property bool blockMode: selA >= 0
    // The block last edited
    property int current: -1
    // Blocks being dragged by their handle, and where they would land
    property int dropAt: -1
    property bool dragging: false

    readonly property int bodySize: FiliTheme.size + 2
    // A readable column in the middle, with room for the handles on its left
    readonly property int columnWidth: Math.min(list.width - 2 * 64, 760)
    readonly property int columnX: Math.round((list.width - columnWidth) / 2)

    readonly property var fields: ["kind", "text", "level", "indent", "depth", "marker", "number", "checked", "lang", "fence", "title", "fold", "blanks", "raw", "dirty"]
    readonly property var listKinds: ["bullet", "number", "todo"]
    readonly property var sourceKinds: ["code", "table", "front"]

    ListModel { id: blocks }
    // For the tests (tests/editor.qml)
    readonly property alias model: blocks
    readonly property alias view: list

    // ---- Blocks ------------------------------------------------------------------------------------------
    function blank(kind) {
        return { kind: kind, text: "", level: 1, indent: "", depth: 0, marker: "-", number: 1, checked: false, lang: "", fence: "", title: "", fold: "", blanks: -1, raw: "", dirty: true, uid: ++uidSeq };
    }
    function normalize(b) {
        const o = blank(b.kind || "para");
        for (const k of fields)
            if (b[k] !== undefined && b[k] !== null)
                o[k] = b[k];
        return o;
    }
    function rows(from, to) {
        const out = [];
        for (let i = from; i < to; i++) {
            const g = blocks.get(i), o = {};
            for (const k of fields)
                o[k] = g[k];
            o.uid = g.uid;
            out.push(o);
        }
        return out;
    }
    function docJson(list, whole) {
        return JSON.stringify({ lead: whole ? meta.lead : "", no_final_newline: whole ? meta.no_final_newline : false, blocks: list });
    }
    function setFields(i, o) {
        for (const k in o)
            blocks.setProperty(i, k, o[k]);
        blocks.setProperty(i, "dirty", true);
    }
    function isList(i) {
        return i >= 0 && i < blocks.count && listKinds.indexOf(blocks.get(i).kind) >= 0;
    }
    // Number shown for a numbered item: the first of its run keeps its own, the next ones count on
    function displayNumber(i, own, depth) {
        let first = i, n = 0;
        for (let j = i - 1; j >= 0 && isList(j); j--) {
            const b = blocks.get(j);
            if (b.depth < depth)
                break;
            if (b.depth > depth)
                continue;
            if (b.kind !== "number")
                break;
            first = j;
            n++;
        }
        return n === 0 ? own : blocks.get(first).number + n;
    }

    // ---- File --------------------------------------------------------------------------------------------
    function load() {
        slash.visible = false;
        linkMenu.visible = false;
        atMenu.visible = false;
        clearSelection();
        current = -1;
        loaded = false;
        error = "";
        if (path === "") {
            blocks.clear();
            return;
        }
        stamp = Note.stamp(path);
        const d = JSON.parse(Note.load(path));
        if (d.error) {
            blocks.clear();
            error = d.error;
            return;
        }
        meta = { lead: d.lead, no_final_newline: d.no_final_newline };
        blocks.clear();
        for (const b of d.blocks)
            blocks.append(normalize(b));
        if (blocks.count === 0)
            blocks.append(blank("para"));
        loaded = true;
        stable = state();
    }
    Component.onCompleted: load()
    // The file changed under the editor (the Markdown source view): read again, the change is one undo step
    function reload() {
        const before = stable;
        load();
        if (before && loaded) {
            undoStack.push(before);
            redoStack = [];
        }
    }
    // Another note: what waits is written first; false when it could not be, and the note stays
    function open(file) {
        saveNow();
        if (pending)
            return false;
        discard();
        path = file;
        load();
        Qt.callLater(list.positionViewAtBeginning);
        return true;
    }
    // Leaves the note without writing (it goes to the trash)
    function discard() {
        saveTimer.stop();
        pending = false;
        loaded = false;
        undoStack = [];
        redoStack = [];
        lastKind = "";
        stable = null;
        path = "";
        blocks.clear();
    }
    // The file was renamed: same blocks, same history
    function moved(file) {
        path = file;
        stamp = Note.stamp(file);
    }
    // Called when the window comes back: another program may have changed the file
    function checkDisk() {
        if (loaded && !pending && Note.stamp(path) !== stamp) {
            if (Note.stamp(path) === "")
                discard();
            else
                reload();
        }
    }
    function focusTitle() {
        list.positionViewAtBeginning();
        if (list.headerItem)
            list.headerItem.edit();
    }

    Timer {
        id: saveTimer
        interval: 600
        onTriggered: ed.saveNow()
    }
    function saveNow() {
        if (!pending || !loaded)
            return;
        const now = Note.stamp(path);
        // Changed by another program since it was read: theirs stays, ours goes to a copy beside it
        if (now !== "" && now !== stamp) {
            const copy = Note.conflictPath(path);
            error = Note.save(copy, docJson(rows(0, blocks.count), true));
            if (error !== "")
                return;
            pending = false;
            reload();
            conflicted(copy);
            return;
        }
        error = Note.save(path, docJson(rows(0, blocks.count), true));
        pending = error !== "";
        if (!pending) {
            stamp = Note.stamp(path);
            saved();
        }
    }

    // ---- Undo --------------------------------------------------------------------------------------------
    // The state after the last change; a change pushes it on the undo stack first, unless it carries on the typing
    // of the same block (one undo step per burst of typing)
    property var stable: null
    property var undoStack: []
    property var redoStack: []
    property string lastKind: ""
    property int lastIndex: -1
    property double lastTime: 0

    function state() {
        const it = list.itemAtIndex(current);
        return { rows: rows(0, blocks.count), focus: current, pos: it ? it.cursor() : 0 };
    }
    function changed(kind, i) {
        const now = Date.now();
        if (!(kind === "type" && lastKind === "type" && lastIndex === i && now - lastTime < 1500)) {
            undoStack.push(stable);
            if (undoStack.length > 500)
                undoStack.shift();
            redoStack = [];
        }
        lastKind = kind;
        lastIndex = i;
        lastTime = now;
        stable = state();
        pending = true;
        saveTimer.restart();
    }
    function restore(s) {
        slash.visible = false;
        blocks.clear();
        for (const r of s.rows)
            blocks.append(Object.assign({}, r));
        clearSelection();
        stable = s;
        lastKind = "";
        pending = true;
        saveTimer.restart();
        focusBlock(Math.max(0, Math.min(s.focus, blocks.count - 1)), s.pos);
    }
    function undo() {
        if (undoStack.length === 0)
            return;
        redoStack.push(state());
        restore(undoStack.pop());
    }
    function redo() {
        if (redoStack.length === 0)
            return;
        undoStack.push(state());
        restore(redoStack.pop());
    }

    // ---- Focus -------------------------------------------------------------------------------------------
    property var pendingFocus: null
    function focusBlock(i, pos) {
        pendingFocus = { i: i, pos: pos, x: -1 };
        list.positionViewAtIndex(i, ListView.Contain);
        Qt.callLater(applyFocus);
    }
    function focusBlockAtX(i, x, last) {
        pendingFocus = { i: i, pos: 0, x: x, last: last };
        list.positionViewAtIndex(i, ListView.Contain);
        Qt.callLater(applyFocus);
    }
    function applyFocus() {
        if (!pendingFocus)
            return;
        const f = pendingFocus, it = list.itemAtIndex(f.i);
        if (!it)
            return;
        pendingFocus = null;
        if (f.x >= 0)
            it.focusAtX(f.x, f.last);
        else
            it.focusAt(f.pos);
    }
    function ensureVisible(item, rect) {
        const top = item.y + rect.y - list.contentY, bottom = top + rect.height;
        if (top < 0)
            list.contentY += top - 12;
        else if (bottom > list.height)
            list.contentY += bottom - list.height + 12;
    }

    // ---- Changes -----------------------------------------------------------------------------------------
    function typed(i, text, edit) {
        blocks.setProperty(i, "text", text);
        blocks.setProperty(i, "dirty", true);
        if (!shortcut(i, text))
            changed("type", i);
        updateSlash(i, text);
        updateLink(i, text, edit);
        updateAt(i, text, edit);
    }
    function setTitle(i, text) {
        setFields(i, { title: text });
        changed("type", -1 - i);
    }
    function setChecked(i, on) {
        setFields(i, { checked: on });
        changed("struct", i);
    }
    function convert(i, spec, pos) {
        setFields(i, spec);
        changed("struct", i);
        focusBlock(i, pos === undefined ? 0 : pos);
        return true;
    }
    // Markdown typed at the start of a paragraph turns it into another kind of block
    function shortcut(i, text) {
        const b = blocks.get(i);
        let m;
        if (b.kind === "bullet" && (m = text.match(/^\[( |x|X)?\] /)))
            return convert(i, { kind: "todo", checked: m[1] === "x" || m[1] === "X", text: text.slice(m[0].length) });
        if (b.kind !== "para")
            return false;
        if ((m = text.match(/^(#{1,6}) /)))
            return convert(i, { kind: "heading", level: m[1].length, text: text.slice(m[0].length) });
        if ((m = text.match(/^([-*+]) \[( |x|X)\] /)) || (m = text.match(/^()\[( |x|X)?\] /)))
            return convert(i, { kind: "todo", marker: m[1] || "-", checked: m[2] === "x" || m[2] === "X", text: text.slice(m[0].length), indent: "", depth: 0 });
        if ((m = text.match(/^([-*+]) /)))
            return convert(i, { kind: "bullet", marker: m[1], text: text.slice(m[0].length), indent: "", depth: 0 });
        if ((m = text.match(/^(\d{1,9})([.)]) /)))
            return convert(i, { kind: "number", number: parseInt(m[1]), marker: m[2], text: text.slice(m[0].length), indent: "", depth: 0 });
        if (text.startsWith("> "))
            return convert(i, { kind: "quote", text: text.slice(2) });
        if ((m = text.match(/^(```|~~~)(\S*)$/)) && b.text === text)
            return convert(i, { kind: "code", fence: m[1], lang: m[2], text: "" });
        if (text === "---" || text === "***" || text === "___") {
            setFields(i, { kind: "rule", text: "" });
            blocks.insert(i + 1, blank("para"));
            changed("struct", i);
            focusBlock(i + 1, 0);
            return true;
        }
        return false;
    }
    // Enter: the text after the cursor goes to a new block below, of the same kind for a list
    function split(i, edit) {
        const b = blocks.get(i);
        if (sourceKinds.indexOf(b.kind) >= 0)
            return false;
        if (edit.selectionStart !== edit.selectionEnd)
            edit.remove(edit.selectionStart, edit.selectionEnd);
        const pos = edit.cursorPosition, text = blocks.get(i).text;
        const listy = isList(i);
        if ((listy || b.kind === "quote") && text === "") {
            if (listy && b.depth > 0)
                return indent(i, -1);
            return convert(i, { kind: "para", indent: "", depth: 0 });
        }
        const nb = blank(listy ? b.kind : "para");
        if (listy) {
            nb.indent = b.indent;
            nb.depth = b.depth;
            nb.marker = b.marker;
            nb.number = b.kind === "number" ? b.number + 1 : 1;
        }
        if (pos === 0 && text !== "") {
            // At the start: an empty block above, the cursor stays with the text
            blocks.insert(i, nb);
            changed("struct", i);
            focusBlock(i + 1, 0);
            return true;
        }
        setFields(i, { text: text.slice(0, pos) });
        nb.text = text.slice(pos);
        blocks.insert(i + 1, nb);
        changed("struct", i);
        focusBlock(i + 1, 0);
        return true;
    }
    // Backspace at the start of a block: a list item, heading or quote becomes a paragraph; a paragraph joins the block above
    function mergeUp(i) {
        const b = blocks.get(i);
        if (b.kind === "front" || b.kind === "table")
            return false;
        if (b.kind !== "para") {
            if (isList(i) && b.depth > 0)
                return indent(i, -1);
            return convert(i, { kind: "para", indent: "", depth: 0 });
        }
        if (i === 0)
            return true;
        const p = blocks.get(i - 1);
        if (p.kind === "rule") {
            blocks.remove(i - 1);
            changed("struct", i - 1);
            focusBlock(i - 1, 0);
            return true;
        }
        if (sourceKinds.indexOf(p.kind) >= 0) {
            if (b.text === "")
                blocks.remove(i);
            changed("struct", i - 1);
            focusBlock(i - 1, -1);
            return true;
        }
        const len = p.text.length;
        setFields(i - 1, { text: p.text + b.text });
        blocks.remove(i);
        changed("struct", i - 1);
        focusBlock(i - 1, len);
        return true;
    }
    // Delete at the end of a block: the block below joins it
    function mergeDown(i) {
        if (i + 1 >= blocks.count || sourceKinds.indexOf(blocks.get(i).kind) >= 0)
            return false;
        const b = blocks.get(i), n = blocks.get(i + 1);
        if (n.kind === "rule") {
            blocks.remove(i + 1);
        } else if (sourceKinds.indexOf(n.kind) >= 0) {
            return true;
        } else {
            const len = b.text.length;
            setFields(i, { text: b.text + n.text });
            blocks.remove(i + 1);
            changed("struct", i);
            focusBlock(i, len);
            return true;
        }
        changed("struct", i);
        return true;
    }
    // Tab / Shift+Tab on a list item: one level deeper or higher, never deeper than one under the item above
    function indent(i, delta) {
        if (!isList(i))
            return false;
        const b = blocks.get(i);
        const max = isList(i - 1) ? blocks.get(i - 1).depth + 1 : 0;
        const depth = Math.max(0, Math.min(b.depth + delta, max));
        if (depth === b.depth)
            return true;
        // The indentation of a sibling at that depth, else one tab per level (Obsidian's default)
        let ws = "\t".repeat(depth);
        for (let j = i - 1; j >= 0 && isList(j); j--)
            if (blocks.get(j).depth === depth) {
                ws = blocks.get(j).indent;
                break;
            }
        const it = list.itemAtIndex(i), pos = it ? it.cursor() : 0;
        setFields(i, { depth: depth, indent: ws });
        changed("struct", i);
        if (!blockMode)
            focusBlock(i, pos);
        return true;
    }
    function addBelow(i) {
        const nb = blank("para");
        nb.text = "/";
        blocks.insert(i + 1, nb);
        changed("struct", i + 1);
        focusBlock(i + 1, 1);
        Qt.callLater(() => updateSlash(i + 1, "/"));
    }
    function moveBlocks(from, n, to) {
        // The properties stay first
        if (hasProperties && (from === 0 || to === 0))
            return;
        if (to >= from && to <= from + n)
            return;
        const dest = to > from ? to - n : to;
        blocks.move(from, dest, n);
        changed("struct", dest);
        selectBlocks(dest, dest + n - 1);
    }

    // ---- Clipboard ---------------------------------------------------------------------------------------
    function markdownOf(from, to) {
        return Note.markdown(docJson(rows(from, to).map(r => Object.assign(r, { blanks: -1 })), false)).replace(/\n+$/, "\n");
    }
    function insertBlocks(at, list) {
        list.forEach((b, k) => {
            const o = normalize(b);
            o.blanks = -1;
            blocks.insert(at + k, o);
        });
    }
    // Several lines pasted in a block become blocks; one line is pasted by the TextEdit itself
    function paste(i, edit) {
        const t = Fili.clipboardText();
        if (t.indexOf("\n") < 0)
            return false;
        const parsed = JSON.parse(Note.blocks(t));
        if (parsed.length === 0)
            return false;
        if (edit.selectionStart !== edit.selectionEnd)
            edit.remove(edit.selectionStart, edit.selectionEnd);
        const pos = edit.cursorPosition, b = blocks.get(i), before = b.text.slice(0, pos), after = b.text.slice(pos);
        let at = i + 1;
        if (b.text === "" && b.kind === "para") {
            blocks.remove(i);
            at = i;
        } else if (pos === 0) {
            at = i;
        } else {
            setFields(i, { text: before });
        }
        insertBlocks(at, parsed);
        if (pos > 0 && after !== "") {
            const rest = blank(b.kind);
            rest.text = after;
            blocks.insert(at + parsed.length, rest);
        }
        changed("struct", at);
        focusBlock(at + parsed.length - 1, -1);
        return true;
    }

    // ---- Block selection ---------------------------------------------------------------------------------
    function selectBlocks(a, b) {
        slash.visible = false;
        selA = Math.max(0, Math.min(a, blocks.count - 1));
        selB = Math.max(0, Math.min(b, blocks.count - 1));
        ed.forceActiveFocus();
        list.positionViewAtIndex(selB, ListView.Contain);
    }
    function clearSelection() {
        selA = -1;
        selB = -1;
    }
    function deleteSelection() {
        const from = selFrom;
        blocks.remove(from, selTo - from + 1);
        if (blocks.count === 0)
            blocks.append(blank("para"));
        clearSelection();
        changed("struct", from);
        focusBlock(Math.min(from, blocks.count - 1), from < blocks.count ? 0 : -1);
    }
    function duplicateSelection() {
        const copy = rows(selFrom, selTo + 1);
        const n = copy.length, at = selTo + 1;
        insertBlocks(at, copy);
        changed("struct", at);
        selectBlocks(at, at + n - 1);
    }

    Keys.onPressed: e => {
        if (!blockMode)
            return;
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier;
        e.accepted = true;
        if (e.key === Qt.Key_Escape)
            clearSelection();
        else if (ctrl && shift && (e.key === Qt.Key_Up || e.key === Qt.Key_Down))
            moveBlocks(selFrom, selTo - selFrom + 1, e.key === Qt.Key_Up ? selFrom - 1 : selTo + 2);
        else if (e.key === Qt.Key_Up)
            shift ? selectBlocks(selA, selB - 1) : selectBlocks(selFrom - 1, selFrom - 1);
        else if (e.key === Qt.Key_Down)
            shift ? selectBlocks(selA, selB + 1) : selectBlocks(selTo + 1, selTo + 1);
        else if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete)
            deleteSelection();
        else if (ctrl && e.key === Qt.Key_C)
            Fili.copyText(markdownOf(selFrom, selTo + 1));
        else if (ctrl && e.key === Qt.Key_X) {
            Fili.copyText(markdownOf(selFrom, selTo + 1));
            deleteSelection();
        } else if (ctrl && e.key === Qt.Key_V) {
            const parsed = JSON.parse(Note.blocks(Fili.clipboardText()));
            if (parsed.length > 0) {
                const from = selFrom;
                blocks.remove(from, selTo - from + 1);
                insertBlocks(from, parsed);
                clearSelection();
                changed("struct", from);
                focusBlock(from + parsed.length - 1, -1);
            }
        } else if (ctrl && e.key === Qt.Key_A)
            selectBlocks(0, blocks.count - 1);
        else if (ctrl && e.key === Qt.Key_D)
            duplicateSelection();
        else if (ctrl && e.key === Qt.Key_Z)
            shift ? redo() : undo();
        else if (ctrl && e.key === Qt.Key_Y)
            redo();
        else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
            const d = e.key === Qt.Key_Backtab || shift ? -1 : 1;
            const [a, b] = [selA, selB];
            for (let i = selFrom; i <= selTo; i++)
                indent(i, d);
            selA = a;
            selB = b;
        } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            const i = selFrom;
            clearSelection();
            focusBlock(i, -1);
        } else
            e.accepted = false;
    }

    // ---- Keys in a block ---------------------------------------------------------------------------------
    // Called by the TextEdit of block i before it handles a key; true when the editor took it
    function key(i, e, edit) {
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier;
        const k = e.key;
        if (slash.visible && slash.index === i && slash.open) {
            if (k === Qt.Key_Up || k === Qt.Key_Down) {
                slash.step(k === Qt.Key_Up ? -1 : 1);
                return true;
            }
            if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Tab) {
                slash.pick();
                return true;
            }
            if (k === Qt.Key_Escape) {
                slash.visible = false;
                return true;
            }
        }
        if (atMenu.visible && atMenu.index === i && atMenu.open) {
            if (k === Qt.Key_Up || k === Qt.Key_Down) {
                atMenu.step(k === Qt.Key_Up ? -1 : 1);
                return true;
            }
            if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Tab) {
                atMenu.pick();
                return true;
            }
            if (k === Qt.Key_Escape) {
                atMenu.visible = false;
                return true;
            }
        }
        if (linkMenu.visible && linkMenu.index === i && linkMenu.open) {
            if (k === Qt.Key_Up || k === Qt.Key_Down) {
                linkMenu.step(k === Qt.Key_Up ? -1 : 1);
                return true;
            }
            if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Tab) {
                linkMenu.pick();
                return true;
            }
            if (k === Qt.Key_Escape) {
                linkMenu.visible = false;
                return true;
            }
        }
        if (ctrl && k === Qt.Key_Z) {
            shift ? redo() : undo();
            return true;
        }
        if (ctrl && k === Qt.Key_Y) {
            redo();
            return true;
        }
        if (ctrl && k === Qt.Key_A && edit.selectionEnd - edit.selectionStart >= edit.length) {
            selectBlocks(0, blocks.count - 1);
            return true;
        }
        if (ctrl && k === Qt.Key_V && !shift)
            return paste(i, edit);
        if (ctrl && !shift && (k === Qt.Key_B || k === Qt.Key_I || k === Qt.Key_E) && sourceKinds.indexOf(blocks.get(i).kind) < 0) {
            wrapInline(edit, k === Qt.Key_B ? "**" : k === Qt.Key_I ? "_" : "`");
            return true;
        }
        if (ctrl && shift && (k === Qt.Key_Up || k === Qt.Key_Down)) {
            const pos = edit.cursorPosition;
            const to = k === Qt.Key_Up ? i - 1 : i + 2;
            if (to < 0 || to > blocks.count)
                return true;
            moveBlocks(i, 1, to);
            clearSelection();
            focusBlock(k === Qt.Key_Up ? i - 1 : i + 1, pos);
            return true;
        }
        if (k === Qt.Key_Escape) {
            selectBlocks(i, i);
            return true;
        }
        const noSel = edit.selectionStart === edit.selectionEnd;
        const firstLine = edit.cursorRectangle.y < edit.cursorRectangle.height / 2;
        const lastLine = edit.cursorRectangle.y + edit.cursorRectangle.height > edit.contentHeight - edit.cursorRectangle.height / 2;
        const b = blocks.get(i);
        if ((k === Qt.Key_Return || k === Qt.Key_Enter) && !shift)
            return split(i, edit);
        if (k === Qt.Key_Backspace && noSel && edit.cursorPosition === 0)
            return mergeUp(i);
        if (k === Qt.Key_Delete && noSel && edit.cursorPosition === edit.length)
            return mergeDown(i);
        if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
            if (isList(i))
                return indent(i, k === Qt.Key_Backtab || shift ? -1 : 1);
            return b.kind !== "code";
        }
        if (shift && k === Qt.Key_Up && firstLine && (noSel || edit.selectionStart === 0)) {
            selectBlocks(i, i - 1 >= 0 && edit.cursorPosition === 0 ? i - 1 : i);
            return true;
        }
        if (shift && k === Qt.Key_Down && lastLine && (noSel || edit.selectionEnd === edit.length)) {
            selectBlocks(i, edit.cursorPosition === edit.length && i + 1 < blocks.count ? i + 1 : i);
            return true;
        }
        if (shift || ctrl)
            return false;
        const it = list.itemAtIndex(i);
        if (k === Qt.Key_Up && firstLine && (i === 0 || i === 1 && hasProperties) && showTitle) {
            focusTitle();
            return true;
        }
        if (k === Qt.Key_Up && firstLine && i > 0) {
            focusBlockAtX(i - 1, it ? it.cursorX() : 0, true);
            return true;
        }
        if (k === Qt.Key_Down && lastLine && i + 1 < blocks.count) {
            focusBlockAtX(i + 1, it ? it.cursorX() : 0, false);
            return true;
        }
        if (k === Qt.Key_Left && noSel && edit.cursorPosition === 0 && i > 0) {
            focusBlock(i - 1, -1);
            return true;
        }
        if (k === Qt.Key_Right && noSel && edit.cursorPosition === edit.length && i + 1 < blocks.count) {
            focusBlock(i + 1, 0);
            return true;
        }
        return false;
    }

    // Ctrl+B, Ctrl+I, Ctrl+E: the selection between marks (bold, italic, code), or a pair of marks around the cursor
    function wrapInline(edit, mark) {
        const a = edit.selectionStart, b = edit.selectionEnd;
        edit.insert(b, mark);
        edit.insert(a, mark);
        if (a !== b)
            edit.select(a + mark.length, b + mark.length);
        else
            edit.cursorPosition = a + mark.length;
    }

    // The commands of the menu, on the block last edited (its own keys do the same while typing)
    function currentEdit() {
        const it = list.itemAtIndex(current);
        return it && it.editItem.activeFocus ? it.editItem : null;
    }
    function format(mark) {
        const edit = currentEdit();
        if (edit && sourceKinds.indexOf(blocks.get(current).kind) < 0)
            wrapInline(edit, mark);
    }
    function moveCurrent(delta) {
        const from = blockMode ? selFrom : current, n = blockMode ? selTo - selFrom + 1 : 1;
        const to = delta < 0 ? from - 1 : from + n + 1;
        if (from < 0 || to < 0 || to > blocks.count)
            return;
        moveBlocks(from, n, to);
    }
    function duplicateCurrent() {
        if (!blockMode && current >= 0)
            selectBlocks(current, current);
        if (blockMode)
            duplicateSelection();
    }

    // ---- Properties (front matter), always the first block ---------------------------------------------------
    readonly property bool hasProperties: blocks.count > 0 && blocks.get(0).kind === "front"
    // A change of a field: one undo step; the last property gone, so is the block
    function editProperties(i, change) {
        const before = blocks.get(i).text;
        const text = Note.editProperties(before, JSON.stringify(change));
        if (text === before)
            return;
        if (text === "") {
            blocks.remove(i);
            if (blocks.count === 0)
                blocks.append(blank("para"));
        } else {
            setFields(i, { text: text });
        }
        changed("struct", i);
    }
    // A new property, its name ready to be typed
    function addProperty() {
        if (!loaded)
            return;
        if (!hasProperties) {
            const b = blank("front");
            b.text = Note.editProperties("", JSON.stringify("add"));
            blocks.insert(0, b);
            changed("struct", 0);
        } else {
            editProperties(0, "add");
        }
        const last = JSON.parse(Note.properties(blocks.get(0).text)).length - 1;
        Qt.callLater(() => {
            list.positionViewAtBeginning();
            const row = list.itemAtIndex(0);
            if (row)
                Qt.callLater(row.editName, last);
        });
    }

    // ---- "/" menu ----------------------------------------------------------------------------------------
    function updateSlash(i, text) {
        const b = blocks.get(i);
        if (b && b.kind === "para" && /^\/[^\s\/]{0,20}$/.test(text)) {
            const it = list.itemAtIndex(i);
            if (!it)
                return;
            const p = it.mapToItem(ed, columnX, it.height);
            slash.index = i;
            slash.query = text.slice(1);
            slash.x = Math.min(p.x, ed.width - slash.width - 8);
            slash.y = p.y + slash.height > ed.height ? p.y - it.height - slash.height : p.y;
            slash.visible = true;
        } else if (slash.index === i) {
            slash.visible = false;
        }
    }
    SlashMenu {
        id: slash
        visible: false
        onPicked: item => {
            const i = index;
            visible = false;
            // Not a block of its own: a field of the properties, at the top of the note
            if (item.id === "property") {
                setFields(i, { text: "" });
                ed.changed("struct", i);
                ed.addProperty();
                return;
            }
            const spec = Object.assign({ text: "", indent: "", depth: 0 }, item.spec);
            if (spec.kind === "rule") {
                setFields(i, spec);
                blocks.insert(i + 1, ed.blank("para"));
                ed.changed("struct", i);
                ed.focusBlock(i + 1, 0);
            } else {
                ed.convert(i, spec, 0);
            }
        }
    }

    // ---- "@": a day, or a person of Rolodex ----------------------------------------------------------------
    // The days offered for what follows "@": today, tomorrow, the week ahead, or a day typed
    function days(query) {
        const q = query.toLowerCase(), out = [];
        const day = n => { const d = new Date(); d.setDate(d.getDate() + n); return d; };
        const names = [FiliHost.tr("Today"), FiliHost.tr("Tomorrow")];
        for (let n = 0; n < 8; n++) {
            const d = day(n), iso = Qt.formatDate(d, "yyyy-MM-dd");
            const label = n < 2 ? names[n] : Qt.locale().dayName(d.getDay(), Locale.LongFormat);
            if (q === "" && n < 2 || q !== "" && (label.toLowerCase().startsWith(q) || iso.startsWith(q)))
                out.push({ id: iso, label: label, hint: iso.slice(5), insert: iso });
        }
        if (out.length === 0 && /^\d{4}-\d\d-\d\d$/.test(q))
            out.push({ id: q, label: q, hint: "", insert: q });
        return out.slice(0, 3);
    }
    function updateAt(i, text, edit) {
        const b = blocks.get(i);
        const m = b && sourceKinds.indexOf(b.kind) < 0 ? text.slice(0, edit.cursorPosition).match(/(^|[\s(])@([^\s@\[\]()]{0,30})$/) : null;
        if (!m) {
            if (atMenu.index === i) {
                atMenu.visible = false;
                peopleTimer.stop();
            }
            return;
        }
        const r = edit.cursorRectangle, p = edit.mapToItem(ed, r.x, r.y + r.height);
        atMenu.index = i;
        atMenu.pos = edit.cursorPosition;
        atMenu.typed = m[2];
        atMenu.all = days(m[2]);
        atMenu.x = Math.max(8, Math.min(p.x, ed.width - atMenu.width - 8));
        atMenu.y = p.y + 4 + 8 * 28 > ed.height ? Math.max(8, p.y - r.height - atMenu.height) : p.y + 4;
        atMenu.visible = true;
        if (m[2] !== "")
            peopleTimer.restart();
        else
            peopleTimer.stop();
    }
    // The people come once the typing pauses: Rolodex is asked with a command
    Timer {
        id: peopleTimer
        interval: 120
        onTriggered: ed.offerPeople()
    }
    function offerPeople() {
        if (!atMenu.visible)
            return;
        const people = JSON.parse(Fili.people(atMenu.typed)).map(p => ({ id: p.insert, label: p.name, hint: "", insert: p.insert }));
        atMenu.all = days(atMenu.typed).concat(people);
    }
    function pickAt(item) {
        const i = atMenu.index, pos = atMenu.pos;
        atMenu.visible = false;
        peopleTimer.stop();
        const text = blocks.get(i).text, start = text.slice(0, pos).lastIndexOf("@");
        const rest = text.slice(pos), gap = rest.startsWith(" ") ? "" : " ";
        setFields(i, { text: text.slice(0, start) + item.insert + gap + rest });
        changed("struct", i);
        focusBlock(i, start + shown(item.insert).length + 1);
    }
    // The characters of a piece of Markdown in the block being edited are its source
    function shown(source) {
        return source;
    }
    SlashMenu {
        id: atMenu
        visible: false
        property int pos: 0
        property string typed
        limit: 9
        all: []
        onPicked: item => ed.pickAt(item)
    }

    // ---- Files dropped (from Casier or anywhere) ---------------------------------------------------------------
    // A link to each file, in a block of its own, after block `at`
    function addFiles(urls, at) {
        if (!loaded)
            return;
        let i = at < 0 || at >= blocks.count ? blocks.count - 1 : at;
        let added = 0;
        for (const url of urls) {
            const address = String(url).replace(/\(/g, "%28").replace(/\)/g, "%29");
            if (!address.startsWith("file:") && !/^https?:/.test(address))
                continue;
            let name = address.replace(/\/+$/, "").split("/").pop();
            try { name = decodeURIComponent(name); } catch (e) {}
            const b = blank("para");
            b.text = "[" + name.replace(/[\[\]]/g, "") + "](" + address + ")";
            blocks.insert(++i, b);
            added++;
        }
        if (added > 0)
            changed("struct", i);
    }

    // ---- A reminder from a dated line --------------------------------------------------------------------------
    // The day and time of block `current` and what is left of its text: null without a day
    function datedLine() {
        if (current < 0 || current >= blocks.count)
            return null;
        const text = blocks.get(current).text;
        const m = text.match(/(\d{4}-\d\d-\d\d)(?:[ T](?:à |at )?(\d{1,2})[:h](\d\d))?/);
        if (!m)
            return null;
        const time = m[2] === undefined ? "09:00" : m[2].padStart(2, "0") + ":" + m[3];
        const title = (text.slice(0, m.index) + text.slice(m.index + m[0].length))
            .replace(/\[\[(?:[^\]|]*\|)?([^\]]*)\]\]/g, "$1")
            .replace(/\[@?([^\]]*)\]\([^)]*\)/g, "$1")
            .replace(/[*_`~=]/g, "").replace(/\s+/g, " ").trim();
        return { day: m[1], time: time, title: title };
    }

    // ---- "[[" completion ---------------------------------------------------------------------------------
    function updateLink(i, text, edit) {
        const b = blocks.get(i);
        const m = b && sourceKinds.indexOf(b.kind) < 0 ? text.slice(0, edit.cursorPosition).match(/\[\[([^\[\]|#\n]{0,60})$/) : null;
        if (!m) {
            if (linkMenu.index === i)
                linkMenu.visible = false;
            return;
        }
        const r = edit.cursorRectangle, p = edit.mapToItem(ed, r.x, r.y + r.height);
        linkMenu.index = i;
        linkMenu.pos = edit.cursorPosition;
        linkMenu.query = m[1];
        linkMenu.x = Math.max(8, Math.min(p.x, ed.width - linkMenu.width - 8));
        linkMenu.y = p.y + linkMenu.height > ed.height ? p.y - r.height - linkMenu.height : p.y + 4;
        linkMenu.visible = true;
    }
    SlashMenu {
        id: linkMenu
        visible: false
        property int pos: 0
        limit: 8
        all: ed.titles.map(t => ({ id: t.toLowerCase(), label: t, hint: "" }))
        onPicked: item => {
            const i = index;
            visible = false;
            const text = blocks.get(i).text;
            const start = text.slice(0, pos).lastIndexOf("[[") + 2;
            const rest = text.slice(pos);
            const next = text.slice(0, start) + item.label + (rest.startsWith("]]") ? "" : "]]") + rest;
            setFields(i, { text: next });
            changed("struct", i);
            focusBlock(i, start + item.label.length + 2);
        }
    }

    // ---- View --------------------------------------------------------------------------------------------
    DropArea {
        anchors.fill: parent
        onDropped: drop => {
            if (!drop.hasUrls)
                return;
            const p = list.contentItem.mapFromItem(ed, drop.x, drop.y);
            ed.addFiles(drop.urls, list.indexAt(list.width / 2, p.y));
            drop.accept(Qt.CopyAction);
        }
    }

    ListView {
        id: list
        anchors.fill: parent
        model: blocks
        clip: true
        cacheBuffer: 2000
        reuseItems: false
        boundsBehavior: Flickable.StopAtBounds
        // The name of the note, edited in place to rename it
        header: Item {
            width: list.width
            height: ed.showTitle && ed.loaded ? title.height + 40 : 28
            function edit() {
                title.forceActiveFocus();
                title.selectAll();
            }
            // Over the name of a note without properties, always there: what shows only on hover is not found
            Text {
                x: ed.columnX
                y: 8
                visible: ed.showTitle && ed.loaded && !ed.hasProperties
                text: "+ " + FiliHost.tr("Add property")
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.sizeSmall
                color: addArea.containsMouse ? FiliTheme.text : FiliTheme.alpha(FiliTheme.muted, 0.7)
                MouseArea {
                    id: addArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: ed.addProperty()
                }
            }
            TextEdit {
                id: title
                visible: ed.showTitle && ed.loaded
                x: ed.columnX
                y: 28
                width: ed.columnWidth
                color: FiliTheme.text
                font.family: FiliTheme.font
                font.pixelSize: Math.round(ed.bodySize * 2)
                font.weight: FiliTheme.weightAccent
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                selectByMouse: true
                selectionColor: FiliTheme.selectionText
                selectedTextColor: FiliTheme.text
                Component.onCompleted: text = ed.name
                Connections {
                    target: ed
                    function onPathChanged() { title.text = ed.name; }
                }
                function commit() {
                    const name = text.replace(/\n/g, " ").trim();
                    if (name !== "" && name !== ed.name)
                        ed.renameRequested(name);
                    // Refused or cleaned: the name of the file is what shows
                    text = ed.name;
                }
                onActiveFocusChanged: if (activeFocus) { ed.clearSelection(); } else if (ed.loaded) commit()
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Down || e.key === Qt.Key_Tab) {
                        e.accepted = true;
                        commit();
                        ed.focusBlock(0, 0);
                    } else if (e.key === Qt.Key_Escape) {
                        e.accepted = true;
                        text = ed.name;
                        ed.focusBlock(0, 0);
                    }
                }
            }
        }
        footer: Item {
            width: list.width
            height: below.height + (mentions.visible ? mentions.height + 32 : 0)
            Item {
                id: below
                width: parent.width
                height: ed.loaded ? Math.max(80, list.height / 4) : 0
                // A click under the last block edits it, or adds a paragraph after a block that is not one
                TapHandler {
                    enabled: ed.loaded
                    onTapped: {
                        const last = blocks.count - 1;
                        if (blocks.get(last).kind !== "para" || blocks.get(last).text !== "") {
                            blocks.append(ed.blank("para"));
                            ed.changed("struct", last + 1);
                        }
                        ed.focusBlock(blocks.count - 1, -1);
                    }
                }
            }
            Column {
                id: mentions
                visible: ed.loaded && ed.backlinks.length > 0
                anchors.top: below.bottom
                x: ed.columnX
                width: ed.columnWidth
                spacing: 2
                Rectangle { width: parent.width; height: 1; color: FiliTheme.divider }
                Text {
                    topPadding: FiliTheme.space3
                    bottomPadding: FiliTheme.space1
                    text: FiliHost.tr("Mentioned in")
                    color: FiliTheme.muted
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeSmall
                    font.weight: FiliTheme.weightAccent
                }
                Repeater {
                    model: mentions.visible ? ed.backlinks : []
                    Rectangle {
                        id: mention
                        required property var modelData
                        width: mentions.width
                        height: 28
                        radius: FiliTheme.radiusControl
                        color: over.hovered ? FiliTheme.hoverFill : "transparent"
                        Text {
                            anchors { fill: parent; leftMargin: FiliTheme.space2; rightMargin: FiliTheme.space2 }
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: mention.modelData.title + (mention.modelData.folder !== "" ? "  ·  " + mention.modelData.folder : "")
                            color: FiliTheme.text
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.size
                        }
                        HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: ed.openNote(mention.modelData.path) }
                    }
                }
            }
        }
        delegate: BlockRow {
            editor: ed
            Component.onCompleted: if (ed.pendingFocus && ed.pendingFocus.i === index) Qt.callLater(ed.applyFocus)
        }
        KineticScroll {}

        // Where dragged blocks would land: in the middle of the gap between two blocks. In the content of the list (a
        // child of the ListView itself would not scroll with it, and stand off by the height of the header)
        Rectangle {
            parent: list.contentItem
            visible: ed.dragging && ed.dropAt >= 0
            z: 10
            x: ed.columnX
            width: ed.columnWidth
            height: 2
            radius: 1
            color: FiliTheme.accentColor
            y: {
                const n = blocks.count, d = ed.dropAt;
                if (d < 0)
                    return 0;
                const next = d < n ? list.itemAtIndex(d) : null, prev = d > 0 ? list.itemAtIndex(d - 1) : null;
                const top = next ? next.y + next.padTop : prev ? prev.y + prev.height : 0;
                const bottom = prev ? prev.y + prev.height - prev.padBottom : top - 8;
                return Math.round((top + bottom) / 2) - 1;
            }
        }
    }
    // Image of the blocks being dragged: a slice of the editor grabbed when the drag starts
    Item {
        id: ghost
        property real sourceTop: 0
        property real sourceHeight: 0
        visible: ed.dragging && ed.ghostUrl != ""
        z: 20
        x: 0
        y: ed.ghostY
        width: ed.width
        height: sourceHeight
        clip: true
        opacity: 0.8
        // The grab has the pixels of the screen (twice the size on a HiDPI screen): drawn at the size of the editor
        Image {
            y: -ghost.sourceTop
            width: ed.width
            height: ed.height
            source: ed.ghostUrl
            cache: false
            smooth: true
        }
    }
    FiliScrollBar {
        flick: list
        anchors.top: list.top
        anchors.bottom: list.bottom
        anchors.right: list.right
    }

    // A drag that starts in one block and reaches another selects whole blocks (as in Notion). The handler sits above the
    // list and only watches (passive grab): the TextEdit under it still gets the press.
    Item {
        anchors.fill: list
        z: 5
        PointHandler {
            id: watcher
            acceptedButtons: Qt.LeftButton
            property int anchor: -1
            function indexAt(y) {
                return list.indexAt(list.width / 2, list.contentY + y);
            }
            onActiveChanged: {
                if (active) {
                    anchor = ed.dragging ? -1 : indexAt(point.position.y);
                    if (ed.blockMode && point.position.x > ed.columnX - 6)
                        ed.clearSelection();
                } else {
                    anchor = -1;
                }
            }
            onPointChanged: {
                if (!active || anchor < 0 || ed.dragging)
                    return;
                const j = indexAt(point.position.y);
                if (j >= 0 && (j !== anchor || ed.blockMode))
                    ed.selectBlocks(anchor, j);
            }
        }
    }

    // ---- Moving blocks by their handle ---------------------------------------------------------------------
    // The image of the dragged blocks follows the mouse, kept where it was grabbed
    property url ghostUrl: ""
    property real ghostY: 0
    property real grabOffset: 0
    function dragStart(i, scenePos) {
        if (!(blockMode && i >= selFrom && i <= selTo))
            selectBlocks(i, i);
        const first = list.itemAtIndex(selFrom), last = list.itemAtIndex(selTo);
        if (first) {
            const top = first.mapToItem(ed, 0, 0).y;
            const h = Math.min(last ? last.y + last.height - first.y : first.height, ed.height / 2);
            grabOffset = ed.mapFromItem(null, scenePos.x, scenePos.y).y - top;
            ghostY = top;
            ghostUrl = "";
            ed.grabToImage(r => { ghostUrl = r.url; });
            ghost.sourceTop = top;
            ghost.sourceHeight = h;
        }
        dragging = true;
        dropAt = -1;
    }
    function dragMove(scenePos) {
        ghostY = ed.mapFromItem(null, scenePos.x, scenePos.y).y - grabOffset;
        const p = list.mapFromItem(null, scenePos.x, scenePos.y);
        let j = list.indexAt(list.width / 2, list.contentY + p.y);
        if (j < 0) {
            j = p.y + list.contentY < 40 ? 0 : blocks.count;
        } else {
            const it = list.itemAtIndex(j);
            if (it && p.y + list.contentY > it.y + it.height / 2)
                j++;
        }
        dropAt = j;
        // Near the edges the list scrolls
        if (p.y < 30)
            list.contentY = Math.max(list.originY, list.contentY - 12);
        else if (p.y > list.height - 30)
            list.contentY = Math.min(list.contentHeight - list.height + list.originY, list.contentY + 12);
    }
    function dragEnd() {
        ghostUrl = "";
        if (dropAt >= 0)
            moveBlocks(selFrom, selTo - selFrom + 1, dropAt);
        dragging = false;
        dropAt = -1;
    }
}
