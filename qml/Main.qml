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
            current.checkDisk();
            rescan();
        } else {
            current.saveNow();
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
    // The note shown, "" when none; "blocks" or "source"
    property string note: ""
    property string view: "blocks"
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
    // The one of the two views that holds the file
    readonly property var current: view === "blocks" ? editor : source
    property string notice: ""
    property string problem: ""
    Timer { interval: 4000; running: win.notice !== ""; onTriggered: win.notice = "" }

    // A view (table) takes the place of the list and of the note
    readonly property bool inView: filter.startsWith("view:")
    property var views: []
    // The notes of the vault in the trash, which takes the place of the list and of the note as a view does
    readonly property bool inTrash: filter === "trash"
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
    readonly property string filterLabel: filter === "" ? Fili.tr("All Notes") : inTrash ? Fili.tr("Trash") : inView ? filter.slice(5).split("/").pop().replace(/\.base$/, "") : filter.startsWith("tag:") ? "#" + filter.slice(4) : filter.slice(7)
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
        if (inView ? !views.some(v => v.rel === filter.slice(5)) : filter !== "" && !inTrash && !(filter.startsWith("tag:") ? tags : folders).some(x => x.name === filter.slice(filter.indexOf(":") + 1)))
            filter = "";
        if (inView)
            readTable();
        else if (!inTrash)
            notes = JSON.parse(vault.view(query, filter));
        favorites = JSON.parse(vault.view("", "")).filter(n => n.pinned).sort((a, b) => a.title.toLowerCase() < b.title.toLowerCase() ? -1 : 1);
        allPinned = favorites.map(n => n.path);
        editor.titles = JSON.parse(vault.titles());
        editor.backlinks = note !== "" ? JSON.parse(vault.backlinks(note)) : [];
        list.contentY = list.originY + Math.max(0, Math.min(y, list.contentHeight - list.height));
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
        }
        list.positionViewAtBeginning();
    }

    // The notes visited, for the chevrons of the header: those behind the one shown and those ahead, nearest last
    property var past: []
    property var ahead: []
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
            if (delta < 0) past = v.left; else ahead = v.left;
            return;
        }
        if (!openNote(v.path, true))
            return;
        const other = delta < 0 ? ahead : past;
        const kept = from !== "" ? other.concat([from]) : other;
        past = delta < 0 ? v.left : kept;
        ahead = delta < 0 ? kept : v.left;
    }

    // Shows a note; false when the one shown could not be written and stays. `travelling`: the history is already handled
    function openNote(path, travelling) {
        // From a view or the trash: back to the notes
        if (inView || inTrash)
            setFilter(folderOf(path));
        if (path === note)
            return true;
        current.saveNow();
        if (current.pending || !editor.open(path)) {
            problem = Fili.tr("This note could not be saved: %1").replace("%1", current.error);
            return false;
        }
        problem = "";
        if (!travelling && note !== "") {
            past = past.concat([note]).slice(-100);
            ahead = [];
        }
        note = path;
        Fili.setUiState("note", path);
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
    function openToday() {
        if (openAnswer(vault.daily()))
            Qt.callLater(() => current === editor && editor.focusBlock(editor.model.count - 1, -1));
    }
    function rename(name) {
        if (note === "")
            return;
        current.saveNow();
        if (current.pending)
            return;
        const r = JSON.parse(vault.renameNote(note, name));
        if (r.error) {
            problem = r.error;
            return;
        }
        problem = "";
        const old = note;
        past = past.map(x => x === old ? r.path : x);
        ahead = ahead.map(x => x === old ? r.path : x);
        note = r.path;
        editor.moved(r.path);
        // Links of the note to itself were rewritten in its file
        if (r.own) {
            if (view === "source")
                source.open();
            else
                editor.reload();
        }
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
        // Written first, so that the trash holds what is on screen
        current.saveNow();
        if (current.pending)
            return;
        source.discard();
        editor.discard();
        note = "";
        const error = vault.trashNote(path);
        reread();
        if (error !== "") {
            problem = error;
            openNote(path);
            return;
        }
        past = past.filter(x => x !== path);
        ahead = ahead.filter(x => x !== path);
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
    function togglePin() {
        setPin(note, !pinned);
    }
    // Pins or unpins any note; the one shown writes what waits first. False when it could not be done
    function setPin(path, on) {
        if (path === note) {
            current.saveNow();
            if (current.pending)
                return false;
        }
        const error = vault.setPinned(path, on);
        if (error !== "") {
            problem = error;
            return false;
        }
        if (path === note)
            current.checkDisk();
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
        current.saveNow();
        if (current.pending)
            return { ok: false, error: current.error };
        const r = JSON.parse(vault.capture(thought));
        if (r.error)
            return { ok: false, error: r.error };
        current.checkDisk();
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
        current.saveNow();
        if (current.pending)
            return;
        const shown = note;
        const r = JSON.parse(vault.renameFolder(folder, name));
        if (r.error) {
            problem = r.error;
            return;
        }
        problem = "";
        const moved = p => inside(p, folder) ? vault.root() + "/" + r.folder + p.slice(vault.root().length + 1 + folder.length) : p;
        past = past.map(moved);
        ahead = ahead.map(moved);
        if (shown !== "") {
            source.discard();
            editor.discard();
            note = "";
        }
        filter = "folder:" + r.folder;
        reread();
        setFilter("folder:" + r.folder);
        if (shown !== "")
            openNote(moved(shown), true);
    }
    // To the trash with what it holds: Restore brings it back
    function trashFolder(folder) {
        current.saveNow();
        if (current.pending)
            return;
        const shown = note;
        if (shown !== "" && inside(shown, folder)) {
            source.discard();
            editor.discard();
            note = "";
        }
        const error = vault.trashNote(vault.root() + "/" + folder);
        if (error === "") {
            past = past.filter(p => !inside(p, folder));
            ahead = ahead.filter(p => !inside(p, folder));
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
        if (shown) {
            current.saveNow();
            if (current.pending)
                return "";
        }
        const r = JSON.parse(vault.moveNote(from, folder));
        if (r.error) {
            problem = r.error;
            return "";
        }
        problem = "";
        past = past.map(p => p === from ? r.path : p);
        ahead = ahead.map(p => p === from ? r.path : p);
        if (shown)
            note = "";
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
    function linkDropped(drop, ticket) {
        const path = drop.getDataAsString("text/x-carnet-note") || draggedNote;
        draggedNote = "";
        const link = path !== "" ? vault.linkTo(path) : "";
        if (link !== "")
            editor.insertAt(ticket, link);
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
        // The note of the editor, changed under it: read again
        if (path === note)
            current.checkDisk();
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

    function step(n) {
        if (listed.length === 0)
            return;
        const at = listed.findIndex(x => x.path === note);
        openNote(listed[Math.max(0, Math.min(listed.length - 1, at < 0 ? 0 : at + n))].path);
    }
    function showView(v) {
        if (v === view)
            return;
        current.saveNow();
        if (current.pending)
            return;
        view = v;
        if (v === "source")
            source.open();
        else
            editor.reload();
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
        rescan();
        const asked = Fili.startFile(), last = Fili.uiState("note");
        const refused = asked !== "" && !asked.endsWith(".md");
        if (asked !== "" && !refused)
            openNote(asked);
        else if (notes.some(n => n.path === last))
            openNote(last);
        else if (notes.length > 0)
            openNote(notes[0].path);
        // Said last: opening the note shown instead clears the footer
        if (refused)
            refuse(asked);
        if (asked !== "" && Fili.startAtEnd())
            Qt.callLater(() => editor.focusBlock(editor.model.count - 1, -1));
        publishContext();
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

    // ---- Commands: the menu of the fili-bar and the assistant (fili-notes ctl) ------------------------------------
    readonly property var actions: ({
        "about": { on: () => true, run: () => aboutCard.show() },
        "settings": { on: () => true, run: () => Fili.openSettings() },
        "new-note": { on: () => true, run: () => win.newNote() },
        "today": { on: () => true, run: () => win.openToday() },
        "rename-note": { on: () => win.has(), run: rest => { if (rest !== "") { win.rename(rest); return; } win.showView("blocks"); editor.focusTitle(); } },
        "remind": { on: () => win.has() && win.view === "blocks", run: () => win.remind() },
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
        "restore-note": { on: () => win.inTrash && trashView_.chosen !== "", run: () => win.restore(trashView_.chosen) },
        "search": { on: () => true, run: rest => { win.searching = true; search.text = rest || search.text; search.focusField(); } },
        "filter": { on: () => win.listShown && !win.inView && !win.inTrash, run: rest => { if (rest !== "") win.listFilter = rest; listFilterField.focusField(); } },
        "tour": { on: () => true, run: () => { search.text = ""; win.setFilter(""); win.openAnswer(vault.tour()); } },
        "refresh": { on: () => true, run: () => { current.checkDisk(); win.rescan(); } },
        "show-all": { on: () => true, run: () => win.setFilter("") },
        "next-note": { on: () => !win.inTrash && win.listed.length > 0, run: () => win.step(1) },
        "previous-note": { on: () => !win.inTrash && win.listed.length > 0, run: () => win.step(-1) },
        "back": { on: () => win.past.length > 0, run: () => win.travel(-1) },
        "forward": { on: () => win.ahead.length > 0, run: () => win.travel(1) },
        "toggle-source": { on: () => win.has(), run: () => win.showView(win.view === "blocks" ? "source" : "blocks") },
        "undo": { on: () => win.lastDrop !== null && list.activeFocus || win.has() && win.view === "blocks", run: () => win.lastDrop !== null && list.activeFocus ? win.undoDrop() : editor.undo() },
        "redo": { on: () => win.has() && win.view === "blocks", run: () => editor.redo() },
        "add-link": { on: () => win.writing, run: () => editor.addLink() },
        "bold": { on: () => win.writing, run: () => editor.format("**") },
        "italic": { on: () => win.writing, run: () => editor.format("_") },
        "code": { on: () => win.writing, run: () => editor.format("`") },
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
        "close": { on: () => true, run: () => win.close() }
    })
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
                answer = { ok: true, vault: vault.root(), note: win.note, filter: win.filter, query: win.query, listFilter: win.listFilter, view: win.view, shown: win.listed.length, total: win.total };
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
            } else
                answer = { ok: false, error: "unknown command: " + verb };
            Fili.reply(id, JSON.stringify(answer));
        }
    }

    // ---- Shortcuts -------------------------------------------------------------------------------------------------
    // Text is being written somewhere: its own keys come first (Ctrl+B is bold in a block)
    readonly property bool typing: activeFocusItem !== null && activeFocusItem.cursorPosition !== undefined
    Shortcut { sequence: "Ctrl+W"; onActivated: win.runAction("close") }
    Shortcut { sequence: "Ctrl+Q"; onActivated: win.runAction("close") }
    Shortcut { sequence: "Ctrl+N"; onActivated: win.runAction("new-note") }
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
    Shortcut { sequence: "Alt+Left"; onActivated: win.runAction("back") }
    Shortcut { sequence: "Alt+Right"; onActivated: win.runAction("forward") }
    Shortcut { sequence: "Alt+Down"; onActivated: win.runAction("next-note") }
    Shortcut { sequence: "Alt+Up"; onActivated: win.runAction("previous-note") }
    Shortcut { sequence: "Ctrl+Shift+E"; onActivated: win.runAction("toggle-source") }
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
                ]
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
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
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
                    model: win.folders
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

        // ---- The list of notes ----------------------------------------------------------------------------------------
        Item {
            id: listPane
            anchors { top: toolbar.bottom; bottom: debug.top; left: side.right }
            visible: win.listShown && !win.inView && !win.inTrash
            width: win.listShown ? Math.max(200, Math.min(300, (win.width - side.width) * 0.3)) : 0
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
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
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
                            list.forceActiveFocus();
                            if (win.openNote(row.modelData.path) && mouse.button === Qt.RightButton)
                                noteMenu.open(p.x, p.y, [
                                    { id: "toggle-pin", label: row.modelData.pinned ? Fili.tr("Unpin") : Fili.tr("Pin"), hint: "Ctrl+Shift+P" },
                                    { id: "rename-note", label: Fili.tr("Rename"), hint: "F2" },
                                    { id: "move-note", label: Fili.tr("Move to Folder…") },
                                    { id: "export", label: Fili.tr("Export…") },
                                    { id: "print", label: Fili.tr("Print…"), hint: "Ctrl+P" },
                                    { id: "share", label: Fili.tr("Share…") },
                                    { separator: true },
                                    { id: "trash-note", label: Fili.tr("Move to Trash"), hint: Fili.tr("Del"), danger: true }
                                ]);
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
        Item {
            id: page
            anchors { top: toolbar.bottom; bottom: debug.top; left: listPane.right; right: parent.right }
            visible: !win.inView && !win.inTrash
            FiliBlockEditor {
                id: editor
                anchors.fill: parent
                visible: win.note !== "" && win.view === "blocks"
                onRenameRequested: name => win.rename(name)
                people: prefix => JSON.parse(Fili.people(prefix))
                // What can be inserted: files copied beside the notes, things of the other applications
                inserts: JSON.parse(Fili.inserts())
                importsFiles: true
                // A note dragged from the list or the Favorites: a link where it is dropped
                dropKeys: ["text/x-carnet-note"]
                onItemDropped: (key, drop, ticket) => win.linkDropped(drop, ticket)
                rowSources: ["@", "#", "heading"]
                resolveFile: target => Fili.fileOf(vault.root(), editor.path, target)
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
                        editor.offerRows(ticket, JSON.parse(vault.insertRows(trigger, query)));
                    else
                        Fili.requestRows(vault.root(), trigger, query, ticket);
                }
                onInsertRequested: (what, urls, ticket) => {
                    if (what === "files" || what === "clipboard-image") {
                        Fili.attach(vault.root(), editor.path, JSON.stringify(urls), false, ticket);
                        return;
                    }
                    insertDialog.what = what;
                    insertDialog.ticket = ticket;
                    insertDialog.open();
                }
                contacts: (type, text) => JSON.parse(Fili.contacts(type, text))
                linkDays: true
                onDayClicked: day => Fili.openDay(day)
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
                    const error = Fili.syncDate(win.note, key, after);
                    if (error !== "")
                        win.notice = error;
                }
                onFilesRequested: prop => {
                    attachDialog.prop = prop;
                    attachDialog.open();
                }
                onOpenLink: target => {
                    if (Fili.openAppLink(target))
                        return;
                    // `[[sheet.ods]]`: a file of the vault, not a note to make
                    const name = target.split("|")[0].split("#")[0].trim();
                    if (/\.[A-Za-z0-9]{1,5}$/.test(name) && !/\.md$/i.test(name)) {
                        const file = Fili.fileOf(vault.root(), editor.path, name);
                        if (file !== "") {
                            Fili.openFile(file, 0);
                            return;
                        }
                    } win.current.saveNow(); win.openAnswer(vault.resolve(target)); }
                onOpenNote: path => win.openNote(path)
                onSaved: reload_.restart()
                onConflicted: copy => { win.notice = Fili.tr("Changed by another program: your edits are in %1").replace("%1", copy.split("/").pop()); reload_.restart(); }
            }
            SourceView {
                id: source
                anchors.fill: parent
                path: win.note
                visible: win.note !== "" && win.view === "source"
                onSaved: reload_.restart()
                onConflicted: copy => { win.notice = Fili.tr("Changed by another program: your edits are in %1").replace("%1", copy.split("/").pop()); reload_.restart(); }
            }
            FiliEmptyState {
                anchors.fill: parent
                visible: win.note === ""
                text: Fili.tr("No note shown: Ctrl+N makes one")
            }
            // The list follows what was written, once the typing pauses
            Timer {
                id: reload_
                interval: 1200
                onTriggered: win.rescan()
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
            onActivated: id => win.runAction(id)
        }
        FiliMenu {
            id: trashMenu
            onActivated: id => win.runAction(id)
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
            title: Fili.tr("Add Files")
            fileMode: FileDialog.OpenFiles
            onAccepted: editor.addPropertyFiles(prop, selectedFiles)
        }
        // A file chosen for the note: copied beside the notes, then embedded or linked where the cursor was
        FileDialog {
            id: insertDialog
            property string what
            property int ticket
            readonly property var kinds: ({
                image: [Fili.tr("Images"), "*.png *.jpg *.jpeg *.gif *.webp *.svg *.bmp *.avif"],
                audio: [Fili.tr("Audio"), "*.m4a *.mp3 *.ogg *.oga *.opus *.flac *.wav"],
                video: [Fili.tr("Video"), "*.mp4 *.mkv *.webm *.mov *.avi *.ogv"],
                pdf: ["PDF", "*.pdf"]
            })
            title: Fili.tr("Add Files")
            fileMode: FileDialog.OpenFiles
            nameFilters: kinds[what] ? [kinds[what][0] + " (" + kinds[what][1] + " " + kinds[what][1].toUpperCase() + ")"] : [Fili.tr("All files") + " (*)"]
            onAccepted: Fili.attach(vault.root(), editor.path, JSON.stringify(Array.from(selectedFiles).map(String)), what === "pdf", ticket)
        }
        Connections {
            target: Fili
            function onCardReady(target, card) {
                editor.cards[target] = JSON.parse(card);
                editor.embedRev++;
            }
            function onPreviewReady(key, file) {
                editor.previews[key] = file;
                editor.embedRev++;
            }
            function onRowsReady(ticket, rows) {
                editor.offerRows(ticket, JSON.parse(rows));
            }
            function onAttached(ticket, markdown, error) {
                if (error !== "")
                    win.notice = error;
                if (markdown !== "")
                    editor.insertAt(ticket, markdown);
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
        current.saveNow();
        // A note that could not be written keeps the window, once: closing again gives up
        if (current.pending && !gaveUp) {
            gaveUp = true;
            close.accepted = false;
            problem = Fili.tr("This note could not be saved: close again to lose the last changes");
        }
    }
    property bool gaveUp: false
}
