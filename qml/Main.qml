// Window of Carnet (fili-notes): the notes of the user as Markdown files in a folder. Header (the list shown and its count,
// New, blocks or source, search, Lia and the window buttons), sidebar (all notes, today's, folders, tags), the list of
// notes, the note, a footer: the anatomy of every fili-* window (app-window.md of the filigrane-ui skill). Every command
// is in `actions` below: the menu of the fili-bar (shell/appmenu/fili-notes.json) and `fili-notes ctl` run them by name.
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import Fili.Carnet
import Fili.UI

ApplicationWindow {
    id: win
    // The kit reads the theme through the application's object. Evaluated first: the tokens must be right from the first binding
    readonly property bool kitReady: { FiliHost.backend = Fili; return true; }
    FontLoader { source: "qrc:/qt/qml/Fili/Carnet/fonts/Jost-Variable.ttf" }
    FontLoader { source: "qrc:/qt/qml/Fili/Carnet/fonts/JetBrainsMono-Variable.ttf" }
    FontLoader { source: "qrc:/qt/qml/Fili/Carnet/fonts/FiliIcons.ttf" }
    width: 1120
    height: 740
    minimumWidth: 520
    minimumHeight: 360
    visible: true
    color: FiliTheme.background
    title: noteName !== "" ? noteName + " — Carnet" : "Carnet"

    Vault { id: vault }

    // ---- State ---------------------------------------------------------------------------------------------------
    property bool showHeader: Fili.header()
    property bool showFooter: Fili.footer()
    property bool windowButtons: Fili.windowButtons()
    property bool attentionOn: Fili.attention()
    property string attentionText: ""
    readonly property bool attending: attentionOn && attentionText !== ""
    readonly property color onAccent: (0.299 * FiliTheme.accentColor.r + 0.587 * FiliTheme.accentColor.g + 0.114 * FiliTheme.accentColor.b) > 0.55 ? "#14181f" : "#ffffff"
    readonly property color tintHover: FiliTheme.alpha(onAccent, 0.2)
    function attend(text) { attentionText = text || Fili.tr("Needs your attention"); }
    onActiveChanged: {
        if (active) {
            attentionText = "";
            // Another program (Obsidian, a synchronisation) may have changed the folder
            for (const p of allPanes())
                p.refresh();
            rescan();
        } else {
            for (const p of allPanes())
                p.current.saveNow();
        }
    }
    // The search shows the header while it is used, even when the header is off
    property bool searching: false
    readonly property bool headerShown: showHeader || searching
    readonly property bool footerShown: showFooter || notice !== "" || problem !== "" || attending

    FiliSidebarState { id: sideState; windowWidth: win.width }
    // Narrow: the list of notes leaves the room to the note
    readonly property bool listShown: width >= 700

    // The list of the sidebar ("" all, "folder:x", "tag:x") and the search
    property string filter: Fili.uiState("filter")
    property string query: ""
    property var notes: []
    // The filter above the list, on what the list shows (title, excerpt, folder)
    property string listFilter: ""
    function plain(s) { return s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase(); }
    readonly property var listed: {
        const words = plain(listFilter).split(/\s+/).filter(w => w !== "");
        if (words.length === 0)
            return notes;
        return notes.filter(n => { const text = plain(n.title + " " + n.excerpt + " " + n.folder); return words.every(w => text.indexOf(w) >= 0); });
    }
    property var folders: []
    property var tags: []
    // ---- Folding in the sidebar (kept in the state file): folders whose subfolders are hidden, sections folded
    function readList(key) {
        try { const l = JSON.parse(Fili.uiState(key) || "[]"); return Array.isArray(l) ? l : []; } catch (e) { return []; }
    }
    property var foldedFolders: readList("folded_folders")
    property var foldedSections: readList("folded_sections")
    function toggled(list, name) {
        return list.indexOf(name) >= 0 ? list.filter(x => x !== name) : list.concat([name]);
    }
    function foldFolder(name) {
        foldedFolders = toggled(foldedFolders, name);
        Fili.setUiState("folded_folders", JSON.stringify(foldedFolders));
    }
    function foldSection(id) {
        foldedSections = toggled(foldedSections, id);
        Fili.setUiState("folded_sections", JSON.stringify(foldedSections));
    }
    // A folder is hidden when one of the folders around it is folded
    function folderHidden(name) {
        const parts = name.split("/");
        for (let k = 1; k < parts.length; k++)
            if (foldedFolders.indexOf(parts.slice(0, k).join("/")) >= 0)
                return true;
        return false;
    }
    // Tags: the most used ones, the others behind "Show All" (kept), and the tag shown whatever its rank
    readonly property int tagsShown: 8
    property bool allTags: Fili.uiState("all_tags") === "1"
    function showAllTags(on) {
        allTags = on;
        Fili.setUiState("all_tags", on ? "1" : "");
    }
    readonly property var topTags: {
        if (allTags || tags.length <= tagsShown + 1)
            return tags;
        const top = tags.slice().sort((a, b) => b.count - a.count || (a.name < b.name ? -1 : 1)).slice(0, tagsShown).map(t => t.name);
        return tags.filter(t => top.indexOf(t.name) >= 0 || filter === "tag:" + t.name);
    }
    function hasSubfolders(name) { return folders.some(f => f.name.startsWith(name + "/")); }
    // The folder of the to-do lists (New List) is left out of the folders of the sidebar: the Lists section shows them.
    // Still on disk, in the search, in All Notes and behind a link
    readonly property string tasksFolder: vault.tasksFolder()
    function inTasksFolder(name) {
        const t = tasksFolder.toLowerCase(), n = name.toLowerCase();
        return n === t || n.startsWith(t + "/");
    }
    readonly property var sideFolders: folders.filter(f => !inTasksFolder(f.name))
    // Folders as a tree: each one right under the folder around it ("A", "A/B", then "A B")
    function treeOrder(list) {
        const key = n => n.split("/").map(p => p.toLowerCase());
        return list.slice().sort((a, b) => {
            const x = key(a.name), y = key(b.name);
            for (let k = 0; k < Math.min(x.length, y.length); k++)
                if (x[k] !== y[k])
                    return x[k] < y[k] ? -1 : 1;
            return x.length - y.length;
        });
    }
    property int total: 0
    // The note shown in the active pane (the one with the keyboard), "" when none; "blocks" or "source". Each pane keeps
    // its own note, view and history (paneComponent): what the window shows and every command follow the active one
    readonly property string note: pane ? pane.note : ""
    readonly property string view: pane ? pane.view : "blocks"
    // The views shown as a chart (their file names → the column counted by, "" = automatic)
    property var charts: ({})
    readonly property bool charted: inView && charts[viewRel] !== undefined
    // The views shown as a board (their file names → the status or select property of the columns, "" = automatic)
    property var boards: ({})
    readonly property bool boarded: inView && boards[viewRel] !== undefined
    function loadBoards() {
        try { boards = JSON.parse(Fili.uiState("boards") || "{}"); } catch (e) { boards = ({}); }
    }
    function setBoard(rel, column) {
        const c = Object.assign({}, boards);
        if (column === null)
            delete c[rel];
        else
            c[rel] = column;
        boards = c;
        Fili.setUiState("boards", JSON.stringify(c));
    }
    // One presentation at a time: "table", "chart" or "board"
    function present(mode) {
        setChart(viewRel, mode === "chart" ? "" : null);
        setBoard(viewRel, mode === "board" ? "" : null);
    }
    function loadCharts() {
        try { charts = JSON.parse(Fili.uiState("charts") || "{}"); } catch (e) { charts = ({}); }
    }
    function setChart(rel, column) {
        const c = Object.assign({}, charts);
        if (column === null)
            delete c[rel];
        else
            c[rel] = column;
        charts = c;
        Fili.setUiState("charts", JSON.stringify(c));
    }
    readonly property string noteName: note === "" ? "" : note.split("/").pop().replace(/\.md$/, "")
    // A block is being written
    readonly property bool writing: note !== "" && view === "blocks" && typing
    // The editor and the source view of the active pane, and the one of the two that holds the file. Before the first
    // pane exists, a stand-in that holds nothing
    readonly property var editor: pane ? pane.editor : null
    readonly property var source: pane ? pane.source : null
    readonly property var current: pane ? pane.current : idleView
    QtObject {
        id: idleView
        property string error: ""
        property bool pending: false
        function saveNow() {}
        function checkDisk() {}
    }
    property string notice: ""
    property string problem: ""
    Timer { interval: 4000; running: win.notice !== ""; onTriggered: win.notice = "" }

    // A view (table) takes the place of the list and of the note
    readonly property bool inView: filter.startsWith("view:")
    property var views: []
    // The notes of the vault in the trash, which takes the place of the list and of the note as a view does
    readonly property bool inTrash: filter === "trash"
    // The tasks of every note (TasksView), in the place of the list
    readonly property bool inTasks: filter === "tasks"
    property var trashed: []
    readonly property var noTable: ({ columns: [], kinds: {}, rows: [], sort: "", descending: false, partial: false, editable: false, ordered: false, conditions: [] })
    property var tableData: noTable
    function readTable() {
        const t = JSON.parse(vault.table(filter.slice(5), query));
        tableData = t.error ? noTable : t;
    }
    // The types and the options of the properties, for the editor and the tables
    property var schema: ({})
    property var propertyNames: []
    function readSchema() {
        const found = JSON.parse(vault.schema());
        const out = {};
        // The people of the address book are offered by the pickers themselves (contacts), as they are typed
        for (const key in found)
            out[key] = { type: found[key].type, options: found[key].options };
        schema = out;
        propertyNames = JSON.parse(vault.properties());
    }
    // A type or an option kept: the error shown, then everything that draws them
    function kept(error) {
        problem = error;
        readSchema();
        if (inView)
            readTable();
    }
    // A note is on screen: what its commands act on
    function has() { return note !== "" && !inView && !inTrash; }
    readonly property string filterLabel: filter === "" ? Fili.tr("All Notes") : inTrash ? Fili.tr("Trash") : inTasks ? Fili.tr("Tasks") : inView ? filter.slice(5).split("/").pop().replace(/\.base$/, "") : filter.startsWith("tag:") ? "#" + filter.slice(4) : filter.slice(7)
    function countText(n) { return n === 1 ? Fili.tr("1 note") : Fili.tr("%1 notes").replace("%1", n); }

    // The folder again, then everything shown from it
    function rescan() {
        vault.refresh();
        reread();
    }
    function reread() {
        const y = list.contentY - list.originY;
        folders = treeOrder(JSON.parse(vault.folders()));
        tags = JSON.parse(vault.tags());
        total = vault.total();
        views = JSON.parse(vault.views());
        trashed = JSON.parse(vault.trashed());
        readSchema();
        // A folder, a tag or a view that is gone
        if (inView ? !views.some(v => v.rel === filter.slice(5)) : filter !== "" && !inTrash && !inTasks && !(filter.startsWith("tag:") ? tags : folders).some(x => x.name === filter.slice(filter.indexOf(":") + 1)))
            filter = "";
        if (inView)
            readTable();
        else if (!inTrash)
            notes = JSON.parse(vault.view(query, filter));
        favorites = JSON.parse(vault.view("", "")).filter(n => n.pinned).sort((a, b) => a.title.toLowerCase() < b.title.toLowerCase() ? -1 : 1);
        allPinned = favorites.map(n => n.path);
        todoLists = JSON.parse(vault.lists());
        if (tasksView_.listPath !== "" && !todoLists.some(l => l.path === tasksView_.listPath))
            tasksView_.setList("", "");
        const titles = JSON.parse(vault.titles());
        for (const p of allPanes()) {
            p.editor.titles = titles;
            p.editor.backlinks = p.note !== "" ? JSON.parse(vault.backlinks(p.note)) : [];
        }
        list.contentY = list.originY + Math.max(0, Math.min(y, list.contentHeight - list.height));
        if (inTasks)
            tasksView_.reload();
    }
    onQueryChanged: {
        if (inView)
            readTable();
        else if (!inTrash)
            notes = JSON.parse(vault.view(query, filter));
    }
    function setFilter(f) {
        table.commit();
        const other = f !== filter;
        filter = f;
        listFilter = "";
        Fili.setUiState("filter", f);
        if (inView) {
            // What waits is written before the table reads the notes
            current.saveNow();
            readTable();
            if (other)
                table.reset();
        } else if (inTrash) {
            current.saveNow();
            trashed = JSON.parse(vault.trashed());
            if (other)
                trashView_.reset();
        } else {
            notes = JSON.parse(vault.view(query, filter));
            if (inTasks)
                tasksView_.reload();
        }
        list.positionViewAtBeginning();
    }

    // The notes visited, for the chevrons of the header: those behind the one shown and those ahead, nearest last
    readonly property var past: pane ? pane.past : []
    readonly property var ahead: pane ? pane.ahead : []
    // The nearest of `stack` that still exists and is not the note shown, and what is left under it
    function visited(stack) {
        const left = stack.slice();
        while (left.length > 0) {
            const path = left.pop();
            if (path !== note && FiliMarkdown.stamp(path) !== "")
                return { path: path, left: left };
        }
        return { path: "", left: left };
    }
    // delta < 0: back, else forward
    function travel(delta) {
        const from = note, v = visited(delta < 0 ? past : ahead);
        if (v.path === "") {
            if (delta < 0) pane.past = v.left; else pane.ahead = v.left;
            return;
        }
        if (!openNote(v.path, true))
            return;
        const other = delta < 0 ? ahead : past;
        const kept = from !== "" ? other.concat([from]) : other;
        pane.past = delta < 0 ? v.left : kept;
        pane.ahead = delta < 0 ? kept : v.left;
    }

    // ---- Panes -----------------------------------------------------------------------------------------------------
    // The note area is a FiliSplitView (`split`) whose leaves are note panes (paneComponent), each with its own note,
    // editor, Markdown source, history and scroll. View > Split Right / Split Down opens the note shown in a new pane
    // beside it; a note chosen in the list, the sidebar or a link opens in the active pane (the one with the keyboard);
    // Ctrl+click or middle click on a note of the list opens it in a new pane. The tools at the top right of a pane (while
    // the pointer is over it, from two panes on) split, move or close it. With one pane, nothing of this shows.
    //
    // Two panes on the same note are both editable and stay the same: a pane that writes the file makes the others on it
    // read it again (their place in the note kept), and the pane left for another one writes what waits first. If a pane
    // still had edits of its own when the file changed (a second program), they go to a "(conflict)" copy as before:
    // nothing is lost and no file is written over.
    readonly property var pane: split.active
    // Every pane, in reading order
    function allPanes() {
        return split.leaves.length > 0 ? split.leaves : pane ? [pane] : [];
    }
    readonly property bool severalPanes: split.leaves.length > 1
    property int paneSerial: 0
    function makePane() {
        return split.create(paneComponent, { serial: ++paneSerial });
    }
    // What waits in the panes whose note passes `test` (its path) is written; false when one could not be (said)
    function saveWhere(test) {
        for (const p of allPanes()) {
            if (p.note === "" || !test(p.note))
                continue;
            p.current.saveNow();
            if (p.current.pending) {
                problem = Fili.tr("This note could not be saved: %1").replace("%1", p.current.error);
                return false;
            }
        }
        return true;
    }
    // The panes whose note passes `test` read it again (changed by Carnet itself: a property, a pin, a capture)
    function refreshWhere(test) {
        for (const p of allPanes())
            if (p.note !== "" && test(p.note))
                p.refresh();
    }
    // Notes renamed, moved or gone: `map` gives each path its new one, the same, or "" when it is gone. The histories of
    // every pane follow; the panes on such a note too, except `except` (the caller deals with it)
    function retarget(map, except) {
        for (const p of allPanes()) {
            p.past = p.past.map(map).filter(x => x !== "");
            p.ahead = p.ahead.map(map).filter(x => x !== "");
            if (p === except || p.note === "")
                continue;
            const to = map(p.note);
            if (to === "")
                p.clear();
            else if (to !== p.note)
                p.moved(to);
        }
        panesTimer.restart();
    }
    // A pane wrote its note: the other panes on it read it again
    function paneSaved(from) {
        for (const p of allPanes())
            if (p !== from && p.note === from.note)
                p.refresh();
    }
    // The active pane changed (a click, the keys, a pane closed): the one left writes what waits, the one chosen reads
    // its note again if another pane changed it, and the window (title, list, context) follows
    property var lastPane: null
    onPaneChanged: {
        if (lastPane && lastPane !== pane && split.leaves.indexOf(lastPane) >= 0)
            lastPane.current.saveNow();
        lastPane = pane;
        if (!pane || split.leaves.length < 2)
            return;
        pane.refresh();
        problem = "";
        if (note !== "") {
            Fili.setUiState("note", note);
            const i = listed.findIndex(n => n.path === note);
            if (i >= 0)
                list.positionViewAtIndex(i, ListView.Contain);
        }
        Qt.callLater(publishContext);
        panesTimer.restart();
    }
    // A new pane beside `from` (right of it or below it) on the same note and view, with the keyboard
    function splitPane(from, dir) {
        if (!from || inView || inTrash)
            return null;
        from.current.saveNow();
        split.setActive(from);
        const n = makePane();
        split.insert(n, dir);
        if (from.note !== "")
            n.show(from.note, from.view);
        n.focusNote();
        return n;
    }
    // A note in a new pane at the right of the active one (Ctrl+click or middle click in the list)
    function openInPane(path) {
        if (inView || inTrash || !pane)
            return openNote(path);
        pane.current.saveNow();
        saveWhere(p => p === path);
        const n = makePane();
        split.insert(n, "right");
        if (!n.show(path, "blocks")) {
            problem = Fili.tr("This note could not be opened");
            return false;
        }
        problem = "";
        Fili.setUiState("note", path);
        n.focusNote();
        Qt.callLater(publishContext);
        panesTimer.restart();
        return true;
    }
    function closePane(v) {
        if (!v || split.leaves.length < 2)
            return false;
        v.current.saveNow();
        if (v.current.pending) {
            problem = Fili.tr("This note could not be saved: %1").replace("%1", v.current.error);
            return false;
        }
        if (toolsPane === v)
            toolsPane = null;
        split.remove(v);
        split.focusActive();
        panesTimer.restart();
        return true;
    }
    // Ctrl+W: the active pane when there are several, else the window
    function closeCurrent() {
        if (severalPanes)
            closePane(pane);
        else
            close();
    }
    // The pane whose editor gave a ticket (each counts from serial × 1000000)
    function paneOfTicket(ticket) {
        return allPanes().find(p => Math.floor(ticket / 1000000) === p.serial) || null;
    }
    // The pane whose tools show (the one under the pointer); kept while its pane is being moved
    property var toolsPane: null
    function hoverAt(x, y) {
        pointer = Qt.point(x, y);
        if (paneDrag !== null || paneTools.dragging)
            return;
        const at = x < 0 ? null : split.paneAt(x, y, false);
        toolsPane = at ? at.view : null;
    }
    // Panes moved with the mouse, by the grip of their tools: let go on a side of another pane, the two share its place;
    // in its middle, they exchange places. `paneDrag` is the pane carried (null: none), `dropAt` the target meanwhile
    property var paneDrag: null
    // Where the pointer was last seen over the panes (page coordinates)
    property point pointer: Qt.point(-1, -1)
    property var dropAt: null
    property point dragPoint: Qt.point(0, 0)
    function paneDropAt(v, x, y) {
        const p = split.mapFromItem(null, x, y);
        const at = split.paneAt(p.x, p.y, true);
        return at && at.view !== v ? { kind: "pane", view: at.view, side: at.side } : null;
    }
    function paneDragMoved(v, x, y) {
        paneDrag = v;
        dragPoint = Qt.point(x, y);
        dropAt = paneDropAt(v, x, y);
    }
    function paneDragCanceled() {
        paneDrag = null;
        dropAt = null;
    }
    function paneDragEnded(v) {
        const d = dropAt, out = dragPoint.x < 0 || dragPoint.y < 0 || dragPoint.x > width || dragPoint.y > height;
        paneDragCanceled();
        if (d)
            dropPane(v, d);
        else if (out && v.note !== "")
            takeOut(v);
        else
            split.focusActive();
    }
    // A pane let go outside the window: its note opens in a window of its own, and the pane goes (the only one stays)
    function takeOut(v) {
        v.current.saveNow();
        if (v.current.pending) {
            problem = Fili.tr("This note could not be saved: %1").replace("%1", v.current.error);
            return;
        }
        Fili.openInNewWindow(v.note);
        closePane(v);
    }
    function dropPane(v, d) {
        if (split.leaves.indexOf(v) < 0 || d.kind !== "pane")
            return;
        if (d.side === "middle")
            split.swapViews(v, d.view);
        else if (split.take(v))
            split.graft({ view: v }, d.view, d.side);
        panesTimer.restart();
    }
    // The panes (their notes, views, places and the active one) are kept in the state file and come back with the window;
    // one pane keeps nothing more than the note shown, as before
    function savePanes() {
        if (!pane || Fili.isNewWindow())
            return;
        Fili.setUiState("panes", split.leaves.length < 2 ? "" : JSON.stringify(split.saveTree((v, on) => {
            const leaf = { note: v.note, view: v.view };
            if (on)
                leaf.active = true;
            return leaf;
        })));
    }
    Timer {
        id: panesTimer
        interval: 500
        onTriggered: win.savePanes()
    }
    function restorePanes() {
        let saved = null;
        // A window opened by taking a pane out: one pane on that note, and the layout kept belongs to the first window
        if (!Fili.isNewWindow()) try { saved = JSON.parse(Fili.uiState("panes") || "null"); } catch (e) { saved = null; }
        const valid = n => n !== null && typeof n === "object" && (n.dir ? valid(n.a) && valid(n.b) : typeof n.note === "string");
        if (saved && saved.dir && valid(saved)) {
            split.loadTree(saved, leaf => {
                const p = makePane();
                if (leaf.note !== "" && leaf.note.endsWith(".md") && FiliMarkdown.stamp(leaf.note) !== "")
                    p.show(leaf.note, leaf.view === "source" ? "source" : "blocks");
                return p;
            });
        } else {
            split.start(makePane());
        }
        lastPane = pane;
    }

    // Shows a note; false when the one shown could not be written and stays. `travelling`: the history is already handled
    function openNote(path, travelling) {
        // From a view or the trash: back to the notes
        if (inView || inTrash)
            setFilter(folderOf(path));
        if (path === note)
            return true;
        current.saveNow();
        // Another pane on that note writes what waits first: this one reads it as it is on screen there
        if (!current.pending)
            saveWhere(p => p === path);
        if (current.pending || !editor.open(path)) {
            problem = Fili.tr("This note could not be saved: %1").replace("%1", current.error);
            return false;
        }
        problem = "";
        if (!travelling && note !== "") {
            pane.past = past.concat([note]).slice(-100);
            pane.ahead = [];
        }
        pane.note = path;
        pane.view = viewFor(editor, path, pane.view);
        pane.checkTodo();
        Fili.setUiState("note", path);
        panesTimer.restart();
        if (view === "source")
            source.open();
        editor.backlinks = path !== "" ? JSON.parse(vault.backlinks(path)) : [];
        const i = listed.findIndex(n => n.path === path);
        if (i >= 0)
            list.positionViewAtIndex(i, ListView.Contain);
        Qt.callLater(publishContext);
        return true;
    }
    // The answer of the vault to a note made or found: shows it
    function openAnswer(json) {
        const r = JSON.parse(json);
        if (r.error) {
            problem = r.error;
            return false;
        }
        reread();
        return openNote(r.path);
    }
    function newNote() {
        // In a view: a new row of it, filed and filled as its filters ask
        if (inView) {
            table.commit();
            if (openAnswer(vault.newInView(filter.slice(5)))) {
                showView("blocks");
                Qt.callLater(editor.focusTitle);
            }
            return;
        }
        current.saveNow();
        if (inTrash)
            setFilter("");
        if (query !== "") {
            search.text = "";
        }
        listFilter = "";
        if (filter.startsWith("tag:"))
            setFilter("");
        const folder = shownFolder;
        if (openAnswer(vault.create(folder))) {
            showView("blocks");
            Qt.callLater(editor.focusTitle);
        }
    }
    // A new to-do list: always in the folder of the lists (Tasks/ at the root of the vault, whatever folder is shown);
    // opened as a list, the keyboard on its task
    function newList(name) {
        current.saveNow();
        if (inView || inTrash || filter.startsWith("tag:") || (shownFolder !== "" && shownFolder !== tasksFolder))
            setFilter("");
        if (openAnswer(vault.newList(tasksFolder, name))) {
            if (view !== "list")
                showView("list");
            Qt.callLater(() => pane.list.focusFirst());
            return true;
        }
        return false;
    }
    function askNewList() {
        newListName.text = "";
        newListDialog.open();
        newListName.forceActiveFocus();
    }
    function openToday() {
        if (openAnswer(vault.daily()))
            Qt.callLater(() => current === editor && editor.focusBlock(editor.model.count - 1, -1));
    }
    function rename(name) {
        if (note === "")
            return;
        const old = note;
        if (!saveWhere(p => p === old))
            return;
        const r = JSON.parse(vault.renameNote(note, name));
        if (r.error) {
            problem = r.error;
            return;
        }
        problem = "";
        // Every pane on it, and the histories, follow the new name
        retarget(x => x === old ? r.path : x, null);
        // Links of the note to itself were rewritten in its file
        if (r.own)
            for (const p of allPanes())
                if (p.note === r.path)
                    p.refresh(true);
        if (r.failed > 0)
            problem = Fili.tr("Links not updated in %1 notes").replace("%1", r.failed);
        else if (r.updated > 0)
            notice = r.updated === 1 ? Fili.tr("Links updated in 1 note") : Fili.tr("Links updated in %1 notes").replace("%1", r.updated);
        Fili.setUiState("note", note);
        reread();
        Qt.callLater(publishContext);
    }
    function trash() {
        const path = note, name = noteName;
        const at = listed.findIndex(n => n.path === path);
        // Written first, so that the trash holds what is on screen (in every pane on it)
        if (!saveWhere(p => p === path))
            return;
        source.discard();
        editor.discard();
        pane.note = "";
        // The other panes on it are left empty, the histories forget it
        retarget(x => x === path ? "" : x, pane);
        const error = vault.trashNote(path);
        reread();
        if (error !== "") {
            problem = error;
            openNote(path);
            return;
        }
        notice = Fili.tr("Moved to the trash: %1").replace("%1", name);
        if (listed.length > 0)
            openNote(listed[Math.max(0, Math.min(at, listed.length - 1))].path);
        else
            Qt.callLater(publishContext);
    }
    // The note shown is pinned: from the folder, so that the menu says what it would do
    readonly property bool pinned: notes.some(n => n.path === note && n.pinned) || allPinned.indexOf(note) >= 0
    property var allPinned: []
    // The pinned notes, by title: the Favorites of the sidebar
    property var favorites: []
    // The to-do lists (bridge.rs lists_json), in the sidebar under Tasks
    property var todoLists: []
    function togglePin() {
        setPin(note, !pinned);
    }
    // Pins or unpins any note; the one shown writes what waits first. False when it could not be done
    function setPin(path, on) {
        if (!saveWhere(p => p === path))
            return false;
        const error = vault.setPinned(path, on);
        if (error !== "") {
            problem = error;
            return false;
        }
        refreshWhere(p => p === path);
        reread();
        return true;
    }
    function chooseTemplate(rest) {
        vault.refresh();
        const found = JSON.parse(vault.templates());
        const asked = found.find(t => t.title.toLowerCase() === rest.toLowerCase());
        if (asked) {
            fromTemplate(asked.path);
            return;
        }
        if (found.length === 0) {
            notice = Fili.tr("No template yet: put notes in the %1 folder").replace("%1", vault.templatesFolder());
            return;
        }
        const p = newButton.mapToItem(scene, 0, newButton.height + 2);
        templateMenu.open(p.x, headerShown ? p.y : FiliTheme.space3, found.map(t => ({ id: t.path, label: t.title })));
    }
    function fromTemplate(template) {
        current.saveNow();
        search.text = "";
        listFilter = "";
        if (filter.startsWith("tag:"))
            setFilter("");
        if (openAnswer(vault.fromTemplate(template, filter.startsWith("folder:") ? filter.slice(7) : ""))) {
            showView("blocks");
            Qt.callLater(editor.focusTitle);
        }
    }
    // A thought from `fili-notes capture`: what is on screen is written first, then read back with it
    function capture(thought) {
        if (!saveWhere(p => true))
            return { ok: false, error: problem };
        const r = JSON.parse(vault.capture(thought));
        if (r.error)
            return { ok: false, error: r.error };
        refreshWhere(p => true);
        reread();
        notice = Fili.tr("Added to today's note");
        return { ok: true };
    }

    // ---- Folders ---------------------------------------------------------------------------------------------------
    // A new folder, inside the one shown
    function askFolder() {
        folderName.text = "";
        folderDialog.parentFolder = filter.startsWith("folder:") ? filter.slice(7) : "";
        folderDialog.open();
        folderName.forceActiveFocus();
    }
    function createFolder(parent, name) {
        const r = JSON.parse(vault.createFolder(parent, name));
        if (r.error) {
            problem = r.error;
            return;
        }
        problem = "";
        reread();
        setFilter("folder:" + r.folder);
    }
    // The folder shown in the list, "" none
    readonly property string shownFolder: filter.startsWith("folder:") ? filter.slice(7) : ""
    function askRenameFolder() {
        renameFolderName.text = shownFolder.split("/").pop();
        renameFolderDialog.folder = shownFolder;
        renameFolderDialog.open();
        renameFolderName.forceActiveFocus();
        renameFolderName.selectAll();
    }
    function inside(path, folder) { return path.startsWith(vault.root() + "/" + folder + "/"); }
    function renameFolder(folder, name) {
        if (!saveWhere(p => inside(p, folder)))
            return;
        const shown = note;
        const r = JSON.parse(vault.renameFolder(folder, name));
        if (r.error) {
            problem = r.error;
            return;
        }
        problem = "";
        const moved = p => inside(p, folder) ? vault.root() + "/" + r.folder + p.slice(vault.root().length + 1 + folder.length) : p;
        // The other panes in the folder, and the histories, follow it; the active one opens its note again below
        retarget(moved, pane);
        if (shown !== "") {
            source.discard();
            editor.discard();
            pane.note = "";
        }
        filter = "folder:" + r.folder;
        reread();
        setFilter("folder:" + r.folder);
        if (shown !== "")
            openNote(moved(shown), true);
    }
    // To the trash with what it holds: Restore brings it back
    function trashFolder(folder) {
        if (!saveWhere(p => inside(p, folder)))
            return;
        const shown = note;
        if (shown !== "" && inside(shown, folder)) {
            source.discard();
            editor.discard();
            pane.note = "";
        }
        const error = vault.trashNote(vault.root() + "/" + folder);
        if (error === "") {
            retarget(p => inside(p, folder) ? "" : p, pane);
            notice = Fili.tr("Moved to the trash: %1").replace("%1", folder);
            setFilter("");
        }
        reread();
        problem = error;
        if (note === "" && listed.length > 0)
            openNote(listed[0].path);
    }

    // ---- Trash -----------------------------------------------------------------------------------------------------
    // Destroying is asked first: `id` "" for everything
    function askDestroy(id) {
        const entry = trashed.find(t => t.id === id);
        destroyDialog.entry = id;
        destroyDialog.title = id === "" ? Fili.tr("Empty the trash of this folder?") : Fili.tr("Delete “%1” permanently?").replace("%1", entry ? entry.title : "");
        destroyDialog.open();
    }
    function destroyThrown(id) {
        problem = id === "" ? vault.emptyTrash() : vault.deleteTrashed(id);
        reread();
        if (problem === "")
            notice = id === "" ? Fili.tr("Trash emptied") : Fili.tr("Deleted permanently");
    }

    // The right click menu of a row of the sidebar: of the list it shows, so that the commands act on it
    function sideMenu(p, filterShown, entries) {
        if (filterShown !== null)
            setFilter(filterShown);
        sidebarMenu.open(p.x, p.y, entries);
    }

    // The folders the note can go to, as a menu in the middle of the window
    function chooseFolder() {
        const root = Fili.tr("Notes (no folder)");
        const entries = [{ id: "/", label: root }].concat(folders.map(f => ({ id: "/" + f.name, label: f.name })));
        folderMenu.open(Math.round(width / 2 - 110), toolbar.height + 8, entries);
    }
    // Moves a note (the one shown by default) into `folder` ("" the root), never over another note: its new path, or ""
    function moveNote(folder, path) {
        const from = path === undefined ? note : path, shown = from === note;
        if (!saveWhere(p => p === from))
            return "";
        const r = JSON.parse(vault.moveNote(from, folder));
        if (r.error) {
            problem = r.error;
            return "";
        }
        problem = "";
        retarget(p => p === from ? r.path : p, shown ? pane : null);
        if (shown)
            pane.note = "";
        reread();
        if (shown)
            openNote(r.path, true);
        notice = folder === "" ? Fili.tr("Moved out of its folder") : Fili.tr("Moved to %1").replace("%1", folder);
        return r.path;
    }
    // A note dragged from the list: its path while it is carried, what dropping it did, to undo it with Ctrl+Z
    property string draggedNote: ""
    property var lastDrop: null
    function noteFolder(path) {
        const f = folderOf(path);
        return f === "" ? "" : f.slice(7);
    }
    // `target` is a folder ("" the root) or "favorites"
    function dropNote(drop, target) {
        const path = drop.getDataAsString("text/x-carnet-note") || draggedNote;
        draggedNote = "";
        if (path === "")
            return;
        if (target === "favorites") {
            if (!allPinned.includes(path) && setPin(path, true)) {
                lastDrop = { pinned: path };
                notice = Fili.tr("Added to Favorites (Ctrl+Z to undo)");
            }
        } else if (noteFolder(path) !== target) {
            const was = noteFolder(path), to = moveNote(target, path);
            if (to !== "") {
                lastDrop = { path: to, folder: was };
                notice += " " + Fili.tr("(Ctrl+Z to undo)");
            }
        }
        list.forceActiveFocus();
    }
    // A row of the list clicked, at `x`, `y` of the window. Not in the row's own handler: taking the focus writes the title
    // being edited, which renames that note and rebuilds the list; the row is destroyed and its handler can't go on.
    function noteClicked(entry, button, modifiers, x, y) {
        // Ctrl+click or middle click: in a new pane at the right of the active one
        if (button === Qt.MiddleButton || button === Qt.LeftButton && (modifiers & Qt.ControlModifier)) {
            openInPane(entry.path);
            return;
        }
        const shown = entry.path === note;
        list.forceActiveFocus();
        // The note shown may just have been renamed: its row held the old path
        if (openNote(shown ? note : entry.path) && button === Qt.RightButton)
            noteMenu.open(x, y, [
                { id: "toggle-pin", label: entry.pinned ? Fili.tr("Unpin") : Fili.tr("Pin"), hint: "Ctrl+Shift+P" },
                { id: "rename-note", label: Fili.tr("Rename"), hint: "F2" },
                { id: "move-note", label: Fili.tr("Move to Folder…") },
                { id: "export", label: Fili.tr("Export…") },
                { id: "print", label: Fili.tr("Print…"), hint: "Ctrl+P" },
                { id: "share", label: Fili.tr("Share…") },
                { separator: true },
                { id: "trash-note", label: Fili.tr("Move to Trash"), hint: Fili.tr("Del"), danger: true }
            ]);
    }
    // The image of a note being dragged, under the pointer (the drag of a MouseArea moves it late by its threshold,
    // which would drop it a word too early)
    function carryNote(area, mouse, title) {
        const p = area.mapToItem(scene, mouse.x, mouse.y);
        noteGhost.x = p.x + 8;
        noteGhost.y = p.y + 4;
        if (title !== undefined)
            noteGhost.title = title;
    }
    // A note dropped on the text of the open one: a link to it there
    function linkDropped(drop, ticket, into) {
        const path = drop.getDataAsString("text/x-carnet-note") || draggedNote;
        draggedNote = "";
        const link = path !== "" ? vault.linkTo(path) : "";
        if (link !== "")
            into.insertAt(ticket, link);
    }
    function undoDrop() {
        const d = lastDrop;
        lastDrop = null;
        if (!d)
            return;
        if (d.pinned !== undefined)
            setPin(d.pinned, false);
        else
            moveNote(d.folder, d.path);
    }

    // ---- Views -----------------------------------------------------------------------------------------------------
    // The filter of the sidebar for the folder of a note ("" at the root)
    function folderOf(path) {
        const rel = path.slice(vault.root().length + 1), at = rel.lastIndexOf("/");
        return at < 0 ? "" : "folder:" + rel.slice(0, at);
    }
    readonly property string viewRel: inView ? filter.slice(5) : ""
    function viewName(rel) { return rel.split("/").pop().replace(/\.base$/, ""); }
    // The filters a view of the list shown starts with
    function filtersOfList() {
        return {
            folders: filter.startsWith("folder:") ? [filter.slice(7)] : [],
            tags: filter.startsWith("tag:") ? [filter.slice(4)] : [],
            conditions: []
        };
    }
    // The dialog of a view: a new one (`rel` empty) or the filters of one
    function showViewDialog(rel) {
        table.commit();
        current.saveNow();
        let filters = filtersOfList();
        if (rel !== "") {
            const r = JSON.parse(vault.viewDef(rel));
            if (r.error || !r.editable) {
                problem = r.error || Fili.tr("This view was made elsewhere: change it there");
                return;
            }
            filters = r.def;
        }
        problem = "";
        viewDialog.folderNames = folders.map(f => f.name);
        viewDialog.tagNames = tags.map(t => t.name);
        viewDialog.propertyNames = JSON.parse(vault.properties());
        viewDialog.show(rel, rel === "" ? "" : viewName(rel), filters);
    }
    function saveView(rel, name, def) {
        const r = JSON.parse(vault.saveView(rel, name, def));
        if (r.error) {
            problem = r.error;
            return false;
        }
        problem = "";
        // The view may have another file now
        if (rel !== "" && filter === "view:" + rel)
            filter = "view:" + r.view;
        reread();
        setFilter("view:" + r.view);
        return true;
    }
    function trashView(rel) {
        problem = vault.trashNote(vault.root() + "/" + rel);
        reread();
    }
    // A note or a view of the trash put back where it was
    function restore(id) {
        const r = JSON.parse(vault.restore(id));
        problem = r.error || "";
        if (!r.error)
            notice = Fili.tr("Restored: %1").replace("%1", r.path.slice(vault.root().length + 1));
        reread();
    }
    function tableSort(column) { table.sort(column); }
    function filterView(conditions) {
        problem = vault.filterView(viewRel, JSON.stringify(conditions));
        if (problem === "")
            readTable();
    }
    function setItems(path, key, items) {
        problem = vault.setItems(path, key, JSON.stringify(items));
        cellWritten(path);
    }
    function arrange(order, sort, descending) {
        problem = vault.arrangeView(viewRel, JSON.stringify(order), sort, descending);
        if (problem === "")
            readTable();
    }
    function setCell(path, key, kind, value) {
        problem = vault.setProperty(path, key, kind, value);
        cellWritten(path);
    }
    function cellWritten(path) {
        // The note of an editor, changed under it: read again
        refreshWhere(p => p === path);
        tags = JSON.parse(vault.tags());
        readSchema();
        if (inView)
            readTable();
    }
    function askColumns() {
        table.commit();
        if (!tableData.editable) {
            problem = Fili.tr("This view was made elsewhere: change it there");
            return;
        }
        const shown = tableData.columns.slice();
        // The dates of the files come before the properties: the list shows ten rows, the rest is scrolled
        const others = ["file.ctime", "file.mtime"].concat(JSON.parse(vault.properties())).filter(p => shown.indexOf(p) < 0);
        columnsDialog.names = shown.concat(others);
        columnsDialog.shown = shown;
        columnsDialog.open();
    }
    FiliPropertyTypes { id: propertyTypes }
    function columnEntries(column) {
        const i = tableData.columns.indexOf(column), on = tableData.editable;
        const own = !column.startsWith("file.") && column !== "tags" && column !== "aliases";
        const type = table.typeOf(column);
        return [
            { id: "asc:" + column, label: Fili.tr("Sort Ascending"), iconName: "chevron-up" },
            { id: "desc:" + column, label: Fili.tr("Sort Descending"), iconName: "chevron-down" },
            { id: "filter:" + column, label: Fili.tr("Filter"), iconName: "filter", enabled: on && column !== "file.mtime" && column !== "file.ctime" },
            { id: "type", label: Fili.tr("Property Type"), iconName: propertyTypes.of(type).icon, enabled: own,
              children: own ? propertyTypes.all.map(t => ({ id: "type:" + t.id + ":" + column, label: t.label, iconName: t.icon, checked: t.id === type })) : undefined },
            { separator: true },
            { id: "left:" + column, label: Fili.tr("Move Column Left"), enabled: on && i > 0 },
            { id: "right:" + column, label: Fili.tr("Move Column Right"), enabled: on && i < tableData.columns.length - 1 },
            { id: "hide:" + column, label: Fili.tr("Hide Column"), enabled: on && column !== "file.name" },
            { separator: true },
            { id: "columns", label: Fili.tr("Columns…"), enabled: on }
        ];
    }

    // ---- Export and share ------------------------------------------------------------------------------------------
    function exportNote(dest, replace) {
        current.saveNow();
        const error = Fili.exportNote(note, dest, replace === true);
        problem = error === "" ? "" : Fili.tr("Not exported: %1").replace("%1", error);
        if (error === "")
            notice = Fili.tr("Exported to %1").replace("%1", dest.split("/").pop());
    }
    function askExport() {
        current.saveNow();
        const folder = note.slice(0, note.lastIndexOf("/"));
        exportDialog.currentFolder = "file://" + encodeURI(folder);
        exportDialog.selectedFile = "file://" + encodeURI(folder + "/" + noteName + ".html").replace(/#/g, "%23");
        exportDialog.open();
    }
    function printNote() {
        current.saveNow();
        const error = Fili.printNote(note);
        problem = error === "" ? "" : Fili.tr("Not printed: %1").replace("%1", error);
    }
    function shareNote() {
        current.saveNow();
        if (!current.pending)
            shareSheet.open([note]);
    }

    // A reminder in Agenda from the dated line the cursor is in
    function remind() {
        if (remindTask(editor, editor.current))
            return;
        const line = editor.datedLine();
        if (!line) {
            notice = Fili.tr("Put the cursor in a line with a date, such as 2026-12-10 14:00");
            return;
        }
        const error = Fili.addReminder(line.day + " " + line.time, line.title || noteName, "Carnet: [[" + noteName + "]]", note);
        if (error !== "")
            problem = error;
        else
            notice = Fili.tr("Reminder added in Agenda: %1").replace("%1", line.day + " " + line.time);
    }

    // A reminder for a task with a due date (block `i` of `ed`), at 09:00 that day; false when it is not one
    function remindTask(ed, i) {
        const b = i >= 0 && i < ed.model.count ? ed.model.get(i) : null;
        const f = b && b.kind === "todo" ? JSON.parse(Fili.taskFields(b.text)) : null;
        if (!f || f.due === "")
            return false;
        const name = ed.path.split("/").pop().replace(/\.md$/, "");
        const error = Fili.addReminder(f.due + " 09:00", f.description || name, "Carnet: [[" + name + "]]", ed.path);
        if (error !== "")
            problem = error;
        else
            notice = Fili.tr("Reminder added in Agenda: %1").replace("%1", f.due + " 09:00");
        return true;
    }
    // The due date of the block the cursor is in, chosen on a calendar
    function askDue() {
        if (view === "list") {
            const i = pane.list.currentIndex();
            if (i >= 0)
                duePicker.ask(editor, i, pane.list.pointOf(i));
            return;
        }
        showView("blocks");
        duePicker.ask(editor, Math.max(0, editor.current), null);
    }
    // The menu of a task of a list view: due date, priority, reminder, delete
    function todoMenu(ed, i, at) {
        if (i < 0)
            return;
        const p = scene.mapFromItem(null, at.x, at.y);
        const f = JSON.parse(Fili.taskFields(ed.model.get(i).text));
        todoMenu_.target = ed;
        todoMenu_.uid = ed.model.get(i).uid;
        todoMenu_.at = at;
        const pr = (id, label) => ({ id: "priority:" + id, label: label, checked: f.priority === id });
        todoMenu_.open(p.x, p.y, [
            { id: "due", label: Fili.tr("Due Date…"), hint: "Ctrl+Shift+T" },
            { id: "priority", label: Fili.tr("Priority"), children: [
                pr("highest", Fili.tr("Highest")), pr("high", Fili.tr("High")), pr("medium", Fili.tr("Medium")),
                pr("low", Fili.tr("Low")), pr("lowest", Fili.tr("Lowest")), pr("", Fili.tr("None"))] },
            { id: "remind", label: Fili.tr("Add Reminder"), enabled: f.due !== "" && !ed.model.get(i).checked },
            { separator: true },
            { id: "delete", label: Fili.tr("Delete Task"), danger: true }
        ]);
    }

    function step(n) {
        if (listed.length === 0)
            return;
        const at = listed.findIndex(x => x.path === note);
        openNote(listed[Math.max(0, Math.min(listed.length - 1, at < 0 ? 0 : at + n))].path);
    }
    // A to-do list: a note with `type: todo` in its front matter (the first block of its editor)
    function isTodo(ed) {
        return ed.model.count > 0 && ed.model.get(0).kind === "front" && Fili.isListFront(ed.model.get(0).text);
    }
    // The to-do lists the user chose to see as text (View > Show as Text), kept with the window
    property var asText: { try { return JSON.parse(Fili.uiState("asText") || "[]"); } catch (e) { return []; } }
    function setAsText(path, on) {
        const l = asText.filter(p => p !== path);
        if (on)
            l.push(path);
        asText = l.slice(-200);
        Fili.setUiState("asText", JSON.stringify(asText));
    }
    // The view a note opens in: its Markdown source stays the source, a to-do list is a list unless shown as text
    function viewFor(ed, path, v) {
        if (v === "source")
            return "source";
        return isTodo(ed) && asText.indexOf(path) < 0 ? "list" : "blocks";
    }
    function toggleList() {
        if (view === "list") {
            setAsText(note, true);
            showView("blocks");
        } else {
            setAsText(note, false);
            showView("list");
        }
        pane.focusNote();
    }
    function showView(v) {
        if (v === view)
            return;
        current.saveNow();
        if (current.pending)
            return;
        pane.view = v;
        if (v === "source")
            source.open();
        else
            editor.reload();
        panesTimer.restart();
    }
    function when(seconds) {
        const d = new Date(seconds * 1000), now = new Date();
        if (d.toDateString() === now.toDateString())
            return Qt.formatTime(d, "HH:mm");
        return Qt.formatDate(d, d.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy");
    }

    function publishContext() {
        Fili.publishContext(JSON.stringify({ note: note, title: noteName, filter: filter, query: query }));
    }
    // A file that is not a note (a settings file handed over by xdg-open): said in the footer, never ignored
    function refuse(path) {
        problem = Fili.tr("Carnet only edits Markdown notes, it cannot open %1").replace("%1", path.split("/").pop());
    }
    Component.onDestruction: Fili.publishContext("")
    Component.onCompleted: {
        loadCharts();
        loadBoards();
        restorePanes();
        rescan();
        const asked = Fili.startFile(), last = Fili.uiState("note");
        const refused = asked !== "" && !asked.endsWith(".md");
        if (asked !== "" && !refused)
            openNote(asked);
        // (Panes kept from the last time already show their notes)
        else if (note === "" && notes.some(n => n.path === last))
            openNote(last);
        else if (note === "" && notes.length > 0)
            openNote(notes[0].path);
        // Said last: opening the note shown instead clears the footer
        if (refused)
            refuse(asked);
        if (asked !== "" && Fili.startAtEnd())
            Qt.callLater(() => editor.focusBlock(editor.model.count - 1, -1));
        startView(Qt.application.arguments);
        publishContext();
    }

    // `fili-notes --tasks` (the Tasks entry of the launcher): straight to the Tasks view. A window already open gets
    // the action show-tasks through ctl instead (main.rs)
    function startView(args) {
        if (args.indexOf("--tasks") >= 0)
            runAction("show-tasks");
    }

    // `fili-notes --shot FILE`: draws the window into a PNG and quits (documentation, tests without a screen)
    Timer {
        readonly property var args: Qt.application.arguments
        readonly property int at: args.indexOf("--shot")
        interval: 2000
        running: at >= 0 && at + 1 < args.length
        onTriggered: scene.grabToImage(r => { r.saveToFile(args[at + 1]); Qt.quit(); })
    }

    Connections {
        target: Fili
        function onThemeChanged() {
            win.showHeader = Fili.header();
            win.showFooter = Fili.footer();
            win.attentionOn = Fili.attention();
        }
    }

    function taskMenu(task, at) {
        const p = scene.mapFromItem(null, at.x, at.y);
        taskMenu_.task = task;
        taskMenu_.open(p.x, p.y, [
            { id: "open", label: Fili.tr("Open Note") },
            { id: "due", label: Fili.tr("Due Date…"), hint: "Ctrl+Shift+T" },
            { separator: true },
            { id: "agenda", label: Fili.tr("Show in Agenda"), enabled: task.due !== "" },
            { id: "remind", label: Fili.tr("Add Reminder"), enabled: task.due !== "" && !task.done }
        ]);
    }
    // The pointer over the panes, in window coordinates
    function pointerInWindow() { return page.mapToItem(null, pointer.x, pointer.y); }

    // ---- Commands: the menu of the fili-bar and the assistant (fili-notes ctl) ------------------------------------
    readonly property var actions: ({
        "about": { on: () => true, run: () => aboutCard.show() },
        "settings": { on: () => true, run: () => Fili.openSettings() },
        "new-note": { on: () => true, run: () => win.newNote() },
        "today": { on: () => true, run: () => win.openToday() },
        "rename-note": { on: () => win.has(), run: rest => { if (rest !== "") { win.rename(rest); return; } win.showView("blocks"); editor.focusTitle(); } },
        "remind": { on: () => win.has() && win.view !== "source", run: () => win.view === "list" ? win.remindTask(editor, win.pane.list.currentIndex()) : win.remind() },
        "insert-table": { on: () => win.has(), run: () => { win.showView("blocks"); editor.insertTable(Math.max(0, editor.current)); } },
        "add-property": { on: () => win.has(), run: () => { win.showView("blocks"); editor.addProperty(); } },
        "toggle-pin": { on: () => win.has(), run: () => win.togglePin() },
        "new-from-template": { on: () => true, run: rest => win.chooseTemplate(rest) },
        "capture": { on: () => true, run: () => Fili.openCapture() },
        "new-view": { on: () => true, run: rest => rest !== "" ? win.saveView("", rest, JSON.stringify(win.filtersOfList())) : win.showViewDialog("") },
        "edit-view": { on: () => win.inView, run: () => win.showViewDialog(win.viewRel) },
        "view-columns": { on: () => win.inView, run: () => win.askColumns() },
        "trash-view": { on: () => win.inView, run: () => win.trashView(win.viewRel) },
        "new-folder": { on: () => true, run: rest => rest !== "" ? win.createFolder("", rest) : win.askFolder() },
        "rename-folder": { on: () => win.shownFolder !== "", run: rest => rest !== "" ? win.renameFolder(win.shownFolder, rest) : win.askRenameFolder() },
        "open-folder": { on: () => true, run: () => Fili.openPath(vault.root() + (win.shownFolder !== "" ? "/" + win.shownFolder : "")) },
        "trash-folder": { on: () => win.shownFolder !== "", run: () => win.trashFolder(win.shownFolder) },
        "add-filter": { on: () => win.inView && win.tableData.editable, run: rest => rest !== "" ? table.addFilter(rest) : table.pickFilter() },
        "empty-trash": { on: () => win.trashed.length > 0, run: () => win.askDestroy("") },
        "delete-forever": { on: () => win.inTrash && trashView_.chosen !== "", run: () => win.askDestroy(trashView_.chosen) },
        "move-note": { on: () => win.has(), run: () => win.chooseFolder() },
        "export": { on: () => win.has(), run: rest => rest !== "" ? win.exportNote(rest) : win.askExport() },
        "print": { on: () => win.has(), run: () => win.printNote() },
        "share": { on: () => win.has(), run: () => win.shareNote() },
        "turn-text": { on: () => win.has() && win.view === "blocks", run: () => editor.turnInto("text") },
        "turn-h1": { on: () => win.has() && win.view === "blocks", run: () => editor.turnInto("h1") },
        "turn-h2": { on: () => win.has() && win.view === "blocks", run: () => editor.turnInto("h2") },
        "turn-h3": { on: () => win.has() && win.view === "blocks", run: () => editor.turnInto("h3") },
        "turn-bullet": { on: () => win.has() && win.view === "blocks", run: () => editor.turnInto("bullet") },
        "turn-number": { on: () => win.has() && win.view === "blocks", run: () => editor.turnInto("number") },
        "turn-todo": { on: () => win.has() && win.view === "blocks", run: () => editor.turnInto("todo") },
        "turn-quote": { on: () => win.has() && win.view === "blocks", run: () => editor.turnInto("quote") },
        "turn-callout": { on: () => win.has() && win.view === "blocks", run: () => editor.turnInto("callout") },
        "turn-code": { on: () => win.has() && win.view === "blocks", run: () => editor.turnInto("code") },
        "trash-note": { on: () => win.has(), run: () => win.trash() },
        "show-trash": { on: () => true, run: () => win.setFilter("trash") },
        "show-tasks": { on: () => true, run: rest => {
            const l = win.todoLists.find(l => l.path === rest || l.title.toLowerCase() === rest.toLowerCase());
            tasksView_.setList(l ? l.path : "", l ? l.title : "");
            win.setFilter("tasks");
        } },
        "due-date": { on: () => win.has() && win.view !== "source", run: () => win.askDue() },
        "toggle-list": { on: () => win.has() && win.view !== "source" && win.pane.todoNote, run: () => win.toggleList() },
        "new-list": { on: () => true, run: rest => rest !== "" ? win.newList(rest) : win.askNewList() },
        "restore-note": { on: () => win.inTrash && trashView_.chosen !== "", run: () => win.restore(trashView_.chosen) },
        "search": { on: () => true, run: rest => { win.searching = true; search.text = rest || search.text; search.focusField(); } },
        "filter": { on: () => win.listShown && !win.inView && !win.inTrash && !win.inTasks, run: rest => { if (rest !== "") win.listFilter = rest; listFilterField.focusField(); } },
        "tour": { on: () => true, run: () => { search.text = ""; win.setFilter(""); win.openAnswer(vault.tour()); } },
        "refresh": { on: () => true, run: () => { win.refreshWhere(p => true); win.rescan(); } },
        "show-all": { on: () => true, run: () => win.setFilter("") },
        "next-note": { on: () => !win.inTrash && win.listed.length > 0, run: () => win.step(1) },
        "previous-note": { on: () => !win.inTrash && win.listed.length > 0, run: () => win.step(-1) },
        "back": { on: () => win.past.length > 0, run: () => win.travel(-1) },
        "forward": { on: () => win.ahead.length > 0, run: () => win.travel(1) },
        "toggle-source": { on: () => win.has(), run: () => win.showView(win.view === "source" ? win.viewFor(win.editor, win.note, "blocks") : "source") },
        "split-right": { on: () => !win.inView && !win.inTrash, run: () => win.splitPane(win.pane, "right") },
        "split-down": { on: () => !win.inView && !win.inTrash, run: () => win.splitPane(win.pane, "down") },
        "close-pane": { on: () => win.severalPanes, run: () => win.closePane(win.pane) },
        "zoom-pane": { on: () => win.severalPanes, run: () => split.toggleZoom() },
        "pane-left": { on: () => win.severalPanes, run: () => split.focusTowards("left") },
        "pane-right": { on: () => win.severalPanes, run: () => split.focusTowards("right") },
        "pane-up": { on: () => win.severalPanes, run: () => split.focusTowards("up") },
        "pane-down": { on: () => win.severalPanes, run: () => split.focusTowards("down") },
        "undo": { on: () => win.lastDrop !== null && list.activeFocus || win.has() && win.view !== "source", run: () => win.lastDrop !== null && list.activeFocus ? win.undoDrop() : win.view === "list" ? win.pane.list.undo(false) : editor.undo() },
        "redo": { on: () => win.has() && win.view !== "source", run: () => win.view === "list" ? win.pane.list.undo(true) : editor.redo() },
        "add-link": { on: () => win.writing, run: () => editor.addLink() },
        "bold": { on: () => win.writing, run: () => editor.format("**") },
        "italic": { on: () => win.writing, run: () => editor.format("_") },
        "code": { on: () => win.writing, run: () => editor.format("`") },
        "text-colour": { on: () => win.writing, run: () => editor.openLookMenu("colour") },
        "text-style": { on: () => win.writing, run: () => editor.openLookMenu("style") },
        "block-layout": { on: () => win.has() && win.view === "blocks", run: () => editor.openLookMenu("layout") },
        "move-up": { on: () => win.has() && win.view === "blocks", run: () => editor.moveCurrent(-1) },
        "move-down": { on: () => win.has() && win.view === "blocks", run: () => editor.moveCurrent(1) },
        "float-left": { on: () => win.has() && win.view === "blocks", run: () => editor.floatCurrent("left") },
        "float-right": { on: () => win.has() && win.view === "blocks", run: () => editor.floatCurrent("right") },
        "float-none": { on: () => win.has() && win.view === "blocks", run: () => editor.floatCurrent("none") },
        "duplicate-block": { on: () => win.has() && win.view === "blocks", run: () => editor.duplicateCurrent() },
        "toggle-sidebar": { on: () => true, run: () => sideState.toggle() },
        "toggle-header": { on: () => true, run: () => win.showHeader = !win.showHeader },
        "toggle-footer": { on: () => true, run: () => win.showFooter = !win.showFooter },
        "attention": { on: () => true, run: () => win.attend("") },
        "attention-clear": { on: () => win.attentionText !== "", run: () => win.attentionText = "" },
        "debug": { on: () => true, run: () => debug.open = !debug.open },
        "toggle-window-buttons": { on: () => true, run: () => { win.windowButtons = !win.windowButtons; Fili.setWindowButtons(win.windowButtons); } },
        "window-actions": { on: () => win.windowButtons, run: () => windowPanel.visible ? windowPanel.close() : windowPanel.open() },
        "close": { on: () => true, run: () => win.closeCurrent() }
    })
    // `ctl toggle-task LINE FILE`: the task on that line of the note (as `ctl tasks` lists it) ticked or unticked
    function toggleTaskAt(arg) {
        const m = arg.match(/^(\d+) (.+)$/);
        if (!m)
            return { ok: false, error: "usage: toggle-task LINE FILE" };
        saveWhere(p => p === m[2]);
        rescan();
        const t = JSON.parse(vault.tasks("", "", true)).find(t => t.path === m[2] && t.line === +m[1]);
        if (!t)
            return { ok: false, error: "no task on line " + m[1] + " of " + m[2] };
        return tasksView_.toggle(t, !t.done) ? { ok: true, done: !t.done } : { ok: false, error: problem };
    }
    // The list named at the start of `words` (its title, the longest that fits, any case): {list, rest}, null when none
    function listNamed(words) {
        const w = words.trim(), lower = w.toLowerCase();
        let best = null;
        for (const l of todoLists) {
            const t = l.title.toLowerCase();
            if ((lower === t || lower.startsWith(t + " ")) && (!best || t.length > best.list.title.length))
                best = { list: l, rest: w.slice(t.length).trim() };
        }
        return best;
    }
    // `ctl tasks [--all] [--list NAME] [QUERY]`
    function tasksAnswer(arg) {
        let rest = arg.trim(), all = false, list = "";
        saveWhere(() => true);
        rescan();
        for (;;) {
            if (rest === "--all" || rest.startsWith("--all ")) {
                all = true;
                rest = rest.slice(5).trim();
            } else if (rest.startsWith("--list ")) {
                const found = listNamed(rest.slice(7));
                if (!found)
                    return { ok: false, error: "no list named so (fili-notes ctl lists lists them)" };
                list = found.list.path;
                rest = found.rest;
            } else {
                break;
            }
        }
        return { ok: true, tasks: JSON.parse(vault.tasks(rest, list, all)) };
    }
    // `ctl add-task LIST TEXT [--due YYYY-MM-DD]`: through the editor that has the list open, else in its file
    function addTaskTo(arg) {
        let words = arg, due = "";
        const m = words.match(/\s--due\s+(\S+)\s*$/);
        if (m) {
            due = m[1];
            words = words.slice(0, m.index);
        }
        if (due !== "" && !/^\d{4}-\d{2}-\d{2}$/.test(due))
            return { ok: false, error: "a due date is written YYYY-MM-DD" };
        rescan();
        const found = listNamed(words);
        if (!found || found.rest === "")
            return { ok: false, error: "usage: add-task LIST TEXT [--due YYYY-MM-DD] (fili-notes ctl lists names the lists)" };
        const text = due !== "" ? Fili.taskWithDate(found.rest, "due", due) : found.rest;
        const p = allPanes().find(p => p.note === found.list.path);
        if (p) {
            const ed = p.editor;
            let end = ed.model.count;
            // At the end of the tasks before the first heading, like `tasks.rs append` does at the end of the file
            const nb = ed.blank("todo");
            nb.text = text;
            if (end > 0 && ed.model.get(end - 1).blanks > 0 && ed.isList(end - 1)) {
                nb.blanks = ed.model.get(end - 1).blanks;
                ed.model.setProperty(end - 1, "blanks", 0);
            } else if (end > 0 && !ed.isList(end - 1) && ed.model.get(end - 1).kind !== "front") {
                nb.blanks = Math.max(0, ed.model.get(end - 1).blanks);
                ed.model.setProperty(end - 1, "blanks", Math.max(1, ed.model.get(end - 1).blanks));
            }
            ed.model.insert(end, nb);
            ed.changed("struct", end);
            ed.saveNow();
            rescan();
            return { ok: true, path: found.list.path };
        }
        const error = vault.appendTask(found.list.path, found.rest, due);
        reread();
        return error === "" ? { ok: true, path: found.list.path } : { ok: false, error: error };
    }
    function runAction(name, rest) {
        const a = actions[name];
        if (!a)
            return { ok: false, error: "unknown action: " + name + " (fili-notes ctl actions lists them)" };
        if (aboutCard.visible && !["about", "debug", "close"].includes(name))
            return { ok: false, error: "a dialog is open: " + name };
        if (!a.on())
            return { ok: false, error: "action disabled now: " + name };
        a.run(rest || "");
        return { ok: true };
    }
    Connections {
        target: Fili
        function onCommand(id, verb, arg) {
            let answer;
            if (verb === "action")
                answer = win.runAction(arg.split(" ")[0], arg.split(" ").slice(1).join(" "));
            else if (verb === "actions")
                answer = { ok: true, actions: Object.keys(win.actions).map(n => ({ name: n, enabled: win.actions[n].on() })) };
            else if (verb === "state")
                answer = { ok: true, vault: vault.root(), note: win.note, filter: win.filter, query: win.query, listFilter: win.listFilter, view: win.view, shown: win.listed.length, total: win.total,
                           panes: win.allPanes().map(p => ({ note: p.note, view: p.view, active: p === win.pane })), zoomed: split.zoomed !== null };
            else if (verb === "capture") {
                // JSON from `fili-notes capture` (it keeps the lines), plain words from `ctl capture`
                let thought = arg;
                try { const t = JSON.parse(arg); if (typeof t === "string") thought = t; } catch (e) {}
                answer = win.capture(thought);
            } else if (verb === "open") {
                win.current.saveNow();
                win.rescan();
                if (!arg.endsWith(".md"))
                    win.refuse(arg);
                answer = arg.endsWith(".md") && FiliMarkdown.stamp(arg) !== "" && win.openNote(arg) ? { ok: true } : { ok: false, error: "not a note that can be opened: " + arg };
            } else if (verb === "tasks") {
                answer = win.tasksAnswer(arg);
            } else if (verb === "lists") {
                win.saveWhere(() => true);
                win.rescan();
                answer = { ok: true, lists: win.todoLists };
            } else if (verb === "new-list") {
                answer = arg.trim() === "" ? { ok: false, error: "usage: new-list NAME" }
                       : win.newList(arg.trim()) ? { ok: true, path: win.note } : { ok: false, error: win.problem };
            } else if (verb === "add-task") {
                answer = win.addTaskTo(arg);
            } else if (verb === "toggle-task") {
                answer = win.toggleTaskAt(arg);
            } else
                answer = { ok: false, error: "unknown command: " + verb };
            Fili.reply(id, JSON.stringify(answer));
        }
    }

    // ---- Shortcuts -------------------------------------------------------------------------------------------------
    // Text is being written somewhere: its own keys come first (Ctrl+B is bold in a block)
    readonly property bool typing: activeFocusItem !== null && activeFocusItem.cursorPosition !== undefined
    Shortcut { sequence: "Ctrl+W"; onActivated: win.runAction("close") }
    Shortcut { sequence: "Ctrl+Q"; onActivated: win.close() }
    Shortcut { sequence: "Ctrl+N"; onActivated: win.runAction("new-note") }
    Shortcut { sequence: "Ctrl+Alt+N"; onActivated: win.runAction("new-list") }
    Shortcut { sequence: "Ctrl+Shift+K"; onActivated: win.runAction("toggle-list") }
    Shortcut { sequence: "Ctrl+P"; onActivated: win.runAction("print") }
    Shortcut { sequence: "Ctrl+T"; onActivated: win.runAction("today") }
    Shortcut { sequence: "Ctrl+Shift+N"; onActivated: win.runAction("new-from-template") }
    Shortcut { sequence: "Ctrl+Shift+R"; onActivated: win.runAction("remind") }
    Shortcut { sequence: "Ctrl+;"; onActivated: win.runAction("add-property") }
    Shortcut { sequence: "Ctrl+Shift+P"; onActivated: win.runAction("toggle-pin") }
    Shortcut { sequence: "F2"; onActivated: win.runAction("rename-note") }
    Shortcut { sequence: "Delete"; enabled: list.activeFocus; onActivated: win.runAction("trash-note") }
    Shortcut { sequence: "Ctrl+Z"; enabled: list.activeFocus && win.lastDrop !== null; onActivated: win.undoDrop() }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.runAction("search") }
    Shortcut { sequence: "Ctrl+Shift+F"; onActivated: win.runAction("filter") }
    Shortcut { sequence: "F5"; onActivated: win.runAction("refresh") }
    Shortcut { sequence: "Ctrl+1"; onActivated: win.runAction("show-all") }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.runAction("show-tasks") }
    Shortcut { sequence: "Ctrl+Shift+T"; onActivated: win.runAction("due-date") }
    Shortcut { sequence: "Alt+Left"; onActivated: win.runAction("back") }
    Shortcut { sequence: "Alt+Right"; onActivated: win.runAction("forward") }
    Shortcut { sequence: "Alt+Down"; onActivated: win.runAction("next-note") }
    Shortcut { sequence: "Alt+Up"; onActivated: win.runAction("previous-note") }
    Shortcut { sequence: "Ctrl+Shift+E"; onActivated: win.runAction("toggle-source") }
    Shortcut { sequence: "Ctrl+Shift+D"; onActivated: win.runAction("split-right") }
    Shortcut { sequence: "Ctrl+Shift+Return"; onActivated: win.runAction("zoom-pane") }
    Shortcut { sequence: "Ctrl+Alt+Left"; onActivated: win.runAction("pane-left") }
    Shortcut { sequence: "Ctrl+Alt+Right"; onActivated: win.runAction("pane-right") }
    Shortcut { sequence: "Ctrl+Alt+Up"; onActivated: win.runAction("pane-up") }
    Shortcut { sequence: "Ctrl+Alt+Down"; onActivated: win.runAction("pane-down") }
    Shortcut { sequence: "Ctrl+B"; enabled: !win.typing; onActivated: win.runAction("toggle-sidebar") }
    Shortcut { sequence: "Ctrl+Shift+L"; onActivated: win.runAction("debug") }
    Shortcut { sequence: "Ctrl+Shift+W"; enabled: win.windowButtons; onActivated: win.runAction("window-actions") }

    function showTip(owner, text) { tooltip.show(owner, { text: text }); }
    function hideTip(owner) { tooltip.hide(owner); }

    // Everything that is drawn sits in one item, so that a picture of the window can be taken (--shot)
    Item {
        id: scene
        anchors.fill: parent
        Rectangle { anchors.fill: parent; color: FiliTheme.background; z: -1 }

        // Back/forward buttons of the mouse, everywhere in the window
        MouseArea {
            anchors.fill: parent
            z: 3
            acceptedButtons: Qt.BackButton | Qt.ForwardButton
            onClicked: e => win.runAction(e.button === Qt.BackButton ? "back" : "forward")
        }

        // ---- Header ---------------------------------------------------------------------------------------------------
        Rectangle {
            id: toolbar
            z: 2
            width: parent.width
            height: win.headerShown ? FiliTheme.toolbarHeight : 0
            visible: win.headerShown
            color: win.attending ? FiliTheme.accentColor : FiliTheme.background
            MouseArea { anchors.fill: parent; z: -1; enabled: win.attending; onClicked: win.attentionText = "" }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: FiliTheme.borderWidth; color: FiliTheme.divider }
            FiliSidebarToggle {
                id: sidebarButton
                side: sideState
                accented: win.attending
                ink: win.onAccent
                anchors { left: parent.left; leftMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
            }
            FiliNavCapsule {
                id: nav
                anchors { left: sidebarButton.right; leftMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                accented: win.attending
                ink: win.attending ? win.onAccent : FiliTheme.text
                backTip: Fili.tr("Back") + "  (Alt+←)"
                forwardTip: Fili.tr("Forward") + "  (Alt+→)"
                canBack: win.past.length > 0
                canForward: win.ahead.length > 0
                onBack: win.runAction("back")
                onForward: win.runAction("forward")
            }
            Column {
                // Narrow: the chevrons and the buttons leave no room for the name of the list
                visible: win.width >= 700
                anchors { left: nav.right; leftMargin: FiliTheme.space3; right: newButton.left; rightMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
                Text {
                    width: parent.width
                    text: win.filterLabel
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.sizeList
                    font.weight: FiliTheme.weightAccent
                    color: win.attending ? win.onAccent : FiliTheme.text
                }
                Text {
                    width: parent.width
                    text: !win.inTrash && (win.query !== "" || (win.listShown && win.listFilter !== "")) ? Fili.tr("%1 of %2").replace("%1", win.listed.length).replace("%2", win.total) : win.countText(win.inView ? (win.tableData.rows || []).length : win.inTrash ? trashView_.listed.length : win.notes.length)
                    elide: Text.ElideRight
                    font.family: FiliTheme.mono
                    font.pixelSize: FiliTheme.sizeSmall
                    color: win.attending ? win.onAccent : FiliTheme.textSecondary
                }
            }
            Rectangle {
                id: closeButton
                visible: win.windowButtons
                anchors { right: parent.right; rightMargin: (toolbar.height - height) / 2; verticalCenter: parent.verticalCenter }
                width: 28
                height: 24
                radius: FiliTheme.radiusControl
                color: closeArea.pressed ? FiliTheme.danger : closeArea.containsMouse ? FiliTheme.alpha(FiliTheme.danger, 0.75) : "transparent"
                WindowGlyph { anchors.centerIn: parent; kind: "close"; width: 16; height: 16; color: closeArea.containsMouse ? "#ffffff" : win.attending ? win.onAccent : FiliTheme.text }
                MouseArea { id: closeArea; anchors.fill: parent; hoverEnabled: true; onClicked: win.close() }
                Accessible.role: Accessible.Button
                Accessible.name: Fili.tr("Close window")
            }
            FiliWindowButton {
                id: windowButton
                visible: win.windowButtons
                panel: windowPanel
                anchors { right: closeButton.left; rightMargin: FiliTheme.space1; verticalCenter: parent.verticalCenter }
                ink: win.attending ? win.onAccent : FiliTheme.text
                hoverColor: win.attending ? win.tintHover : FiliTheme.hoverFill
            }
            FiliLiaButton {
                id: liaButton
                visible: Fili.liaAvailable()
                anchors { right: windowButton.visible ? windowButton.left : parent.right; rightMargin: windowButton.visible ? FiliTheme.space1 : FiliTheme.margin; verticalCenter: parent.verticalCenter }
                ink: win.attending ? win.onAccent : FiliTheme.text
            }
            FiliTextField {
                id: search
                search: true
                active: win.query !== ""
                accented: win.attending
                ink: win.onAccent
                width: win.width < 900 ? Math.min(180, toolbar.width * 0.28) : Math.min(260, toolbar.width / 3)
                anchors { right: liaButton.visible ? liaButton.left : windowButton.visible ? windowButton.left : parent.right; rightMargin: liaButton.visible || windowButton.visible ? FiliTheme.space3 : FiliTheme.margin; verticalCenter: parent.verticalCenter }
                placeholder: Fili.tr("Search")
                onTextChanged: win.query = text
                onAccepted: if (win.listed.length > 0) win.openNote(win.listed[0].path)
                onActiveFocusChanged: if (!activeFocus && text === "") win.searching = false
            }
            FiliViewSwitch {
                id: switcher
                anchors { right: search.left; rightMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
                compact: win.width < 800
                accented: win.attending
                ink: win.onAccent
                mode: win.inView ? (win.charted ? "chart" : win.boarded ? "board" : "table") : win.view
                modes: win.inView ? [
                    { key: "table", icon: "grid", tip: Fili.tr("Table") },
                    { key: "board", icon: "kanban", tip: Fili.tr("Board") },
                    { key: "chart", icon: "bar-chart", tip: Fili.tr("Chart") }
                ] : [
                    { key: "blocks", icon: "layers", tip: Fili.tr("Blocks") + "  (Ctrl+Shift+E)" },
                    { key: "source", icon: "type", tip: Fili.tr("Markdown source") + "  (Ctrl+Shift+E)" }
                ].concat(win.pane && win.pane.todoNote ? [{ key: "list", icon: "square-check", tip: Fili.tr("List") + "  (Ctrl+Shift+K)" }] : [])
                onChose: m => win.inView ? win.present(m) : win.showView(m)
            }
            FiliButton {
                id: newButton
                label: win.width < 800 ? "" : Fili.tr("New")
                iconName: "plus"
                filled: !win.attending
                anchors { right: switcher.left; rightMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
                onClicked: win.runAction("new-note")
            }
        }

        // ---- Sidebar --------------------------------------------------------------------------------------------------
        FiliSidebar {
            id: side
            anchors { top: toolbar.bottom; bottom: debug.top; left: parent.left }
            folded: sideState.folded
            FiliSidebarRow {
                width: parent.width
                label: Fili.tr("All Notes")
                railLabel: Fili.tr("All")
                iconName: "inbox"
                count: win.total > 0 ? String(win.total) : ""
                selected: win.filter === ""
                onClicked: win.setFilter("")
                // A note dropped here leaves its folder
                dropEnabled: win.draggedNote !== ""
                onDropped: drop => win.dropNote(drop, "")
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: mouse => win.sideMenu(mapToItem(scene, mouse.x, mouse.y), "", [
                        { id: "new-note", label: Fili.tr("New Note"), hint: "Ctrl+N" },
                        { id: "new-folder", label: Fili.tr("New Folder…") },
                        { id: "new-view", label: Fili.tr("New View…") },
                        { separator: true },
                        { id: "open-folder", label: Fili.tr("Open in Casier") }
                    ])
                }
            }
            FiliSidebarRow {
                width: parent.width
                label: Fili.tr("Today")
                iconName: "calendar"
                onClicked: win.openToday()
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: mouse => win.sideMenu(mapToItem(scene, mouse.x, mouse.y), null, [{ id: "today", label: Fili.tr("Open Today's Note"), hint: "Ctrl+T" }])
                }
            }
            FiliSidebarRow {
                width: parent.width
                label: Fili.tr("Tasks")
                iconName: "square-check"
                count: tasksView_.open > 0 ? String(tasksView_.open) : ""
                selected: win.inTasks && tasksView_.listPath === ""
                onClicked: { tasksView_.setList("", ""); win.setFilter("tasks"); }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: mouse => win.sideMenu(mapToItem(scene, mouse.x, mouse.y), null, [
                        { id: "new-list", label: Fili.tr("New List…"), hint: "Ctrl+Alt+N" }
                    ])
                }
            }
            // The to-do lists: a click opens the list, its open tasks counted
            FiliSidebarSection {
                width: parent.width
                title: Fili.tr("Lists")
                visible: !side.folded
                autoFold: false
                folded: win.foldedSections.indexOf("lists") >= 0
                onToggled: win.foldSection("lists")
                Repeater {
                    model: win.todoLists
                    FiliSidebarRow {
                        id: listRow
                        required property var modelData
                        width: parent.width
                        label: modelData.title
                        iconName: "list"
                        count: modelData.open > 0 ? String(modelData.open) : ""
                        selected: win.note === modelData.path && !win.inView && !win.inTrash && !win.inTasks
                        onClicked: win.openNote(listRow.modelData.path)
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton | Qt.MiddleButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.MiddleButton) {
                                    win.openInPane(listRow.modelData.path);
                                    return;
                                }
                                win.openNote(listRow.modelData.path);
                                win.sideMenu(mapToItem(scene, mouse.x, mouse.y), null, [
                                    { id: "show-tasks " + listRow.modelData.path, label: Fili.tr("Show in Tasks") },
                                    { id: "rename-note", label: Fili.tr("Rename…"), hint: "F2" },
                                    { separator: true },
                                    { id: "trash-note", label: Fili.tr("Move to Trash"), danger: true }
                                ]);
                            }
                        }
                    }
                }
                FiliSidebarRow {
                    width: parent.width
                    label: Fili.tr("New List…")
                    iconName: "plus"
                    onClicked: win.runAction("new-list")
                }
            }
            // The pinned notes; a note dragged from the list onto the section is pinned
            FiliSidebarSection {
                id: favoriteSection
                width: parent.width
                title: Fili.tr("Favorites")
                visible: !side.folded && (win.favorites.length > 0 || win.draggedNote !== "")
                autoFold: false
                folded: win.foldedSections.indexOf("favorites") >= 0
                onToggled: win.foldSection("favorites")
                Repeater {
                    model: win.favorites
                    FiliSidebarRow {
                        id: favoriteRow
                        required property var modelData
                        width: parent.width
                        label: modelData.title
                        iconName: "star"
                        selected: win.note === modelData.path && !win.inView && !win.inTrash
                        onClicked: win.openNote(modelData.path)
                        dropEnabled: win.draggedNote !== ""
                        onDropped: drop => win.dropNote(drop, "favorites")
                        // A click opens the note, a right click offers to unpin it; dragged onto the text of a note, it is
                        // linked there (or onto a folder, moved)
                        MouseArea {
                            id: favoriteArea
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            preventStealing: true
                            drag.target: pressedButtons & Qt.LeftButton ? noteGhost : null
                            drag.threshold: 6
                            onPressed: mouse => win.carryNote(favoriteArea, mouse, favoriteRow.modelData.title)
                            onPositionChanged: mouse => { if (drag.active) win.carryNote(favoriteArea, mouse); }
                            drag.onActiveChanged: {
                                if (drag.active) {
                                    win.draggedNote = favoriteRow.modelData.path;
                                } else if (win.draggedNote !== "") {
                                    const w = win, ghost = noteGhost;
                                    ghost.Drag.drop();
                                    w.draggedNote = "";
                                }
                            }
                            onClicked: mouse => {
                                if (mouse.button === Qt.MiddleButton || mouse.button === Qt.LeftButton && (mouse.modifiers & Qt.ControlModifier)) {
                                    win.openInPane(favoriteRow.modelData.path);
                                    return;
                                }
                                if (mouse.button === Qt.LeftButton) {
                                    win.openNote(favoriteRow.modelData.path);
                                    return;
                                }
                                const p = mapToItem(scene, mouse.x, mouse.y);
                                favoriteMenu.path = favoriteRow.modelData.path;
                                favoriteMenu.open(p.x, p.y, [{ id: "unpin", label: Fili.tr("Remove from Favorites") }]);
                            }
                        }
                    }
                }
                // Room to drop a note while there is no favorite yet
                FiliSidebarRow {
                    width: parent.width
                    visible: win.favorites.length === 0
                    label: Fili.tr("Drop a Note Here")
                    iconName: "star"
                    dim: true
                    dropEnabled: win.draggedNote !== ""
                    onDropped: drop => win.dropNote(drop, "favorites")
                }
            }
            FiliSidebarSection {
                id: folderSection
                width: parent.width
                title: Fili.tr("Folders")
                visible: !side.folded
                autoFold: false
                folded: win.foldedSections.indexOf("folders") >= 0
                onToggled: win.foldSection("folders")
                Repeater {
                    model: win.sideFolders
                    FiliSidebarRow {
                        id: folderRow
                        required property var modelData
                        readonly property bool parentFolder: win.hasSubfolders(modelData.name)
                        readonly property bool closed: win.foldedFolders.indexOf(modelData.name) >= 0
                        width: parent.width
                        visible: !win.folderHidden(modelData.name)
                        indent: (modelData.name.split("/").length - 1) * 12
                        label: modelData.name.split("/").pop()
                        iconName: "folder"
                        count: String(modelData.count)
                        selected: win.filter === "folder:" + modelData.name
                        onClicked: win.setFilter("folder:" + modelData.name)
                        dropEnabled: win.draggedNote !== ""
                        onDropped: drop => win.dropNote(drop, modelData.name)
                        // A folder with folders inside: ▾ shows them, ▸ hides them (like the fold arrow of a section)
                        trailing: Text {
                            visible: folderRow.parentFolder
                            width: 16
                            height: 20
                            text: folderRow.closed ? "▸" : "▾"
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            font.pixelSize: FiliTheme.sizeSmall
                            color: foldArea.containsMouse ? FiliTheme.text : FiliTheme.muted
                            Accessible.role: Accessible.Button
                            Accessible.name: folderRow.closed ? Fili.tr("Show Subfolders") : Fili.tr("Hide Subfolders")
                            MouseArea {
                                id: foldArea
                                anchors { fill: parent; margins: -4 }
                                hoverEnabled: true
                                onClicked: win.foldFolder(folderRow.modelData.name)
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: mouse => win.sideMenu(mapToItem(scene, mouse.x, mouse.y), "folder:" + folderRow.modelData.name, [
                                { id: "new-note", label: Fili.tr("New Note"), hint: "Ctrl+N" },
                                { id: "new-folder", label: Fili.tr("New Folder Inside…") },
                                { id: "new-view", label: Fili.tr("New View of Folder…") },
                                { separator: true },
                                { id: "rename-folder", label: Fili.tr("Rename…") },
                                { id: "open-folder", label: Fili.tr("Open in Casier") },
                                { separator: true },
                                { id: "trash-folder", label: Fili.tr("Move Folder to Trash"), danger: true }
                            ])
                        }
                    }
                }
                FiliSidebarRow {
                    width: parent.width
                    label: Fili.tr("New Folder…")
                    iconName: "plus"
                    onClicked: win.runAction("new-folder")
                }
            }
            FiliSidebarSection {
                width: parent.width
                title: Fili.tr("Views")
                visible: !side.folded
                autoFold: false
                folded: win.foldedSections.indexOf("views") >= 0
                onToggled: win.foldSection("views")
                Repeater {
                    model: win.views
                    FiliSidebarRow {
                        id: viewRow
                        required property var modelData
                        width: parent.width
                        label: modelData.name
                        iconName: "grid"
                        selected: win.filter === "view:" + modelData.rel
                        onClicked: win.setFilter("view:" + modelData.rel)
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: mouse => {
                                const p = mapToItem(scene, mouse.x, mouse.y);
                                win.setFilter("view:" + viewRow.modelData.rel);
                                viewMenu.open(p.x, p.y, [
                                    { id: "edit-view", label: Fili.tr("Edit View…") },
                                    { id: "view-columns", label: Fili.tr("Columns…") },
                                    { separator: true },
                                    { id: "trash-view", label: Fili.tr("Move View to Trash"), danger: true }
                                ]);
                            }
                        }
                    }
                }
                FiliSidebarRow {
                    width: parent.width
                    label: Fili.tr("New View…")
                    iconName: "plus"
                    onClicked: win.runAction("new-view")
                }
            }
            FiliSidebarSection {
                width: parent.width
                title: Fili.tr("Tags")
                visible: win.tags.length > 0 && !side.folded
                autoFold: false
                folded: win.foldedSections.indexOf("tags") >= 0
                onToggled: win.foldSection("tags")
                Repeater {
                    model: win.topTags
                    FiliSidebarRow {
                        id: tagRow
                        required property var modelData
                        width: parent.width
                        label: modelData.name
                        iconName: "tag"
                        count: String(modelData.count)
                        selected: win.filter === "tag:" + modelData.name
                        onClicked: win.setFilter("tag:" + modelData.name)
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: mouse => win.sideMenu(mapToItem(scene, mouse.x, mouse.y), "tag:" + tagRow.modelData.name, [{ id: "new-view", label: Fili.tr("New View of Tag…") }])
                        }
                    }
                }
                FiliSidebarRow {
                    width: parent.width
                    visible: win.tags.length > win.tagsShown + 1
                    label: win.allTags ? Fili.tr("Show Fewer") : Fili.tr("Show All (%1)").replace("%1", win.tags.length)
                    iconName: win.allTags ? "chevron-up" : "chevron-down"
                    onClicked: win.showAllTags(!win.allTags)
                }
            }
            FiliSidebarRow {
                width: parent.width
                label: Fili.tr("Trash")
                iconName: "trash"
                count: win.trashed.length > 0 ? String(win.trashed.length) : ""
                selected: win.inTrash
                onClicked: win.runAction("show-trash")
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: mouse => win.sideMenu(mapToItem(scene, mouse.x, mouse.y), "trash", [
                        { id: "empty-trash", label: Fili.tr("Empty Trash…"), enabled: win.trashed.length > 0, danger: true }
                    ])
                }
            }
        }

        NoteTable {
            id: table
            anchors { top: toolbar.bottom; bottom: debug.top; left: side.right; right: parent.right }
            visible: win.inView && !win.charted && !win.boarded
            data_: win.tableData
            schema: win.schema
            properties: win.propertyNames
            contacts: (type, text) => JSON.parse(Fili.contacts(type, text))
            onItemsChanged: (path, column, items) => win.setItems(path, column, items)
            onFiltered: conditions => win.filterView(conditions)
            onOptionChanged: (key, name, color) => {
                    const type = (win.schema[key] || {}).type;
                    // Addresses and numbers come from the address book, not from the options; a new person becomes a contact
                    if (type === "email" || type === "phone")
                        return;
                    if (type === "person" && color === "") {
                        const error = Fili.createContact("person", name);
                        if (error !== "")
                            win.notice = error;
                    }
                    win.kept(vault.setOption(key, name, color));
                }
            onOptionRemoved: (key, name) => win.kept(vault.removeOption(key, name))
            onOpened: path => win.openNote(path)
            onChanged: (path, column, kind, value) => win.setCell(path, column, kind, value)
            onArranged: (order, sort, descending) => win.arrange(order, sort, descending)
            onColumnMenu: (column, at) => {
                const p = scene.mapFromItem(null, at.x, at.y);
                columnMenu.open(p.x, p.y, win.columnEntries(column));
            }
        }

        NoteChart {
            id: chart
            anchors { top: toolbar.bottom; bottom: debug.top; left: side.right; right: parent.right }
            visible: win.charted
            data_: win.tableData
            schema: win.schema
            by: win.charted ? win.charts[win.viewRel] : ""
            onPickColumn: at => {
                const p = scene.mapFromItem(null, at.x, at.y);
                chartMenu.open(p.x, p.y, chart.candidates.map(c => ({ id: "by:" + c, label: c, checked: c === chart.column })));
            }
        }
        FiliMenu {
            id: chartMenu
            onActivated: id => win.setChart(win.viewRel, id.slice(3))
        }

        NoteBoard {
            id: board
            anchors { top: toolbar.bottom; bottom: debug.top; left: side.right; right: parent.right }
            visible: win.boarded
            data_: win.tableData
            schema: win.schema
            by: win.boarded ? win.boards[win.viewRel] : ""
            onOpened: path => win.openNote(path)
            onMoved: (path, column, value) => win.setCell(path, column, "text", value)
            onPickColumn: at => {
                const p = scene.mapFromItem(null, at.x, at.y);
                boardMenu.open(p.x, p.y, board.candidates.map(c => ({ id: "by:" + c, label: c, checked: c === board.column })));
            }
        }
        FiliMenu {
            id: boardMenu
            onActivated: id => win.setBoard(win.viewRel, id.slice(3))
        }

        TrashView {
            id: trashView_
            anchors { top: toolbar.bottom; bottom: debug.top; left: side.right; right: parent.right }
            visible: win.inTrash
            entries: win.trashed
            query: win.query
            onRestored: id => win.restore(id)
            onEmptying: win.runAction("empty-trash")
            onMenuAsked: (id, at) => {
                const p = scene.mapFromItem(null, at.x, at.y);
                trashMenu.open(p.x, p.y, [
                    { id: "restore-note", label: Fili.tr("Restore") },
                    { separator: true },
                    { id: "delete-forever", label: Fili.tr("Delete Permanently…"), danger: true }
                ]);
            }
        }

        // In the place of the list (over the note in a narrow window)
        TasksView {
            id: tasksView_
            anchors { top: toolbar.bottom; bottom: debug.top; left: side.right }
            width: win.listShown ? listPane.width - FiliTheme.borderWidth : win.width - side.width
            z: win.listShown ? 0 : 5
            visible: win.inTasks
            host: win
            vault: vault
            query: win.query
            onMenuAsked: (task, at) => win.taskMenu(task, at)
            onListMenuAsked: at => {
                const p = scene.mapFromItem(null, at.x, at.y);
                tasksListMenu_.open(p.x, p.y, [{ id: "", label: Fili.tr("All Lists"), checked: tasksView_.listPath === "" }]
                    .concat(win.todoLists.map(l => ({ id: l.path, label: l.title, checked: tasksView_.listPath === l.path })))
                    .concat([{ separator: true }, { id: "all", label: Fili.tr("Include Checkboxes from All Notes"), checked: tasksView_.all }]));
            }
        }
        FiliMenu {
            id: tasksListMenu_
            onActivated: id => {
                if (id === "all")
                    tasksView_.setAll(!tasksView_.all);
                else
                    tasksView_.setList(id, (win.todoLists.find(l => l.path === id) || { title: "" }).title);
            }
        }
        Rectangle {
            visible: win.inTasks && win.listShown
            anchors { top: tasksView_.top; bottom: tasksView_.bottom; left: tasksView_.right }
            width: FiliTheme.borderWidth
            color: FiliTheme.divider
        }

        // ---- The list of notes ----------------------------------------------------------------------------------------
        Item {
            id: listPane
            anchors { top: toolbar.bottom; bottom: debug.top; left: side.right }
            visible: win.listShown && !win.inView && !win.inTrash && !win.inTasks
            width: win.listShown ? Math.max(200, Math.min(win.inTasks ? 380 : 300, (win.width - side.width) * (win.inTasks ? 0.36 : 0.3))) : 0
            Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: FiliTheme.borderWidth; color: FiliTheme.divider }
            ListFilter {
                id: listFilterField
                anchors { left: parent.left; right: parent.right; rightMargin: FiliTheme.borderWidth; top: parent.top }
                placeholder: Fili.tr("Filter…")
                onTextChanged: win.listFilter = text
                onAccepted: if (win.listed.length > 0) { win.openNote(win.listed[0].path); list.forceActiveFocus(); }
                onDown: { list.forceActiveFocus(); win.step(0); }
                // Set from outside: another list of the sidebar, a new note, `ctl action filter WORDS`
                Connections {
                    target: win
                    function onListFilterChanged() { if (listFilterField.text !== win.listFilter) listFilterField.text = win.listFilter; }
                }
            }
            ListView {
                id: list
                anchors { top: listFilterField.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; rightMargin: FiliTheme.borderWidth }
                clip: true
                model: win.listed
                boundsBehavior: Flickable.StopAtBounds
                activeFocusOnTab: true
                KineticScroll {}
                Keys.onUpPressed: win.step(-1)
                Keys.onDownPressed: win.step(1)
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool chosen: modelData.path === win.note
                    width: list.width
                    height: 62
                    color: chosen ? (area.containsMouse ? FiliTheme.selectionHover : FiliTheme.selection) : area.containsMouse ? FiliTheme.hoverFill : "transparent"
                    Text {
                        anchors { left: star.visible ? star.right : parent.left; leftMargin: star.visible ? FiliTheme.space1 : FiliTheme.space3; right: date.left; rightMargin: FiliTheme.space2; top: parent.top; topMargin: 7 }
                        text: row.modelData.title
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.size
                        font.weight: FiliTheme.weightAccent
                        color: FiliTheme.text
                    }
                    FiliIcon {
                        id: star
                        visible: row.modelData.pinned
                        anchors { left: parent.left; leftMargin: FiliTheme.space3; top: parent.top; topMargin: 10 }
                        name: "star"
                        size: 12
                        color: FiliTheme.accentColor
                    }
                    Text {
                        id: date
                        anchors { right: parent.right; rightMargin: FiliTheme.space3; top: parent.top; topMargin: 10 }
                        text: win.when(row.modelData.modified)
                        font.family: FiliTheme.mono
                        font.pixelSize: FiliTheme.sizeSmall
                        color: FiliTheme.muted
                    }
                    Text {
                        anchors { left: parent.left; leftMargin: FiliTheme.space3; right: parent.right; rightMargin: FiliTheme.space3; top: parent.top; topMargin: 28; bottom: parent.bottom; bottomMargin: 4 }
                        text: row.modelData.excerpt !== "" ? row.modelData.excerpt : Fili.tr("Empty note")
                        wrapMode: Text.Wrap
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        clip: true
                        textFormat: Text.PlainText
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.sizeSmall
                        color: FiliTheme.textSecondary
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        // Dragged onto a folder or the Favorites of the sidebar: moved there or pinned
                        preventStealing: true
                        drag.target: pressedButtons & Qt.LeftButton ? noteGhost : null
                        drag.threshold: 6
                        onPressed: mouse => win.carryNote(area, mouse, row.modelData.title)
                        onPositionChanged: mouse => { if (drag.active) win.carryNote(area, mouse); }
                        drag.onActiveChanged: {
                            if (drag.active) {
                                win.draggedNote = row.modelData.path;
                            } else if (win.draggedNote !== "") {
                                // Dropping can move the note and rebuild the list, this row with it: held before
                                const w = win, ghost = noteGhost;
                                ghost.Drag.drop();
                                w.draggedNote = "";
                            }
                        }
                        onClicked: mouse => {
                            const p = mapToItem(scene, mouse.x, mouse.y);
                            win.noteClicked(row.modelData, mouse.button, mouse.modifiers, p.x, p.y);
                        }
                    }
                    Accessible.role: Accessible.ListItem
                    Accessible.name: row.modelData.title
                }
            }
            FiliScrollBar { flick: list; anchors { top: list.top; bottom: list.bottom; right: list.right } }
            FiliEmptyState {
                anchors.fill: list
                visible: win.listed.length === 0
                markWidth: 0
                text: win.query !== "" || win.listFilter !== "" ? Fili.tr("No note matches this search") : Fili.tr("No note here")
            }
        }

        // ---- The note -----------------------------------------------------------------------------------------------
        // The panes (paneComponent) in a split view; with several, the dividers, the tools of the pane under the pointer
        // and the drop marks of a pane being moved come over them
        Item {
            id: page
            anchors { top: toolbar.bottom; bottom: debug.top; left: listPane.right; right: parent.right }
            visible: !win.inView && !win.inTrash
            FiliSplitView {
                id: split
                anchors.fill: parent
                // The active pane says so with its caption; the others keep their colours
                dimmed: 1
            }
            // One hover and one press for all the panes (a handler per pane costs CPU while idle): the pane under the
            // pointer shows its tools (on the page under the panes, so that what is in them still answers the pointer),
            // a press in a pane makes it the active one (above them, a passive grab: the click goes on)
            HoverHandler {
                onPointChanged: win.hoverAt(point.position.x, point.position.y)
                onHoveredChanged: if (!hovered) win.hoverAt(-1, -1)
            }
            Item {
                anchors.fill: parent
                z: 50
                visible: win.severalPanes
                PointHandler {
                    acceptedButtons: Qt.AllButtons
                    onActiveChanged: {
                        if (!active)
                            return;
                        const at = split.paneAt(point.position.x, point.position.y, false);
                        if (at)
                            at.view.activate();
                    }
                }
            }
            // Split Right, Split Down, the grip that moves the pane and Close Pane, at the top right of the pane under
            // the pointer (from two panes on)
            Item {
                id: toolsBox
                readonly property var p: win.toolsPane
                readonly property bool on: p !== null && (paneTools.dragging || win.paneDrag === null)
                x: p ? p.x + p.width - paneTools.width - FiliTheme.space3 : 0
                y: p ? p.y : 0
                z: 60
                width: paneTools.width
                height: paneTools.height
                opacity: on ? 1 : 0
                enabled: on
                FiliPaneTools {
                    id: paneTools
                    movable: true
                    closable: win.severalPanes
                    onSplitRequested: dir => win.splitPane(toolsBox.p, dir)
                    onCloseRequested: win.closePane(toolsBox.p)
                    onDragMoved: (x, y) => win.paneDragMoved(toolsBox.p, x, y)
                    onDragEnded: win.paneDragEnded(toolsBox.p)
                    onDragCanceled: win.paneDragCanceled()
                }
            }
            // Moving a pane with the mouse: where it would go, and the note of the dragged pane under the pointer
            FiliPaneDrop {
                anchors.fill: parent
                z: 45
                view: split
                dragging: win.paneDrag !== null
                target: win.dropAt
                point: win.dragPoint
                band: false
                label: win.paneDrag ? win.paneDrag.name : ""
            }
            // A line between the panes, and a wider band around it that takes the drag (double click: even again)
            FiliSplitDividers {
                anchors.fill: parent
                z: 40
                view: split
                onMoved: panesTimer.restart()
            }
            // The list follows what was written, once the typing pauses
            Timer {
                id: reload_
                interval: 1200
                onTriggered: win.rescan()
            }
        }
        // One note pane: its note, editor, Markdown source and history. With several panes, a caption at its top names
        // its note (accented on the active one)
        Component {
            id: paneComponent
            FocusScope {
                id: np
                property int serial: 0
                property real inset: 0
                property string note: ""
                property string view: "blocks"
                property var past: []
                property var ahead: []
                readonly property alias editor: ed
                readonly property alias source: sv
                readonly property alias list: tl
                readonly property var current: view === "source" ? sv : ed
                // Its note is a to-do list (`type: todo`): the list view is offered
                property bool todoNote: false
                function checkTodo() {
                    todoNote = note !== "" && win.isTodo(ed);
                    // `type: todo` taken out while the list is shown: the blocks
                    if (!todoNote && view === "list")
                        view = "blocks";
                }
                Connections {
                    target: ed.model
                    function onDataChanged(from) { if (from.row === 0) Qt.callLater(np.checkTodo); }
                    function onRowsInserted() { Qt.callLater(np.checkTodo); }
                    function onRowsRemoved() { Qt.callLater(np.checkTodo); }
                }
                readonly property bool active: split.active === np
                readonly property bool several: split.leaves.length > 1
                readonly property string name: note === "" ? "" : note.split("/").pop().replace(/\.md$/i, "")
                // Where the keyboard was in the pane, given back when the pane takes it again
                property var lastFocus: null
                // The window's commands go to this pane from now on (a click, a link followed in it)
                function activate() {
                    if (split.active !== np)
                        split.setActive(np);
                }
                function focusNote() {
                    if (view === "source") {
                        sv.focusText();
                        return;
                    }
                    if (view === "list") {
                        tl.focusFirst();
                        return;
                    }
                    if (ed.model.count > 0)
                        ed.focusBlock(Math.max(0, ed.view.indexAt(FiliTheme.space3, ed.view.contentY + FiliTheme.space3)), 0);
                    else
                        ed.forceActiveFocus();
                }
                // Shows a note here (a new pane, a kept layout); the history is the caller's
                function show(path, v) {
                    view = v === "source" ? "source" : "blocks";
                    if (!ed.open(path))
                        return false;
                    note = path;
                    view = win.viewFor(ed, path, v);
                    checkTodo();
                    if (v === "source")
                        sv.open(true);
                    ed.titles = JSON.parse(vault.titles());
                    ed.backlinks = JSON.parse(vault.backlinks(path));
                    return true;
                }
                // Its note went away (trash): nothing shown
                function clear() {
                    sv.discard();
                    ed.discard();
                    note = "";
                }
                // Its note was renamed or moved
                function moved(to) {
                    note = to;
                    ed.moved(to);
                }
                // Reads the note again if its file changed (another pane wrote it), keeping the place shown in it;
                // `force`: even when it did not seem to
                function refresh(force) {
                    if (note === "")
                        return;
                    if (view === "source") {
                        if (force)
                            sv.open(true);
                        else
                            sv.checkDisk();
                        return;
                    }
                    const top = ed.view.indexAt(FiliTheme.space3, ed.view.contentY + FiliTheme.space3), before = ed.stamp;
                    if (force)
                        ed.reload();
                    else
                        ed.checkDisk();
                    if (ed.stamp !== before && top > 0)
                        Qt.callLater(() => ed.view.positionViewAtIndex(top, ListView.Beginning));
                }
                // The keyboard given to the pane goes back where it was in it; any focus inside makes it the active pane
                onActiveFocusChanged: {
                    if (!activeFocus)
                        return;
                    activate();
                    const f = win.activeFocusItem;
                    if (f !== np) {
                        lastFocus = f;
                        return;
                    }
                    if (lastFocus && lastFocus.visible && np.contains(np.mapFromItem(lastFocus, 0, 0)))
                        lastFocus.forceActiveFocus();
                    else
                        focusNote();
                }
                Rectangle {
                    id: caption
                    visible: np.several
                    anchors { top: parent.top; left: parent.left; right: parent.right }
                    height: visible ? 28 : 0
                    color: FiliTheme.backgroundDeep
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        height: 2
                        color: np.active ? FiliTheme.accentColor : "transparent"
                    }
                    Text {
                        anchors { left: parent.left; leftMargin: FiliTheme.space3; right: parent.right; rightMargin: FiliTheme.space3; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideMiddle
                        text: np.note === "" ? Fili.tr("No note") : np.name
                        font.family: FiliTheme.font
                        font.pixelSize: FiliTheme.sizeSmall
                        font.weight: np.active ? Font.DemiBold : Font.Normal
                        color: np.active ? FiliTheme.text : FiliTheme.textSecondary
                    }
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 1
                        color: FiliTheme.divider
                    }
                }
                    DoneStamp { editor: ed }
                    FiliBlockEditor {
                        id: ed
                        anchors { top: caption.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
                        visible: np.note !== "" && np.view === "blocks"
                        // Answers of the host find their editor by ticket: each pane counts from its own range
                        ticketSeq: np.serial * 1000000
                        onRenameRequested: name => { np.activate(); win.rename(name); }
                        people: prefix => JSON.parse(Fili.people(prefix))
                        // What can be inserted: files copied beside the notes, things of the other applications
                        inserts: JSON.parse(Fili.inserts())
                        importsFiles: true
                        // A note dragged from the list or the Favorites: a link where it is dropped
                        dropKeys: ["text/x-carnet-note"]
                        onItemDropped: (key, drop, ticket) => win.linkDropped(drop, ticket, ed)
                        rowSources: ["@", "#", "heading"]
                        resolveFile: target => Fili.fileOf(vault.root(), ed.path, target)
                        openEmbed: (what, file) => Fili.openFile(file, what.page)
                        // Cards and previews are made off the interface thread: asked once for the note, drawn when they arrive
                        property var cards: ({})
                        property var previews: ({})
                        onPathChanged: cards = ({})
                        cardFor: target => {
                            if (cards[target] === undefined) {
                                cards[target] = null;
                                Fili.requestCard(target);
                            }
                            return cards[target];
                        }
                        previewFor: (what, file) => {
                            const key = what.page + "|" + file;
                            if (previews[key] === undefined) {
                                previews[key] = "";
                                Fili.requestPreview(key, file, what.page);
                            }
                            return previews[key];
                        }
                        player: Component { NotePlayer {} }
                        onRowsRequested: (trigger, query, ticket) => {
                            if (trigger === "#" || trigger === "heading")
                                ed.offerRows(ticket, JSON.parse(vault.insertRows(trigger, query)));
                            else
                                Fili.requestRows(vault.root(), trigger, query, ticket);
                        }
                        onInsertRequested: (what, urls, ticket) => {
                            // "/" then Due Date: the empty block becomes a task with the day chosen
                            if (what === "due") {
                                duePicker.ask(ed, ed.indexOfUid(ed.places[ticket].uid), null);
                                return;
                            }
                            if (what === "files" || what === "clipboard-image") {
                                Fili.attach(vault.root(), ed.path, JSON.stringify(urls), false, ticket);
                                return;
                            }
                            insertDialog.target = ed;
                            insertDialog.what = what;
                            insertDialog.ticket = ticket;
                            insertDialog.open();
                        }
                        contacts: (type, text) => JSON.parse(Fili.contacts(type, text))
                        linkDays: true
                        // The due date of a task opens its calendar; another day opens Agenda
                        onDayClicked: day => { if (!duePicker.clicked(ed, day, win.pointerInWindow())) Fili.openDay(day); }
                        onPersonClicked: link => Fili.openPerson(link)
                        propertySchema: win.schema
                        onPropertyTypeChosen: (key, type) => win.kept(vault.setType(key, type))
                        onOptionChanged: (key, name, color) => {
                            const type = (win.schema[key] || {}).type;
                            // Addresses and numbers come from the address book, not from the options; a new person becomes a contact
                            if (type === "email" || type === "phone")
                                return;
                            if (type === "person" && color === "") {
                                const error = Fili.createContact("person", name);
                                if (error !== "")
                                    win.notice = error;
                            }
                            win.kept(vault.setOption(key, name, color));
                        }
                        onOptionRemoved: (key, name) => win.kept(vault.removeOption(key, name))
                        contactOf: value => Fili.contactOf(value)
                        personOf: name => Fili.personOf(name)
                        onContactRequested: (type, value) => {
                            const error = Fili.createContact(type, value);
                            if (error !== "")
                                win.notice = error;
                        }
                        onContactOpened: uid => Fili.openContact(uid)
                        onDateChanged: (key, before, after) => {
                            const error = Fili.syncDate(np.note, key, after);
                            if (error !== "")
                                win.notice = error;
                        }
                        onFilesRequested: prop => {
                            attachDialog.target = ed;
                            attachDialog.prop = prop;
                            attachDialog.open();
                        }
                        onOpenLink: target => {
                            np.activate();
                            if (Fili.openAppLink(target))
                                return;
                            // `[[sheet.ods]]`: a file of the vault, not a note to make
                            const name = target.split("|")[0].split("#")[0].trim();
                            if (/\.[A-Za-z0-9]{1,5}$/.test(name) && !/\.md$/i.test(name)) {
                                const file = Fili.fileOf(vault.root(), ed.path, name);
                                if (file !== "") {
                                    Fili.openFile(file, 0);
                                    return;
                                }
                            }
                            win.current.saveNow();
                            win.openAnswer(vault.resolve(target));
                        }
                        onOpenNote: path => { np.activate(); win.openNote(path); }
                        onSaved: { reload_.restart(); win.paneSaved(np); }
                        onConflicted: copy => { win.notice = Fili.tr("Changed by another program: your edits are in %1").replace("%1", copy.split("/").pop()); reload_.restart(); win.paneSaved(np); }
                    }
                TodoList {
                    id: tl
                    anchors { top: caption.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
                    editor: ed
                    title: np.name
                    visible: np.note !== "" && np.view === "list"
                    onMenuAsked: (i, at) => { np.activate(); win.todoMenu(ed, i, at); }
                    onDueAsked: (i, at) => { np.activate(); duePicker.ask(ed, i, at); }
                }
                SourceView {
                    id: sv
                    anchors { top: caption.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
                    path: np.note
                    visible: np.note !== "" && np.view === "source"
                    onSaved: { reload_.restart(); win.paneSaved(np); }
                    onConflicted: copy => { win.notice = Fili.tr("Changed by another program: your edits are in %1").replace("%1", copy.split("/").pop()); reload_.restart(); win.paneSaved(np); }
                }
                FiliEmptyState {
                    anchors { top: caption.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
                    visible: np.note === ""
                    text: Fili.tr("No note shown: Ctrl+N makes one")
                }
            }
        }

        // Debug panel (View > Debug Logs): the log of the window above the footer
        FiliDebugPanel {
            id: debug
            anchors { bottom: statusbar.top; left: parent.left; right: parent.right }
        }

        // ---- Footer ---------------------------------------------------------------------------------------------------
        Rectangle {
            id: statusbar
            anchors.bottom: parent.bottom
            width: parent.width
            height: win.footerShown ? FiliTheme.statusHeight : 0
            visible: win.footerShown
            color: win.attending ? FiliTheme.accentColor : FiliTheme.backgroundDeep
            MouseArea { anchors.fill: parent; z: -1; enabled: win.attending; onClicked: win.attentionText = "" }
            Rectangle { width: parent.width; height: FiliTheme.borderWidth; color: FiliTheme.divider }
            // A notice, an error or a call takes the whole bar
            Text {
                anchors { fill: parent; leftMargin: FiliTheme.space3; rightMargin: FiliTheme.space3; topMargin: 1 }
                readonly property string said: win.attending ? win.attentionText : win.problem !== "" ? win.problem : win.current.error !== "" ? win.current.error : win.notice
                visible: said !== ""
                text: said
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.sizeSmall
                color: win.attending ? win.onAccent : win.problem !== "" || win.current.error !== "" ? FiliTheme.danger : FiliTheme.textSecondary
                MouseArea { anchors.fill: parent; onClicked: { win.problem = ""; win.notice = ""; win.attentionText = ""; } }
            }
            readonly property bool quiet: !win.attending && win.problem === "" && win.current.error === "" && win.notice === ""
            Text {
                anchors { left: parent.left; leftMargin: FiliTheme.margin; right: parent.horizontalCenter; top: parent.top; topMargin: 1; bottom: parent.bottom }
                visible: statusbar.quiet
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
                text: win.inView || win.inTrash ? win.filterLabel : win.note === "" ? win.filterLabel : win.note.replace(vault.root() + "/", "")
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.sizeSmall
                color: FiliTheme.textSecondary
            }
            Text {
                anchors { right: parent.right; rightMargin: FiliTheme.margin; left: parent.horizontalCenter; top: parent.top; topMargin: 1; bottom: parent.bottom }
                visible: statusbar.quiet && win.has()
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideMiddle
                text: win.current.pending ? Fili.tr("Edited") : Fili.tr("Saved")
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.sizeSmall
                color: FiliTheme.textSecondary
            }
        }

        // ---- Menus, panels ---------------------------------------------------------------------------------------------
        FiliMenu {
            id: noteMenu
            onActivated: id => win.runAction(id)
        }
        FiliMenu {
            id: templateMenu
            onActivated: id => win.fromTemplate(id)
        }
        // What a note dragged from the list or the Favorites looks like under the pointer
        Rectangle {
            id: noteGhost
            property string title
            visible: win.draggedNote !== ""
            z: 100
            width: Math.min(220, ghostText.implicitWidth + 2 * FiliTheme.space3)
            height: 24
            radius: FiliTheme.radiusControl
            color: FiliTheme.surface
            border.color: FiliTheme.border
            border.width: FiliTheme.borderWidth
            Drag.active: win.draggedNote !== ""
            Drag.keys: ["text/x-carnet-note"]
            Drag.mimeData: ({ "text/x-carnet-note": win.draggedNote })
            Drag.hotSpot.x: -8
            Drag.hotSpot.y: -4
            Text {
                id: ghostText
                anchors { fill: parent; leftMargin: FiliTheme.space3; rightMargin: FiliTheme.space3 }
                verticalAlignment: Text.AlignVCenter
                text: noteGhost.title
                elide: Text.ElideRight
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.sizeSmall
                color: FiliTheme.text
            }
        }
        FiliMenu {
            id: favoriteMenu
            property string path
            onActivated: id => win.setPin(path, false)
        }
        FiliMenu {
            id: folderMenu
            // The id of a folder is "/name", "/" alone being the root
            onActivated: id => win.moveNote(id.slice(1))
        }
        FiliMenu {
            id: sidebarMenu
            // "action ARG": an action with its argument (a list to show in Tasks)
            onActivated: id => { const k = id.indexOf(" "); if (k < 0) win.runAction(id); else win.runAction(id.slice(0, k), id.slice(k + 1)); }
        }
        FiliMenu {
            id: trashMenu
            onActivated: id => win.runAction(id)
        }
        // A task of the Tasks view: open, its due date, Agenda, a reminder
        FiliMenu {
            id: taskMenu_
            property var task: null
            onActivated: id => {
                const t = task;
                if (id === "agenda") {
                    Fili.openDay(t.due);
                    return;
                }
                const at = tasksView_.show(t);
                if (!at)
                    return;
                if (id === "due")
                    duePicker.ask(at.editor, at.index, null);
                else if (id === "remind")
                    win.remindTask(at.editor, at.index);
            }
        }
        DuePicker { id: duePicker }
        FiliMenu {
            id: todoMenu_
            property var target: null
            property var uid: null
            property point at
            onActivated: id => {
                const ed = target, i = ed ? ed.indexOfUid(uid) : -1;
                if (i < 0)
                    return;
                if (id === "due")
                    duePicker.ask(ed, i, at);
                else if (id === "remind")
                    win.remindTask(ed, i);
                else if (id === "delete")
                    win.pane.list.deleteTask(uid);
                else if (id.startsWith("priority:")) {
                    ed.setFields(i, { text: Fili.taskWithPriority(ed.model.get(i).text, id.slice(9)) });
                    ed.changed("struct", i);
                }
            }
        }
        FiliDialog {
            id: newListDialog
            title: Fili.tr("New List")
            confirmLabel: Fili.tr("Create")
            confirmEnabled: newListName.text.trim() !== ""
            onAccepted: {
                close();
                win.newList(newListName.text.trim());
            }
            FiliTextField {
                id: newListName
                width: parent.width
                placeholder: Fili.tr("Name of the list, such as Groceries")
            }
        }
        FiliDialog {
            id: renameFolderDialog
            property string folder: ""
            title: Fili.tr("Rename Folder")
            confirmLabel: Fili.tr("Rename")
            confirmEnabled: renameFolderName.text.trim() !== ""
            onAccepted: {
                close();
                win.renameFolder(folder, renameFolderName.text);
            }
            FiliTextField {
                id: renameFolderName
                width: parent.width
                placeholder: Fili.tr("Name of the folder")
            }
        }
        FiliDialog {
            id: destroyDialog
            property string entry: ""
            confirmLabel: entry === "" ? Fili.tr("Empty Trash") : Fili.tr("Delete")
            onAccepted: win.destroyThrown(entry)
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: destroyDialog.entry === "" ? Fili.tr("The notes, views and folders of this folder in the trash are destroyed. What was thrown away from elsewhere stays.") : Fili.tr("This cannot be undone.")
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.size
                color: FiliTheme.textSecondary
            }
        }
        FileDialog {
            id: attachDialog
            property int prop: -1
            // The editor of the pane that asked
            property var target: null
            title: Fili.tr("Add Files")
            fileMode: FileDialog.OpenFiles
            onAccepted: if (target) target.addPropertyFiles(prop, selectedFiles)
        }
        // A file chosen for the note: copied beside the notes, then embedded or linked where the cursor was
        FileDialog {
            id: insertDialog
            property string what
            property int ticket
            property var target: null
            readonly property var kinds: ({
                image: [Fili.tr("Images"), "*.png *.jpg *.jpeg *.gif *.webp *.svg *.bmp *.avif"],
                audio: [Fili.tr("Audio"), "*.m4a *.mp3 *.ogg *.oga *.opus *.flac *.wav"],
                video: [Fili.tr("Video"), "*.mp4 *.mkv *.webm *.mov *.avi *.ogv"],
                pdf: ["PDF", "*.pdf"]
            })
            title: Fili.tr("Add Files")
            fileMode: FileDialog.OpenFiles
            nameFilters: kinds[what] ? [kinds[what][0] + " (" + kinds[what][1] + " " + kinds[what][1].toUpperCase() + ")"] : [Fili.tr("All files") + " (*)"]
            onAccepted: if (target) Fili.attach(vault.root(), target.path, JSON.stringify(Array.from(selectedFiles).map(String)), what === "pdf", ticket)
        }
        Connections {
            target: Fili
            // Cards and previews serve every pane; rows and files go to the editor that asked (its range of tickets)
            function onCardReady(target, card) {
                const c = JSON.parse(card);
                for (const p of win.allPanes()) {
                    p.editor.cards[target] = c;
                    p.editor.embedRev++;
                }
            }
            function onPreviewReady(key, file) {
                for (const p of win.allPanes()) {
                    p.editor.previews[key] = file;
                    p.editor.embedRev++;
                }
            }
            function onRowsReady(ticket, rows) {
                const p = win.paneOfTicket(ticket);
                if (p)
                    p.editor.offerRows(ticket, JSON.parse(rows));
            }
            function onAttached(ticket, markdown, error) {
                if (error !== "")
                    win.notice = error;
                const p = win.paneOfTicket(ticket);
                if (markdown !== "" && p)
                    p.editor.insertAt(ticket, markdown);
            }
        }
        FiliDialog {
            id: folderDialog
            property string parentFolder: ""
            title: parentFolder === "" ? Fili.tr("New Folder") : Fili.tr("New Folder in %1").replace("%1", parentFolder)
            confirmLabel: Fili.tr("Create")
            confirmEnabled: folderName.text.trim() !== ""
            onAccepted: {
                close();
                win.createFolder(parentFolder, folderName.text);
            }
            FiliTextField {
                id: folderName
                width: parent.width
                placeholder: Fili.tr("Name of the folder")
            }
        }
        FiliMenu {
            id: viewMenu
            onActivated: id => win.runAction(id)
        }
        FiliMenu {
            id: columnMenu
            onActivated: id => {
                const verb = id.split(":")[0], rest = id.slice(verb.length + 1);
                if (verb === "columns")
                    win.askColumns();
                else if (verb === "hide")
                    table.hide(rest);
                else if (verb === "asc" || verb === "desc")
                    table.sortAs(rest, verb === "desc");
                else if (verb === "filter")
                    table.addFilter(rest);
                else if (verb === "type") {
                    const type = rest.split(":")[0];
                    win.kept(vault.setType(rest.slice(type.length + 1), type));
                } else
                    table.move(rest, verb === "left" ? -1 : 1);
            }
        }
        ViewDialog {
            id: viewDialog
            vault: vault
            menu: choiceMenu
            onSave: (rel, name, def) => win.saveView(rel, name, def)
        }
        // The choices of the view dialog: over it, and not disabled with what it covers
        FiliMenu {
            id: choiceMenu
            readonly property bool isFiliDialog: true
            z: 300
        }
        FiliDialog {
            id: columnsDialog
            property var names: []
            property var shown: []
            title: Fili.tr("Columns")
            confirmLabel: Fili.tr("Save")
            onAccepted: {
                // Those shown keep their order, the ones added come after
                const kept = win.tableData.columns.filter(c => shown.indexOf(c) >= 0);
                win.arrange(kept.concat(shown.filter(c => kept.indexOf(c) < 0)), table.sortBy, table.descending);
            }
            Item {
                width: parent.width
                height: Math.min(columnList.contentHeight, 24 * 10)
                ListView {
                    id: columnList
                    anchors.fill: parent
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height
                    model: columnsDialog.names
                    KineticScroll {}
                    delegate: Item {
                        id: columnRow
                        required property string modelData
                        readonly property bool fixed: modelData === "file.name"
                        function flip() {
                            const list = columnsDialog.shown;
                            columnsDialog.shown = list.indexOf(modelData) >= 0 ? list.filter(c => c !== modelData) : list.concat([modelData]);
                        }
                        width: columnList.width
                        height: 24
                        FiliCheckBox {
                            id: columnBox
                            anchors.verticalCenter: parent.verticalCenter
                            checked: columnsDialog.shown.indexOf(columnRow.modelData) >= 0
                            enabledState: !columnRow.fixed
                            onToggled: columnRow.flip()
                            Accessible.name: columnRow.modelData
                        }
                        Text {
                            anchors { left: columnBox.right; right: parent.right; rightMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                            text: table.labelOf(columnRow.modelData)
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            font.family: FiliTheme.font
                            font.pixelSize: FiliTheme.size
                            color: columnRow.fixed ? FiliTheme.muted : FiliTheme.text
                            MouseArea { anchors.fill: parent; enabled: !columnRow.fixed; onClicked: columnRow.flip() }
                        }
                    }
                }
                FiliScrollBar { flick: columnList; anchors { top: columnList.top; bottom: columnList.bottom; right: columnList.right } }
            }
        }
        FiliShareSheet {
            id: shareSheet
            onSent: name => win.notice = Fili.tr("Sent to %1").replace("%1", name)
        }
        FileDialog {
            id: exportDialog
            title: Fili.tr("Export Note")
            fileMode: FileDialog.SaveFile
            nameFilters: [Fili.tr("Web page (*.html)"), Fili.tr("Markdown (*.md)"), Fili.tr("Plain text (*.txt)")]
            onAccepted: win.exportNote(decodeURIComponent(String(selectedFile).replace(/^file:\/\//, "")), true)
        }
        FiliWindowPanel {
            id: windowPanel
            anchorRight: width - (toolbar.height - closeButton.height) / 2
            anchorTop: toolbar.height + 1
        }
        FiliAboutCard {
            id: aboutCard
            appName: "Carnet"
            tagline: Fili.tr("Your notes as Markdown files, edited as blocks")
            iconSource: "qrc:/qt/qml/Fili/Carnet/icons/fili-notes.svg"
        }
        FiliTooltip { id: tooltip }
    }

    onClosing: close => {
        table.commit();
        savePanes();
        let stuck = false;
        for (const p of allPanes()) {
            p.current.saveNow();
            stuck = stuck || p.current.pending;
        }
        // A note that could not be written keeps the window, once: closing again gives up
        if (stuck && !gaveUp) {
            gaveUp = true;
            close.accepted = false;
            problem = Fili.tr("This note could not be saved: close again to lose the last changes");
        }
    }
    property bool gaveUp: false
}
