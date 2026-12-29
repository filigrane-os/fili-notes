// Scripted test of the window, without a screen: `make test-window`. It drives the real Main.qml on a scratch vault and
// checks the files: what is written where when the note changes, renames, links, a change by another program, the trash.
import QtQuick
import QtTest
import Fili.UI
import Fili.Carnet

Item {
    id: test
    property var w: null
    property int failures: 0
    property var tv: null
    property var dp: null
    property string closedText: ""
    property int stepNo: 0
    property string root: ""
    property string copy: ""

    Component.onCompleted: w = Qt.createComponent("qrc:/qt/qml/Fili/Carnet/qml/Main.qml").createObject(null)

    function check(name, got, want) {
        if (got === want) {
            console.log("PASS " + name);
        } else {
            failures++;
            console.log("FAIL " + name + "\n  got:  " + JSON.stringify(got) + "\n  want: " + JSON.stringify(want));
        }
    }
    function file(rel) {
        return FiliMarkdown.readText(root + "/" + rel);
    }
    function exists(rel) {
        return FiliMarkdown.stamp(root + "/" + rel) !== "";
    }
    function type(text) {
        const e = w.current.view.itemAtIndex(0).editItem;
        e.forceActiveFocus();
        e.cursorPosition = e.length;
        e.insert(e.length, text);
    }
    function find(item, has, from) {
        for (let i = 0; i < item.children.length; i++) {
            const c = item.children[i];
            if (typeof has === "function" ? has(c) : c[has] !== undefined && c.visible)
                return c;
            const r = find(c, has);
            if (r)
                return r;
        }
        return null;
    }
    // The field of property `key` of the open note clicked, as the pointer does: its options picker
    function choose(key) {
        const line = find(w.current, c => c.choose !== undefined && c.modelData !== undefined && c.modelData.key === key);
        line.choose(line);
        return find(w.current, c => c.canCreate !== undefined && c.multi !== undefined);
    }
    // Real keys and clicks, sent to the window
    property var events: null
    function ev() {
        if (!events)
            events = Qt.createQmlObject("import QtTest; TestEvent {}", w.contentItem);
        return events;
    }
    function keys(text) {
        for (const c of text)
            ev().keyClickChar(c, 0, 0);
    }
    function press(key, mods) {
        ev().keyClick(key, mods || 0, 0);
    }
    function clickAt(item, x, y) {
        const p = item.mapToItem(w.contentItem, x, y);
        ev().mouseMove(w.contentItem, p.x, p.y, 0, 0, 0);
        ev().mousePress(w.contentItem, p.x, p.y, Qt.LeftButton, 0, 0);
        ev().mouseRelease(w.contentItem, p.x, p.y, Qt.LeftButton, 0, 0);
    }
    // Stays on the step that calls it until `done()`, 5 s at most: the check after it says what is wrong
    property int waited: 0
    function until(done) {
        if (!done() && ++waited < 25)
            stepNo--;
        else
            waited = 0;
    }
    function row(i) {
        return w.current.view.itemAtIndex(i);
    }
    // The row of a note in the list
    function listRow(name) {
        return find(w.contentItem, c => c.chosen !== undefined && c.modelData !== undefined && c.modelData.path === root + "/" + name && c.height === 62);
    }
    function rightAt(x, y) {
        ev().mouseMove(w.contentItem, x, y, 0, 0, 0);
        ev().mousePress(w.contentItem, x, y, Qt.RightButton, 0, 0);
        ev().mouseRelease(w.contentItem, x, y, Qt.RightButton, 0, 0);
    }
    function drag(item, dx, dy) {
        const p = item.mapToItem(w.contentItem, item.width / 2, item.height / 2);
        ev().mousePress(w.contentItem, p.x, p.y, Qt.LeftButton, 0, 0);
        ev().mouseMove(w.contentItem, p.x + dx / 2, p.y + dy / 2, 0, Qt.LeftButton, 0);
        ev().mouseMove(w.contentItem, p.x + dx, p.y + dy, 0, Qt.LeftButton, 0);
        ev().mouseRelease(w.contentItem, p.x + dx, p.y + dy, Qt.LeftButton, 0, 0);
    }
    // An item of a block by its objectName
    function named(row, name) {
        return find(w.current.view.itemAtIndex(row).drawing, c => c.objectName === name);
    }
    function hover(item, x, y) {
        const p = item.mapToItem(w.contentItem, x, y);
        ev().mouseMove(w.contentItem, p.x, p.y, 0, 0, 0);
    }
    function dayAhead(n) {
        return Qt.formatDate(new Date(Date.now() + n * 86400000), "yyyy-MM-dd");
    }
    function click(item) {
        clickAt(item, item.width / 2, item.height / 2);
    }
    function outside(name) {
        return root.slice(0, root.lastIndexOf("/")) + "/outside/" + name;
    }
    function log(name) {
        return FiliMarkdown.readText(root.slice(0, root.lastIndexOf("/")) + "/" + name);
    }
    function fresh(name, text) {
        FiliMarkdown.writeText(root + "/" + name, text);
        w.rescan();
        w.openNote(root + "/" + name);
    }
    function focusEnd(i) {
        const e = w.current.view.itemAtIndex(i).editItem;
        e.forceActiveFocus();
        e.cursorPosition = e.length;
        return e;
    }
    // The note on disk, without the blank line a note started empty keeps
    function saved() {
        w.current.saveNow();
        return file(rel()).trim() + "\n";
    }
    function shot(name) {
        w.current.grabToImage(r => r.saveToFile(root.slice(0, root.lastIndexOf("/")) + "/" + name + ".png"));
    }
    function labels(menu) {
        return menu.items.map(x => x.group ? x.group + ":" + x.label : x.label).join("|");
    }
    function rel() {
        return w.note.slice(root.length + 1);
    }
    // A real drag with the left button, from a point of `from` to the place of character `pos` of block `i` of the note
    // (pos < 0: under the last block)
    function dragInto(from, fx, fy, i, pos) {
        const a = from.mapToItem(w.contentItem, fx, fy);
        let b;
        if (pos < 0) {
            const last = row(w.current.model.count - 1);
            b = last.mapToItem(w.contentItem, last.width / 2, last.height + 30);
        } else {
            const e = row(i).editItem, r = e.positionToRectangle(pos);
            b = e.mapToItem(w.contentItem, r.x + 1, r.y + r.height / 2);
        }
        ev().mouseMove(w.contentItem, a.x, a.y, 0, 0, 0);
        ev().mousePress(w.contentItem, a.x, a.y, Qt.LeftButton, 0, 0);
        for (let k = 1; k <= 12; k++)
            ev().mouseMove(w.contentItem, a.x + (b.x - a.x) * k / 12, a.y + (b.y - a.y) * k / 12, 0, Qt.LeftButton, 0);
        dragged = w.draggedNote;
        ev().mouseRelease(w.contentItem, b.x, b.y, Qt.LeftButton, 0, 0);
    }
    property string dragged: ""
    // Files dropped from another application at the place of character `pos` of block `i` (an external drag cannot be
    // made without a screen: the event the editor's drop area receives)
    function dropFiles(urls, i, pos) {
        const e = row(i).editItem, r = e.positionToRectangle(pos);
        const p = e.mapToItem(w.current, r.x + 1, r.y + r.height / 2);
        return w.current.takeDrop({ x: p.x, y: p.y, keys: ["text/uri-list"], hasUrls: true, urls: urls, accept: () => {} });
    }

    readonly property var steps: [
        () => { root = w.note.slice(0, w.note.lastIndexOf("/")); check("opens the one note of the vault", rel(), "a.md"); w.newNote(); },
        () => { check("a new note", rel(), "Untitled.md"); check("listed", w.notes.length, 2); type("hello"); },
        // The note changes before the save timer: the typing goes to its own file
        () => { check("waiting to be written", w.current.pending, true); w.openNote(root + "/a.md"); },
        () => { check("written to the note that was typed in", file("Untitled.md"), "hello\n"); check("the other is untouched", file("a.md"), "see [[Later]]\n"); w.openNote(root + "/Untitled.md"); },
        () => { type("\u00a0again"); w.rename("Renamed: note"); },
        () => { check("renamed, the forbidden character left out", rel(), "Renamed note.md"); check("with what was typed", file("Renamed note.md"), "hello again\n"); check("old file gone", exists("Untitled.md"), false); w.rename("a"); },
        () => { check("never over another note", rel(), "Renamed note.md"); check("and says so", w.problem !== "", true); check("a kept", file("a.md"), "see [[Later]]\n"); w.openNote(root + "/a.md"); },
        () => { w.current.openLink("Later"); },
        () => { check("a link to a missing note makes it", rel(), "Later.md"); check("which knows who links to it", w.current.backlinks.map(m => m.title).join(","), "a"); type("mine"); },
        () => { FiliMarkdown.writeText(w.note, "theirs, from another program\n"); w.current.saveNow(); },
        () => { check("a change from outside is not overwritten", file("Later.md"), "theirs, from another program\n"); check("ours are kept beside", file("Later (conflict).md"), "mine\n"); check("and shown", w.current.view.itemAtIndex(0).plain(), "theirs, from another program"); FiliMarkdown.writeText(w.note, "changed again, longer than before it was\n"); w.current.checkDisk(); },
        () => { check("a change from outside is read back", w.current.view.itemAtIndex(0).plain(), "changed again, longer than before it was"); w.openToday(); },
        () => { check("today's note", /^\d{4}-\d\d-\d\d\.md$/.test(rel()), true); w.showView("source"); },
        () => { copy = rel(); w.current.children[0].contentItem.children[0].insert(0, "from source\n"); w.openNote(root + "/a.md"); },
        () => { check("the source view writes before leaving", file(copy), "from source\n"); check("and shows the next note", w.current.children[0].contentItem.children[0].text, "see [[Later]]\n"); w.showView("blocks"); },
        () => { w.openNote(root + "/Renamed note.md"); type("\u00a0last"); w.trash(); },
        () => { check("to the trash", exists("Renamed note.md"), false); check("not written again afterwards", w.rescan() || exists("Renamed note.md"), false); check("another note shown", w.note !== "" && rel() !== "Renamed note.md", true); w.runAction("show-trash"); },
        () => { check("listed in the trash", w.trashed.map(t => t.title).join(), "Renamed note"); check("no command on a note out of sight", w.runAction("trash-note").ok, false); w.restore(w.trashed[0].id); },
        () => { check("put back", file("Renamed note.md").indexOf("last") > 0, true); check("gone from the trash", w.trashed.length, 0); w.openNote(root + "/Renamed note.md"); check("a note opened leaves the trash", w.inTrash, false); w.trash(); },
        () => { w.pane.past = []; w.pane.ahead = []; w.openNote(root + "/a.md"); w.pane.past = []; w.openNote(root + "/Later.md"); w.openNote(root + "/" + copy); },
        () => { w.runAction("back"); check("back", rel(), "Later.md"); w.runAction("back"); check("back again", rel(), "a.md"); check("nothing further", w.past.length, 0); },
        () => { w.runAction("forward"); check("forward", rel(), "Later.md"); w.rename("Moved"); w.runAction("back"); w.runAction("forward"); check("the history follows a rename", rel(), "Moved.md"); },
        () => { w.openNote(root + "/a.md"); check("a new visit forgets what was ahead", w.ahead.length, 0); },
        () => { const all = w.notes.length; w.listFilter = "zzz-nothing"; check("the list filter hides", w.listed.length, 0); w.listFilter = "MOVÉD"; check("whatever the case and accents", w.listed.map(n => n.title).sort().join(","), "Moved,a"); check("a follows the rename", file("a.md"), "see [[Moved]]\n"); check("the folder is untouched", w.notes.length, all); w.setFilter(""); check("cleared by the sidebar", w.listFilter, ""); },
        () => { w.runAction("tour"); check("the tour", rel(), "Welcome.md"); check("with its content", file("Welcome.md").indexOf("# Welcome to Carnet") > 0, true); FiliMarkdown.writeText(w.note, "my own\n"); w.openNote(root + "/a.md"); w.runAction("tour"); check("never written over", file("Welcome.md"), "my own\n"); },
        () => { FiliMarkdown.writeText(root + "/Target.md", "target\n"); FiliMarkdown.writeText(root + "/Linker.md", "to [[Target|it]]\n"); w.rescan(); w.openNote(root + "/Target.md"); type("\u00a0more"); w.rename("Goal"); },
        () => { check("links follow a rename", file("Linker.md"), "to [[Goal|it]]\n"); check("and says so", w.notice !== "", true); check("what was typed went along", file("Goal.md"), "target more\n"); type("\u00a0again"); w.runAction("toggle-pin"); },
        () => { check("pinned, with what was typed", file("Goal.md"), "---\npinned: true\n---\ntarget more again\n"); check("first of the list", w.listed[0].title, "Goal"); check("known as pinned", w.pinned, true); w.runAction("toggle-pin"); },
        () => { check("unpinned", file("Goal.md"), "target more again\n"); w.runAction("new-from-template"); check("no template: says so", w.notice !== "", true); FiliMarkdown.writeText(root + "/Meeting tpl.md", ""); check("capture", w.capture("a thought\nsecond line").ok, true); },
        () => { w.openToday(); check("in today's note", /- \d\d:\d\d a thought\n  second line\n$/.test(file(rel())), true); type("\u00a0typed"); w.capture("later"); },
        () => { check("capture keeps what was being typed", /typed/.test(file(rel())) && /later\n$/.test(file(rel())), true); },
        () => { FiliMarkdown.writeText(root + "/Props.md", "body\n"); w.rescan(); w.openNote(root + "/Props.md"); w.runAction("add-property"); },
        () => { w.current.editProperties(0, { name: [0, "tags"] }); w.current.editProperties(0, { items: [0, ["x", "y"]] }); w.runAction("add-property"); },
        () => { w.current.editProperties(0, { name: [1, "done"] }); w.current.editProperties(0, { value: [1, "false"] }); w.current.editProperties(0, { check: [1, true] }); w.current.saveNow(); check("properties written as front matter", file("Props.md"), "---\ntags: [x, y]\ndone: true\n---\n\nbody\n"); w.current.moveBlocks(1, 1, 0); check("nothing goes above them", w.current.model.get(0).kind, "front"); },
        () => { w.current.editProperties(0, { remove: 1 }); w.current.editProperties(0, { remove: 0 }); w.current.saveNow(); check("the last one takes the block with it", file("Props.md"), "body\n"); w.current.undo(); w.current.saveNow(); check("undo brings it back", file("Props.md").indexOf("tags: [x, y]") > 0, true); },
        () => { FiliMarkdown.writeText(root + "/Long.md", "---\nsummary: short\n---\nbody\n"); w.rescan(); w.openNote(root + "/Long.md"); },
        () => {
            w.current.editProperties(0, { value: [0, "first line\n\nsecond: line"] });
            w.current.saveNow();
            check("a text of several lines is a literal block", file("Long.md").indexOf("---\nsummary: |-\n  first line\n  \n  second: line\n---\n") === 0, true);
            const f = find(w.current, c => c.objectName === "propertyText" && c.visible);
            check("shown in a field that wraps", f !== null && f.text, "first line\n\nsecond: line");
        },
        () => { w.current.checkDisk(); w.openNote(root + "/a.md"); w.openNote(root + "/Long.md"); },
        () => { const f = find(w.current, c => c.objectName === "propertyText" && c.visible); check("read back as one value", f !== null && f.text, "first line\n\nsecond: line"); },
        () => { FiliMarkdown.writeText(root + "/Links.md", "call\n"); w.rescan(); w.openNote(root + "/Links.md"); type("\u00a0@ann"); },
        () => {},
        () => { w.current.offerPeople(); },
        () => { const e = w.current.view.itemAtIndex(0).editItem; w.current.pickAt({ insert: JSON.parse(Fili.people("ann"))[0].insert }); w.current.saveNow(); check("a mention is a link", file("Links.md"), "call\u00a0[@Ann](mailto:ann@example.org) \n".replace("\u00a0", " ")); },
        () => { type("2026-12-10 14h30 **now**"); w.current.view.itemAtIndex(0).editItem.forceActiveFocus(); },
        () => { const line = w.current.datedLine(); check("the dated line", line.day + " " + line.time + " | " + line.title, "2026-12-10 14:30 | call Ann now"); w.runAction("remind"); check("reminder said", w.notice.indexOf("2026-12-10 14:30") >= 0, true); },
        () => { w.current.addFiles(["file://" + root.slice(0, root.lastIndexOf("/")) + "/outside/budget.ods"], 0); },
        () => {}, () => {},
        () => { w.current.saveNow(); check("a file dropped is copied and linked", file("Links.md").indexOf("\n[[budget.ods]]\n") > 0 && exists("attachments/budget.ods"), true); },
        () => { FiliMarkdown.writeText(root + "/Slash.md", "x\n"); w.rescan(); w.openNote(root + "/Slash.md"); const e = w.current.view.itemAtIndex(0).editItem; e.forceActiveFocus(); e.remove(0, e.length); e.insert(0, "/prop"); },
        () => { const e = w.current.view.itemAtIndex(0).editItem; w.current.key(0, { key: Qt.Key_Return, modifiers: 0 }, e); w.current.saveNow(); check("/property adds the first one", file("Slash.md").indexOf("---\nproperty:\n---") === 0, true); },
        () => { w.setFilter("tag:none"); w.reread(); check("a filter of nothing falls back", w.filter, ""); },
        () => { w.runAction("new-folder", "Work"); check("a new folder is listed and shown", w.folders.map(f => f.name).join() + " " + w.filter, "Work folder:Work"); w.setFilter(""); w.openNote(root + "/a.md"); w.moveNote("Work"); },
        () => { check("moved into the folder", rel(), "Work/a.md"); check("with its text", file("Work/a.md"), "see [[Moved]]\n"); check("gone from the root", exists("a.md"), false); w.moveNote(""); },
        () => { check("and back", rel(), "a.md"); w.runAction("export", root + "/out.html"); check("exported", file("out.html").indexOf("<h1>a</h1>") > 0, true); w.runAction("export", root + "/Goal.md"); check("never over a file from ctl", file("Goal.md"), "target more again\n"); check("and says so", w.problem !== "", true); },
        // ---- Sidebar ------------------------------------------------------------------------------------------------
        () => { FiliMarkdown.writeText(root + "/Deep.md", "deep\n"); w.rescan(); w.openNote(root + "/Deep.md"); w.moveNote("Work/Sub"); w.openNote(root + "/a.md"); },
        () => { check("a folder under its parent", w.folders.map(f => f.name).join(), "Work,Work/Sub"); w.foldFolder("Work"); check("folded, its folders are hidden", w.folderHidden("Work/Sub"), true); check("and kept", Fili.uiState("folded_folders"), "[\"Work\"]"); w.foldFolder("Work"); check("unfolded", w.folderHidden("Work/Sub"), false); },
        () => { w.setPin(root + "/Goal.md", true); check("a pinned note is a favorite", w.favorites.map(n => n.title).join(), "Goal"); w.setPin(root + "/Goal.md", false); check("and no more", w.favorites.length, 0); check("its file as it was", file("Goal.md"), "target more again\n"); },
        () => { const d = { getDataAsString: () => root + "/Goal.md" }; w.dropNote(d, "Work"); check("a note dropped on a folder moves there", exists("Work/Goal.md") && !exists("Goal.md"), true); check("and says how to undo it", w.notice.indexOf("Ctrl+Z") > 0, true); w.undoDrop(); check("undone", exists("Goal.md") && !exists("Work/Goal.md"), true); check("once", w.lastDrop, null); },
        () => { w.dropNote({ getDataAsString: () => root + "/Goal.md" }, "favorites"); check("dropped on the Favorites: pinned", file("Goal.md").indexOf("pinned: true") > 0, true); check("and listed there", w.favorites.map(n => n.title).join(), "Goal"); w.undoDrop(); check("unpinned by undo", file("Goal.md"), "target more again\n"); check("gone from the Favorites", w.favorites.length, 0); },
        () => {
            const item = find(w.contentItem, c => c.chosen !== undefined && c.modelData !== undefined && c.modelData.path === root + "/Work/Sub/Deep.md");
            const target = find(w.contentItem, c => c.parentFolder !== undefined && c.modelData.name === "Work");
            const a = item.mapToItem(w.contentItem, 40, 10), b = target.mapToItem(w.contentItem, 30, target.height / 2);
            ev().mouseMove(w.contentItem, a.x, a.y, 0, 0, 0);
            ev().mousePress(w.contentItem, a.x, a.y, Qt.LeftButton, 0, 0);
            for (let k = 1; k <= 10; k++)
                ev().mouseMove(w.contentItem, a.x + (b.x - a.x) * k / 10, a.y + (b.y - a.y) * k / 10, 0, Qt.LeftButton, 0);
            check("a note carried from the list", w.draggedNote, root + "/Work/Sub/Deep.md");
            ev().mouseRelease(w.contentItem, b.x, b.y, Qt.LeftButton, 0, 0);
        },
        () => { check("dragged onto a folder of the sidebar, moved", exists("Work/Deep.md") && !exists("Work/Sub/Deep.md"), true); check("not opened", rel(), "a.md"); press(Qt.Key_Z, Qt.ControlModifier); },
        () => { check("Ctrl+Z in the list puts it back", exists("Work/Sub/Deep.md"), true); },
        () => { FiliMarkdown.writeText(root + "/Tags.md", "---\ntags: [t01, t02, t03, t04, t05, t06, t07, t08, t09, t10, t11]\n---\nx\n"); FiliMarkdown.writeText(root + "/More.md", "---\ntags: [t11]\n---\nx\n"); w.rescan(); w.showAllTags(false); },
        () => { check("only the most used tags", w.topTags.length, w.tagsShown); check("the most used first in", w.topTags.some(t => t.name === "t11"), true); w.setFilter("tag:t10"); check("and the one shown", w.topTags.length, w.tagsShown + 1); w.setFilter(""); w.showAllTags(true); check("then all of them", w.topTags.length, w.tags.length); w.showAllTags(false); },
        () => { w.openNote(root + "/Tags.md"); w.trash(); w.openNote(root + "/More.md"); w.trash(); w.openNote(root + "/a.md"); },
        () => { w.openNote(root + "/Work/Sub/Deep.md"); w.trash(); w.openNote(root + "/a.md"); },
        () => { FiliMarkdown.writeText(root + "/Work/Task.md", "---\nstatus: open\ndone: false\n---\nbody\n"); w.rescan(); w.setFilter("folder:Work"); w.runAction("new-view", "Board"); },
        () => { check("a view is a file of the vault", file("Board.base").indexOf('file.inFolder("Work")') > 0, true); check("shown", w.filter, "view:Board.base"); check("with the properties as columns", w.tableData.columns.join(), "file.name,status,done"); check("no command on a note out of sight", w.runAction("trash-note").ok, false); w.setCell(root + "/Work/Task.md", "status", "text", "closed"); },
        () => { check("a cell writes its property only", file("Work/Task.md"), "---\nstatus: closed\ndone: false\n---\nbody\n"); check("and the table shows it", w.tableData.rows.filter(r => r.title === "Task")[0].values.status.text, "closed"); w.arrange(["file.name", "status"], "status", true); },
        () => { check("columns and sort are written in the view", /order:\n      - file.name\n      - status\n    sort:\n      - property: status\n        direction: DESC/.test(file("Board.base")), true); w.runAction("edit-view"); },
        () => { check("the filters, ready to be changed", w.runAction("edit-view").ok, true); w.saveView("Board.base", "Open", JSON.stringify({ folders: ["Work"], tags: [], conditions: [{ prop: "status", op: "is", value: "open" }] })); },
        () => { check("renamed and filtered", w.filter + " " + w.tableData.rows.length, "view:Open.base 0"); w.newNote(); },
        () => { check("a new note of the view, filed in it", /^Work\/Untitled/.test(rel()), true); check("with what the filters ask for", file(rel()).indexOf("status: open") > 0, true); w.setFilter("view:Open.base"); },
        () => { check("one of its rows", w.tableData.rows.length, 1); w.runAction("trash-view"); },
        () => { check("the view to the trash", exists("Open.base"), false); check("its notes stay", exists("Work/Task.md"), true); w.saveView("", "Free", JSON.stringify({ folders: ["Work"], tags: [], conditions: [] })); },
        () => { w.tableSort("status"); check("a sort is kept", file("Free.base").indexOf("property: status") > 0, true); check("without fixing the columns", file("Free.base").indexOf("order:"), -1); },
        () => { w.filterView([{ prop: "status", op: "lacks", value: "clos" }]); check("a filter of a column is kept in the view", file("Free.base").indexOf('!status.contains("clos")') > 0, true); check("and applies", w.tableData.rows.map(r => r.title).join(), "Untitled"); w.filterView([]); check("removed", w.tableData.rows.length, 2); },
        () => { w.current.propertyTypeChosen("status", "status"); check("a type is kept beside the notes", file(".carnet/properties.json").indexOf('"status"') >= 0, true); check("with its first options, then the values already used", w.schema.status.options.map(o => o.name).join(), "To do,In progress,Done,closed,open"); check("the note is not rewritten", file("Work/Task.md"), "---\nstatus: closed\ndone: false\n---\nbody\n"); },
        () => { w.setItems(root + "/Work/Task.md", "labels", ["x", "y"]); check("the values of a list", file("Work/Task.md").indexOf("labels: [x, y]") > 0, true); w.arrange(["file.name", "status", "labels"], "", false); },
        () => { w.setFilter("folder:Work"); w.renameFolder("Work", "Job"); },
        () => { check("a folder renamed", exists("Job/Task.md") && !exists("Work/Task.md"), true); check("and shown", w.filter, "folder:Job"); check("the view follows", file("Free.base").indexOf('file.inFolder("Job")') > 0, true); w.trashFolder("Job"); },
        () => { check("a folder to the trash", exists("Job/Task.md"), false); w.runAction("show-trash"); },
        () => { const dir = w.trashed.filter(t => t.directory)[0]; check("listed as a folder", dir && dir.title, "Job"); w.restore(dir.id); check("and put back", exists("Job/Task.md"), true); w.setFilter(""); w.trashFolder("Job"); w.runAction("show-trash"); },
        () => { const all = w.trashed.length; w.destroyThrown(w.trashed.filter(t => t.directory)[0].id); check("destroyed for good", w.trashed.length, all - 1); w.destroyThrown(""); },
        () => { FiliMarkdown.writeText(root + "/Auto.md", "---\nmail:\nwho: [x]\n---\nbody\n"); w.rescan(); w.openNote(root + "/Auto.md"); },
        () => { w.current.propertyTypeChosen("mail", "email"); w.current.propertyTypeChosen("who", "person"); },
        () => {
            const row = w.current.view.itemAtIndex(0);
            check("a field of the property", !!row, true);
            // Rolodex finds nobody when nothing is typed: the field still offers the people seen lately
            const picker = choose("mail");
            check("a click on the field opens the picker", picker.visible, true);
            check("the addresses of the contacts are offered", picker.options.map(o => o.name).join(), "ann@example.org,zoe@example.org");
            check("with whose they are", picker.options.map(o => o.hint).join(), "Ann,Zoé");
            check("and their picture, when it exists", picker.options.map(o => o.photo !== "").join(), "true,false");
            check("one address at most", picker.multi, false);
            check("an address is found as it is typed", picker.lookup("an").map(o => o.name).join(), "ann@example.org");
            check("with its picture too", picker.lookup("an")[0].photo !== "", true);
            check("by the start of the address too", picker.lookup("zoe@").map(o => o.name).join(), "zoe@example.org");
            picker.close();
            w.current.propertyTypeChosen("mail", "phone");
        },
        () => {
            const picker = choose("mail");
            check("the numbers, people with an address too", picker.options.map(o => o.name).join(), "+33622334455,+33611223344");
            check("a number is found by its name", picker.lookup("ann").map(o => o.name).join(), "+33611223344");
            check("or by its digits", picker.lookup("0622").map(o => o.name).join() + picker.lookup("62233").map(o => o.name).join(), "+33622334455");
            picker.close();
            const people = choose("who");
            check("people may be several", people.multi, true);
            check("the people seen lately are offered", people.options.map(o => o.name).join(), "x,Bob,Ann,Zoé");
            check("a person is found as it is typed", people.lookup("an").map(o => o.name).join(), "Ann");
            people.take("Ann");
            people.take("Bo");
            people.close();
        },
        () => {
            const line = find(w.current, c => c.known !== undefined && c.modelData !== undefined && c.modelData.key === "who");
            check("the people of the field", line.values.join(), "x,Ann,Bo");
            check("those of the address book, by their very name, can be opened", line.known.map(p => p.name + "=" + p.uid).join(), "Ann=1");
            w.current.propertyTypeChosen("mail", "email");
        },
        () => {
            const picker = choose("mail");
            picker.take("zoe@example.org");
            w.current.saveNow();
            check("an address chosen is written", file("Auto.md").indexOf("mail: zoe@example.org") > 0, true);
            check("and the picker closes", picker.visible, false);
            w.saveView("", "People", JSON.stringify({ folders: [], tags: [], conditions: [] }));
        },
        () => {
            const table = find(w.contentItem, c => c.press !== undefined && c.contacts !== undefined);
            const row = w.tableData.rows.filter(r => r.title === "Auto")[0];
            check("a row of the note in a view", !!row && !!table, true);
            table.press(row, "mail", table);
            const picker = find(table, c => c.canCreate !== undefined && c.multi !== undefined);
            check("a cell of type email offers the addresses", picker.visible + " " + picker.options.map(o => o.name).join(), "true ann@example.org,zoe@example.org");
            check("one address in a cell", picker.multi, false);
            check("found as typed in a cell", picker.lookup("an").map(o => o.name).join(), "ann@example.org");
            picker.take("ann@example.org");
        },
        () => {
            check("an address chosen in a cell is written", file("Auto.md").indexOf("mail: ann@example.org") > 0, true);
            const table = find(w.contentItem, c => c.press !== undefined && c.contacts !== undefined);
            table.press(w.tableData.rows.filter(r => r.title === "Auto")[0], "who", table);
            const picker = find(table, c => c.canCreate !== undefined && c.multi !== undefined);
            check("a cell of type person offers the people", picker.options.map(o => o.name).join(), "Ann,Bo,x,Bob,Zoé");
            check("several people in a cell", picker.multi, true);
            picker.close();
            w.setFilter("");
        },
        () => { check("the trash emptied", w.trashed.length, 0); check("without a problem", w.problem, ""); },
        () => { const d = find(w.contentItem, c => c.close !== undefined && c.visible && c.width > 800); if (d) d.close(); w.newNote(); },
        () => w.runAction("insert-table"),
        () => {},
        () => {
            const g = find(w.current, c => c.boxOf !== undefined);
            check("a new table is a grid", g !== null && g.valid && g.cols === 2 && g.nrows === 2, true);
            g.setCell(0, 0, "Fruit");
            g.setCell(0, 1, "Qty");
            g.setCell(1, 0, "apple");
            g.addRow(1);
            g.addColumn(2);
        },
        () => {
            const g = find(w.current, c => c.boxOf !== undefined);
            g.merge({ r0: 2, c0: 0, r1: 2, c1: 2 });
            g.setFill({ r0: 1, c0: 0, r1: 1, c1: 1 }, "yellow");
        },
        () => {
            const g = find(w.current, c => c.boxOf !== undefined);
            // The right click of the block must leave the cells to their own menu
            let row = g;
            while (row && row.gridded === undefined)
                row = row.parent;
            const area = find(row, c => c.z === 5 && c.acceptedButtons === Qt.RightButton);
            check("the cells keep their right click", area.mapToItem(g, area.width, 0).x <= 12, true);
            g.select(1, 0, 1, 1);
            g.openMenu(1, 0, g.mapToItem(null, 200, 60));
        },
        () => {}, () => {}, () => {}, () => {},
        () => {
            check("the table, its merge and its background in the file", file(rel()).trim(),
                "<!-- fili: merge=A3:C3 fill.yellow=A2,B2 -->\n| Fruit | Qty |     |\n| ----- | --- | --- |\n| apple |     |     |\n|       |     |     |");
        },
        // ---- Inserting ------------------------------------------------------------------------------------------
        () => { press(Qt.Key_Escape); },
        () => { w.setFilter(""); FiliMarkdown.copyText("https://example.org/page"); fresh("Insert.md", "\n"); },
        () => {}, () => { focusEnd(0); },
        () => { keys("/web"); },
        () => { check("/web offers the web link", labels(w.current.slashMenu), "Insert:Web Link"); press(Qt.Key_Return); },
        () => { check("the card takes the address of the clipboard", w.current.linkCard.visible + " " + w.current.linkCard.address.text, "true https://example.org/page"); keys("Doc"); shot("link-card"); },
        () => {}, () => { press(Qt.Key_Return); },
        () => { check("a web link", saved(), "[Doc](https://example.org/page)\n"); },
        () => { focusEnd(0); keys(" and words"); },
        () => { const e = focusEnd(0); e.select(e.length - 5, e.length); press(Qt.Key_V, Qt.ControlModifier); },
        () => { check("an address pasted over words", saved(), "[Doc](https://example.org/page) and [words](https://example.org/page)\n"); },
        () => { FiliMarkdown.copyText("nothing"); focusEnd(0); keys(" x"); },
        () => { const e = focusEnd(0); e.select(e.length - 1, e.length); check("Add Link of the menu", w.runAction("add-link").ok, true); },
        () => { check("opens the card on the selection", w.current.linkCard.visible + " " + w.current.linkCard.title.text, "true x"); keys("https://example.org/x"); },
        () => { press(Qt.Key_Return); },
        () => { check("and links it", saved().endsWith(" [x](https://example.org/x)\n"), true); },
        () => { focusEnd(0); press(Qt.Key_K, Qt.ControlModifier); },
        () => { check("Ctrl+K opens it too", w.current.linkCard.visible, true); press(Qt.Key_Escape); },
        () => { fresh("Slashes.md", "\n"); },
        () => {}, () => { focusEnd(0); },
        () => { keys("/"); },
        () => { check("the entries of Carnet", labels(w.current.slashMenu).indexOf("Insert:Web Link|Insert:Image|Insert:Audio|Insert:Video|Insert:File|Insert:PDF|Insert:Event|Insert:Contact|Insert:Conversation|Insert:Due Date") > 0, true); shot("slash"); },
        () => { for (let i = 0; i < 16; i++) press(Qt.Key_Down); },
        () => { const m = w.current.slashMenu; check("the list scrolls with the keys", m.current === 16 && m.items[16].label, "Web Link"); shot("slash-scrolled"); },
        () => {}, () => { press(Qt.Key_Escape); },
        () => { const e = focusEnd(0); e.remove(0, e.length); keys("/event"); },
        () => { press(Qt.Key_Return); },
        () => {}, () => {}, () => {},
        () => { check("the events to pick", w.current.insertPicker.visible && w.current.insertPicker.list.items.length, 1); shot("picker"); },
        () => {}, () => { press(Qt.Key_Return); },
        () => { check("an event is a link to its day", /^\[Quarter review, \d{4}-\d\d-\d\d\]\(agenda:\d{4}-\d\d-\d\d#ev1\)\n$/.test(saved()), true); },
        () => { w.current.openLink(saved().match(/\((agenda:[^)]*)\)/)[1]); },
        () => {}, () => {},
        () => { check("which opens Agenda on the day", /^--goto\n\d{4}-\d\d-\d\d\n$/.test(log("cal.log")), true); },
        () => { fresh("At.md", "\n"); },
        () => {}, () => { focusEnd(0); },
        () => { keys("@review"); },
        () => {}, () => {}, () => {}, () => {},
        () => { check("@ also offers events and conversations", w.current.completion.items.map(x => x.group).join(), "Events,Conversations"); shot("at"); },
        () => { press(Qt.Key_Down); press(Qt.Key_Return); },
        () => { check("a conversation", saved(), "[Review team](conversation:7)\n"); w.current.openLink("conversation:7"); },
        () => {}, () => {},
        () => { check("which opens it", log("im.log"), "open\n7\n"); },
        () => { FiliMarkdown.writeText(root + "/Plans.md", "# Goals\n\ntext #project\n\n## Next steps\n"); fresh("Tags.md", "\n"); },
        () => {}, () => { focusEnd(0); },
        () => { keys("see #pro"); },
        () => {}, () => {},
        () => { check("the tags of the vault, and a new one", labels(w.current.completion), "#project|#pro"); press(Qt.Key_Return); },
        () => { check("tag written", saved(), "see #project\n"); keys("[[Plans#ne"); },
        () => {}, () => {},
        () => { check("the headings of the note", labels(w.current.completion), "Next steps"); press(Qt.Key_Return); },
        () => { check("a link to a heading", saved(), "see #project [[Plans#Next steps]]\n"); fresh("Heading.md", "\n"); },
        () => {}, () => { focusEnd(0); },
        () => { keys("# Title"); },
        () => { check("# and a space stays the heading shortcut", saved(), "# Title\n"); fresh("Media.md", "\n"); },
        () => {}, () => { focusEnd(0); w.current.addFiles(["file://" + outside("green.svg"), "file://" + outside("plan.pdf")], 0); },
        () => {}, () => {}, () => {},
        () => { check("copied into the attachments and embedded", saved(), "![[green.svg]]\n\n![[plan.pdf]]\n"); check("both there", exists("attachments/green.svg") && exists("attachments/plan.pdf"), true); },
        () => {}, () => {}, () => { shot("embeds"); },
        () => { const card = find(w.current.view.itemAtIndex(1), c => c.what !== undefined && c.hit !== undefined); click(card.hit); },
        () => {}, () => {},
        () => { check("a click on the card opens the file", log("open.log").endsWith("/attachments/plan.pdf\n"), true); check("and does not edit", w.current.view.itemAtIndex(1).editItem.activeFocus, false); },
        () => { const row = w.current.view.itemAtIndex(1); const card = find(row, c => c.what !== undefined && c.hit !== undefined); clickAt(card, card.width - 20, 10); },
        () => { check("a click beside it shows the source", w.current.view.itemAtIndex(1).editItem.activeFocus, true); },
        () => { FiliMarkdown.writeText(outside("../image"), "not really a picture"); fresh("Paste.md", "\n"); },
        () => {}, () => { focusEnd(0); press(Qt.Key_V, Qt.ControlModifier); },
        () => {}, () => {}, () => {},
        () => { check("a picture pasted becomes an attachment", /^!\[\[Pasted image \d{14}\.png\]\]\n/.test(saved()), true); },
        () => { fresh("Missing.md", "![[nowhere.png]]\n\n![remote](https://example.org/x.png)\n"); },
        () => {}, () => {}, () => { shot("missing"); },
        // ---- Sizes, previews, playback --------------------------------------------------------------------------
        () => { fresh("Play.md", "\n"); },
        () => {}, () => { focusEnd(0); w.current.addFiles(["file://" + outside("clip.mp4"), "file://" + outside("green.svg")], 0); },
        () => {}, () => {}, () => {}, () => {}, () => {}, () => {},
        () => { check("a video and a picture", /^!\[\[clip[^\]]*\.mp4\]\]\n\n!\[\[green[^\]]*\.svg\]\]\n/.test(saved()), true); shot("video-preview"); },
        () => {}, () => { const g = named(0, "grip"); hover(g.parent, 20, 20); },
        () => { const g = named(0, "grip"); check("the grip shows on hover", g.visible, true); drag(g, -180, 0); },
        () => {}, () => { check("dragging the corner writes the width", saved().startsWith("![[clip.mp4|300]]\n"), true); },
        () => {}, () => { shot("resized"); },
        () => { click(named(0, "play")); },
        () => {}, () => {}, () => {}, () => {}, () => {}, () => {}, () => {}, () => {},
        () => {
            const picture = named(0, "picture");
            check("the video plays in the note", picture !== null && String(picture.source).endsWith(".bmp") && picture.status === Image.Ready, true);
            shot("video-playing");
        },
        () => {}, () => { click(named(0, "pause")); },
        () => {}, () => { w.current.openEmbed({ kind: "video", page: 0 }, w.current.resolveFile("clip.mp4")); },
        () => {}, () => {}, () => { check("a video opens in Cinema", log("video.log").endsWith("clip.mp4\n"), true); },
        // Floating: the blocks after a media run beside it
        () => { fresh("float.md", "![[green.svg]]\n\nbeside the picture\n\n- a list too\n\nsecond\n\nthird\n\nfourth\n\nfifth\n\nsixth\n\nbelow, wide again\n"); },
        () => {}, () => {}, () => { const r = row(0); const p = r.mapToItem(w.contentItem, r.width / 2, r.height / 2); rightAt(p.x, p.y); },
        () => {}, () => { click(find(w.contentItem, c => c.text === "Float Right" && c.visible)); },
        () => {}, () => {}, () => { check("floating is written above the media", saved().startsWith("<!-- fili: width=40% float=right -->\n![[green.svg]]\n"), true); },
        () => {
            const pic = row(0), first = row(1), last = row(8), col = w.current.view.itemAtIndex(1).editor.columnWidth;
            check("the float takes no height", pic.height <= 1, true);
            check("the text starts at its top", first.y - pic.y <= 1, true);
            check("beside it the text is narrower", first.drawing.parent !== null && first.insetRight > col / 3, true);
            check("under it the text is wide again", last.insetRight, 0);
            shot("float-right");
        },
        () => { w.current.floatCurrent("left"); },
        () => {}, () => {}, () => { check("moved to the left", saved().startsWith("<!-- fili: width=40% float=left -->"), true); check("text on its right", row(1).insetLeft > 0 && row(1).insetRight === 0, true); shot("float-left"); },
        () => { focusEnd(1); keys(" typed"); },
        () => {}, () => { check("the text beside is edited as usual", saved().includes("beside the picture typed"), true); },
        () => { focusEnd(0); },
        () => {}, () => { check("edited, it shows its source at full width", row(0).insetLeft === 0 && row(1).insetLeft === 0 && row(0).editItem.activeFocus, true); focusEnd(1); },
        () => {}, () => { check("floating again once left", row(1).insetLeft > 0, true); },
        () => { fresh("float-end.md", "text\n\n<!-- fili: float=right width=30% -->\n![[green.svg]]\n"); },
        // The picture is decoded in the background: as long as that takes, within 5 s
        () => {}, () => { until(() => row(1) && row(1).height > 50); }, () => { check("a float at the end keeps its height", row(1).height > 50, true); shot("float-end"); },
        () => { focusEnd(1); w.current.floatCurrent("none"); },
        () => {}, () => { check("not floating, the annotation goes", saved(), "text\n\n![[green.svg]]\n"); },
        // A long paragraph wraps beside a float, which is resized by its corner and stays drawn once scrolled past its block
        () => { fresh("float-long.md", "<!-- fili: float=right width=50% -->\n![[green.svg]]\n\n" + "a long paragraph that has to wrap beside the picture ".repeat(12) + "\n\n" + "filler\n\n".repeat(30)); },
        () => {}, () => {}, () => {
            const p = row(1);
            check("a long paragraph wraps beside it", p.editItem.width <= p.editor.columnWidth - p.insetRight && p.height > 100, true);
            shot("float-long");
        },
        () => { const g = named(0, "grip"); hover(g.parent, 20, 20); },
        () => { drag(named(0, "grip"), -120, 0); },
        () => {}, () => {
            const m = saved().match(/^<!-- fili: width=(\d+)% float=right -->\n!\[\[green\.svg\]\]\n/);
            check("dragging the corner of a float changes its share", m !== null && Number(m[1]) < 50, true);
        },
        () => { w.current.view.contentY = row(0).y + 30; },
        () => {}, () => { check("scrolled a little, the float is still drawn", named(0, "grip") !== null && row(0).drawing.visible, true); shot("float-scrolled"); },
        () => { fresh("float-card.md", "<!-- fili: float=left width=45% -->\n[@Ann](mailto:ann@example.org)\n\nbeside the card\n\nand more\n"); },
        () => {}, () => {}, () => {}, () => {}, () => {}, () => {}, () => { check("a card floats too", row(1).insetLeft > 0, true); shot("float-card"); },
        // ---- Drops on the text: notes of the list or the Favorites, files ---------------------------------------------
        () => { FiliMarkdown.writeText(root + "/Linked.md", "x\n"); FiliMarkdown.writeText(root + "/Starred.md", "x\n"); fresh("Drops.md", "one two\n\nend\n"); w.listFilter = "Linked"; },
        () => {}, () => {
            const item = find(w.contentItem, c => c.chosen !== undefined && c.modelData !== undefined && c.modelData.path === root + "/Linked.md");
            dragInto(item, 40, 10, 0, 3);
        },
        () => {}, () => { check("a note of the list carried over the text", dragged, root + "/Linked.md"); check("dropped on the text, linked where it fell", saved(), "one [[Linked]] two\n\nend\n"); check("the note stays open", rel(), "Drops.md"); w.listFilter = ""; w.setPin(root + "/Starred.md", true); },
        () => {}, () => {
            const item = find(w.contentItem, c => c.modelData !== undefined && c.modelData.path === root + "/Starred.md" && c.label === "Starred");
            dragInto(item, 30, item.height / 2, 0, -1);
        },
        () => {}, () => { check("a favorite carried over the text", dragged, root + "/Starred.md"); check("dropped under the last block, linked at the end", saved(), "one [[Linked]] two\n\nend [[Starred]]\n"); w.setPin(root + "/Starred.md", false); },
        () => {
            // While something is carried over the text (the drag moves the scene graph only with a screen: shown directly)
            const e = row(0).editItem, r = e.positionToRectangle(4), p = e.mapToItem(w.current, r.x + 1, r.y + r.height / 2);
            w.current.showDrop(p.x, p.y);
            const caret = find(w.current, c => c.objectName === "dropCaret");
            check("a caret shows where a drop would go", caret.visible && Math.abs(caret.mapToItem(e, 1, 0).x - r.x) < 2 && caret.width === 2, true);
            const last = row(1), q = last.mapToItem(w.current, last.width / 2, last.height + 40);
            w.current.showDrop(q.x, q.y);
            check("under the last block, at the end of its text", Math.abs(caret.mapToItem(last.editItem, 1, 0).x - last.editItem.positionToRectangle(last.editItem.length).x) < 2, true);
            w.current.takeDrop({ x: q.x, y: q.y, keys: ["text/plain"], hasUrls: false, accept: () => {} });
            check("a drop leaves no caret", caret.visible, false);
        },
        () => {
            FiliMarkdown.writeText(outside("todo.txt"), "list\n");
            check("a file dropped is taken", dropFiles(["file://" + outside("todo.txt")], 1, 0), true);
        },
        () => {}, () => {}, () => { check("a file that is not a media: a link where it fell", saved(), "one [[Linked]] two\n\n[[todo.txt]] end [[Starred]]\n"); check("copied into the attachments", exists("attachments/todo.txt"), true); },
        () => { dropFiles(["file://" + outside("green.svg")], 0, 3); },
        () => {}, () => {}, () => { check("a picture dropped in a paragraph: embedded after it", /^one \[\[Linked\]\] two\n\n!\[\[green[^\]]*\.svg\]\]\n\n\[\[todo\.txt\]\] end/.test(saved()), true); },
        // ---- Cards ----------------------------------------------------------------------------------------------
        () => { fresh("Cards.md", "[@Ann](mailto:ann@example.org)\n\n[Quarter review](agenda:" + dayAhead(2) + "#ev1)\n\n[Review team](conversation:7)\n"); },
        () => {}, () => {}, () => {}, () => {}, () => {}, () => {}, () => {}, () => {},
        () => { shot("cards"); },
        () => {}, () => {},
        // ---- Panes ----------------------------------------------------------------------------------------------
        () => {
            fresh("Panes.md", "first\n");
            check("one pane: no caption, nothing kept", w.severalPanes, false);
            w.runAction("split-right");
        },
        () => {
            const ps = w.allPanes();
            check("split right: two panes", ps.length, 2);
            check("both on the note", ps.map(p => p.note.slice(root.length + 1)).join("|"), "Panes.md|Panes.md");
            check("the new pane is the active one, at the right", w.pane === ps[1] && ps[1].x > ps[0].x, true);
            type("\u00a0typed");
            w.current.saveNow();
        },
        () => {}, () => {
            const ps = w.allPanes();
            const e = ps[0].editor.view.itemAtIndex(0).editItem;
            check("written by the active pane", file("Panes.md").trim(), "first typed");
            check("the other pane on the note shows it", e.getText(0, e.length).replace("\u00a0", " "), "first typed");
            check("no conflict copy", w.notes.filter(n => n.path.indexOf("Panes") >= 0).length, 1);
            fresh("Other.md", "other\n");
        },
        () => {
            const ps = w.allPanes();
            check("a note opened goes to the active pane", ps.map(p => p.note.slice(root.length + 1)).join("|"), "Panes.md|Other.md");
            check("each pane has its history", ps[1].past.length > 0 && ps[1].past[ps[1].past.length - 1] === root + "/Panes.md", true);
            w.runAction("pane-left");
            if (w.pane !== ps[0])
                ps[0].activate();
        },
        () => {
            const ps = w.allPanes();
            check("focus the pane on the left", w.pane === ps[0], true);
            check("the window follows the active pane", rel(), "Panes.md");
            w.savePanes();
            const kept = JSON.parse(Fili.uiState("panes"));
            check("the panes are kept", kept.dir + ":" + kept.a.note.slice(root.length + 1) + ":" + kept.b.note.slice(root.length + 1) + ":" + (kept.a.active === true), "right:Panes.md:Other.md:true");
            w.runAction("split-down");
        },
        () => {
            const ps = w.allPanes();
            check("split down: three panes, the new one under the first", ps.length === 3 && ps[1].y > ps[0].y && ps[1].note === ps[0].note, true);
            w.openNote(root + "/Play.md");
        },
        () => {}, () => { const g = named(0, "grip"); hover(g.parent, 20, 20); },
        () => {
            const g = named(0, "grip");
            check("with several panes, the note under the pointer still answers it", g.visible, true);
            check("the tools show on the pane under the pointer", w.toolsPane === w.pane, true);
            w.runAction("zoom-pane");
        },
        () => {
            check("zoom the pane", w.pane.width === w.allPanes().reduce((m, p) => Math.max(m, p.width), 0) && w.allPanes().filter(p => p.visible).length, 1);
            w.runAction("zoom-pane");
            w.runAction("close-pane");
        },
        () => {
            check("close pane", w.allPanes().length, 2);
            w.runAction("close");
        },
        () => {
            check("Ctrl+W closes the active pane first", w.allPanes().length, 1);
            check("the note stays in the last pane", w.pane !== null && w.note !== "", true);
            w.savePanes();
            check("one pane: nothing more kept", Fili.uiState("panes"), "");
            check("close pane is off with one pane", w.actions["close-pane"].on(), false);
        },
        // ---- Tasks ----
        () => {
            test.closedText = "x\n\n* [ ] Closed task 📅 " + dayAhead(3) + "\n\n|a|b|\n|-|-|\n";
            FiliMarkdown.writeText(root + "/closed.md", test.closedText);
            fresh("tasks.md", "Intro\n\n- [ ] Buy bread 📅 " + dayAhead(0) + "\n- [ ] Late ⏫ 📅 " + dayAhead(-2) + "\n- [ ] Someday\n\ntail  text\n");
            test.tv = find(w.contentItem, c => c.toggle !== undefined && c.tasks !== undefined && c.blockIn !== undefined);
            test.tv.setAll(false);
            w.runAction("show-tasks");
        },
        () => {
            check("tasks view shown", w.inTasks && test.tv !== null && test.tv.visible, true);
            check("by default only the tasks of the to-do lists", test.tv.tasks.some(t => t.path.endsWith("/tasks.md")), false);
            test.tv.setAll(true);
            check("include all notes: kept", Fili.uiState("tasksAll"), "true");
            const mine = test.tv.tasks.filter(t => t.path.endsWith("/tasks.md") || t.path.endsWith("/closed.md"));
            check("tasks grouped", mine.map(t => t.group + ":" + t.title).join(","), "overdue:Late,today:Buy bread,upcoming:Closed task,none:Someday");
            check("task priority and line", mine[0].priority + " " + mine[0].line, "high 4");
            w.contentItem.children[0].grabToImage(r => r.saveToFile(root.slice(0, root.lastIndexOf("/")) + "/tasks.png"));
            check("the list keeps the notes with open tasks", w.notes.every(n => n.title !== "a"), true);
            const closed = test.tv.tasks.find(t => t.title === "Closed task");
            check("tick a task of a closed note", test.tv.toggle(closed, true), true);
        },
        () => {
            check("closed note: only its line changes", file("closed.md"), test.closedText.replace("* [ ] Closed task 📅 " + dayAhead(3), "* [x] Closed task 📅 " + dayAhead(3) + " ✅ " + dayAhead(0)));
            const bread = test.tv.tasks.find(t => t.title === "Buy bread");
            check("tick a task of an open note", test.tv.toggle(bread, true), true);
        },
        () => {
            check("open note: ticked through the editor", w.editor.model.get(1).checked, true);
            check("open note: the done date in the file", file("tasks.md").split("\n")[2], "- [x] Buy bread 📅 " + dayAhead(0) + " ✅ " + dayAhead(0));
            check("the rest of the open note stays", file("tasks.md").split("\n").slice(3).join("\n"), "- [ ] Late ⏫ 📅 " + dayAhead(-2) + "\n- [ ] Someday\n\ntail  text\n");
            w.editor.setChecked(1, false);
        },
        () => {
            check("unticked in the editor: the done date goes", w.editor.model.get(1).text, "Buy bread 📅 " + dayAhead(0));
            w.editor.undo();
        },
        () => {
            check("one undo brings back the tick and its date", w.editor.model.get(1).checked + " " + w.editor.model.get(1).text, "true Buy bread 📅 " + dayAhead(0) + " ✅ " + dayAhead(0));
            const r = w.toggleTaskAt("5 " + root + "/tasks.md");
            check("ctl toggle-task", r.ok, true);
        },
        () => {
            check("ctl toggle-task ticks that line", w.editor.model.get(3).checked + " " + w.editor.model.get(3).text, "true Someday ✅ " + dayAhead(0));
            check("ctl toggle-task: wrong line", w.toggleTaskAt("1 " + root + "/tasks.md").ok, false);
            test.dp = find(w.contentItem, c => c.ask !== undefined && c.clicked !== undefined && c.picked !== undefined);
            w.editor.focusBlock(2, 0);
        },
        () => {
            w.runAction("due-date");
            check("due date: the calendar opens on the task's day", test.dp.visible && test.dp.opened === dayAhead(-2), true);
            test.dp.picked(dayAhead(5));
            test.dp.close();
        },
        () => {
            check("due date changed in the block", w.editor.model.get(2).text, "Late ⏫ 📅 " + dayAhead(5));
            test.dp.ask(w.editor, 4, null);
            test.dp.picked(dayAhead(1));
            test.dp.close();
        },
        () => {
            const b = w.editor.model.get(4);
            check("due date on a paragraph makes it a task", b.kind + " " + b.checked + " " + b.text, "todo false tail  text 📅 " + dayAhead(1));
            check("the date chip of a task opens its calendar", test.dp.clicked(w.editor, dayAhead(9), Qt.point(0, 0)), false);
            check("the \"/\" menu offers Due Date", JSON.parse(Fili.inserts()).some(x => x.id === "due"), true);
            w.runAction("show-all");
        },
        () => {
            check("back to all notes", w.inTasks, false);
        },
        // ---- To-do lists (TodoList.qml) ----
        () => {
            w.startView(["fili-notes", "--tasks"]);
            check("--tasks: the window starts on the Tasks view", w.inTasks, true);
            w.runAction("show-all");
            w.startView(["fili-notes"]);
            check("without --tasks: not the Tasks view", w.inTasks, false);
        },
        () => {
            // Another folder shown in the sidebar: the list still goes to Tasks/
            w.runAction("new-folder", "Shop");
        },
        () => {
            check("new list: a folder shown first", w.filter, "folder:Shop");
            check("new list: made and opened", w.newList("Groceries"), true);
        },
        () => {
            check("new list: in Tasks/ with type: todo", file("Tasks/Groceries.md"), "---\ntype: todo\n---\n\n- [ ] \n");
            check("new list: not in the folder shown", exists("Shop/Groceries.md"), false);
            check("new list: the folder shown left for all notes", w.filter, "");
            check("Tasks/ is a folder of the vault", w.folders.some(f => f.name === "Tasks"), true);
            check("Tasks/ is not among the folders of the sidebar", w.sideFolders.map(f => f.name).join(), "Shop");
            check("a note of Tasks/ stays in All Notes", w.notes.some(n => n.path === root + "/Tasks/Groceries.md"), true);
            w.query = "Groceries";
            check("and in the search", w.notes.some(n => n.path === root + "/Tasks/Groceries.md"), true);
            w.query = "";
            check("new list: shown as a list", w.view + " " + w.pane.todoNote, "list true");
            check("new list: the keyboard on its task", w.pane.list.currentIndex(), 1);
            keys("Milk");
            press(Qt.Key_Return);
            keys("Eggs");
        },
        () => {
            w.current.saveNow();
            check("list: Return adds a task below", file("Tasks/Groceries.md"), "---\ntype: todo\n---\n\n- [ ] Milk\n- [ ] Eggs\n");
            press(Qt.Key_Tab);
        },
        () => {
            w.current.saveNow();
            check("list: Tab makes a subtask", file("Tasks/Groceries.md").split("\n")[5], "\t- [ ] Eggs");
            press(Qt.Key_Backtab);
            press(Qt.Key_Return);
        },
        () => {
            check("list: an empty task under", w.editor.model.count, 4);
            press(Qt.Key_Backspace);
        },
        () => {
            w.current.saveNow();
            check("list: Backspace takes the empty task out", file("Tasks/Groceries.md"), "---\ntype: todo\n---\n\n- [ ] Milk\n- [ ] Eggs\n");
            press(Qt.Key_Z, Qt.ControlModifier);
        },
        () => {
            check("list: Ctrl+Z brings back the task", w.editor.model.count, 4);
            check("list: the keyboard stays in the list", w.pane.list.currentIndex() >= 0, true);
            press(Qt.Key_Z, Qt.ControlModifier | Qt.ShiftModifier);
        },
        () => {
            check("list: redo", w.editor.model.count, 3);
            const r = w.addTaskTo("groceries Bread --due 2026-12-31");
            check("ctl add-task, list open", r.ok, true);
        },
        () => {
            check("ctl add-task: through the editor", file("Tasks/Groceries.md"), "---\ntype: todo\n---\n\n- [ ] Milk\n- [ ] Eggs\n- [ ] Bread 📅 2026-12-31\n");
            check("ctl lists", JSON.stringify(w.todoLists.map(l => l.title + ":" + l.open)), JSON.stringify(["Groceries:3"]));
            check("ctl tasks --list", w.tasksAnswer("--list Groceries").tasks.map(t => t.title).join(","), "Bread,Milk,Eggs");
            check("ctl tasks: lists only by default", w.tasksAnswer("").tasks.every(t => t.list), true);
            check("ctl tasks --all", w.tasksAnswer("--all").tasks.some(t => !t.list), true);
            check("ctl add-task: unknown list", w.addTaskTo("Nope x").ok, false);
            fresh("Shopping.md", "see [[Groceries]]\n");
        },
        () => {
            w.current.openLink("Groceries");
        },
        () => {
            check("a link to a list of Tasks/ opens it, as a list", w.note + " " + w.view, root + "/Tasks/Groceries.md list");
            // A list with all kinds of text: what is not touched stays byte for byte
            test.closedText = "---\ntags: [home]\ntype: todo\n---\nSome  words first.\n\n- [ ] Pay rent #home ⏫ 📅 2026-12-31 ^rent\n* [X] Old done\n- [ ] Call  mum\n\n\n## Garden\n\n- [ ] Water\n\t- [ ] the roses\n\n> quote stays\n";
            fresh("Perso.md", test.closedText);
        },
        () => {
            const tl = w.pane.list;
            check("type: todo opens as a list", w.view, "list");
            check("list rows", JSON.stringify(tl.rowModel.count > 0 ? Array.from({ length: tl.rowModel.count }, (_, i) => tl.rowModel.get(i).type + ":" + tl.rowModel.get(i).text) : []),
                  JSON.stringify(["note:Some  words first.", "task:Pay rent #home", "task:Call  mum", "add:", "done:", "section:Garden", "task:Water", "task:the roses", "note:quote stays", "add:", "newsection:"]));
            w.pane.list.grabToImage(r => r.saveToFile(root.slice(0, root.lastIndexOf("/")) + "/todo-list.png"));
            const uid = w.editor.model.get(2).uid;
            tl.typed(uid, "Pay the rent #home");
        },
        () => {
            w.current.saveNow();
            check("list: words edited, fields and every other byte kept", file("Perso.md"), test.closedText.replace("Pay rent #home", "Pay the rent #home"));
            test.closedText = file("Perso.md");
            w.pane.list.setChecked(w.editor.model.get(7).uid, true);
        },
        () => {
            w.current.saveNow();
            check("list: tick, only its line changes", file("Perso.md"), test.closedText.replace("\t- [ ] the roses", "\t- [x] the roses ✅ " + dayAhead(0)));
            w.pane.list.toggleDone("top");
        },
        () => {
            const tl = w.pane.list;
            w.pane.list.grabToImage(r => r.saveToFile(root.slice(0, root.lastIndexOf("/")) + "/todo-done.png"));
            check("done tasks shown when asked", Array.from({ length: tl.rowModel.count }, (_, i) => tl.rowModel.get(i).text).indexOf("Old done") > 0, true);
            w.editor.undo();
            w.pane.list.addSection();
        },
        () => {
            w.pane.list.typedHeading(w.editor.model.get(w.editor.model.count - 1).uid, "Later");
            w.current.saveNow();
            check("list: a new section at the end", file("Perso.md").endsWith("> quote stays\n\n## Later\n"), true);
            w.editor.undo();
            w.editor.undo();
            w.runAction("toggle-list");
        },
        () => {
            w.current.saveNow();
            check("undo: the file as it was", file("Perso.md"), test.closedText);
            check("show as text: the blocks", w.view, "blocks");
            check("show as text: kept", w.asText.indexOf(w.note) >= 0, true);
            w.openNote(root + "/tasks.md");
        },
        () => {
            check("a plain note: the blocks", w.view + " " + w.pane.todoNote, "blocks false");
            check("show as list: off for a plain note", w.actions["toggle-list"].on(), false);
            w.openNote(root + "/Perso.md");
        },
        () => {
            check("a list shown as text stays text", w.view, "blocks");
            w.runAction("toggle-list");
        },
        () => {
            check("show as list again", w.view + " " + (w.asText.indexOf(w.note) < 0), "list true");
            w.runAction("toggle-source");
        },
        () => {
            check("Markdown source of a list", w.view, "source");
            w.runAction("toggle-source");
        },
        () => {
            check("back from the source: the list", w.view, "list");
            w.openNote(root + "/a.md");
        },
        () => {
            const r = w.addTaskTo("Perso Plant tulips");
            check("ctl add-task, list closed", r.ok, true);
            check("ctl add-task: at the end of the file", file("Perso.md"), test.closedText + "\n- [ ] Plant tulips\n");
            w.runAction("show-tasks", "Groceries");
        },
        () => {
            check("Tasks of one list", test.tv.listPath.endsWith("/Groceries.md") && test.tv.tasks.every(t => t.path.endsWith("/Groceries.md")), true);
            w.contentItem.children[0].grabToImage(r => r.saveToFile(root.slice(0, root.lastIndexOf("/")) + "/tasks-list.png"));
            w.runAction("show-tasks");
        },
        () => {
            check("Tasks of every list", test.tv.listPath, "");
            w.runAction("show-all");
        },
        // A title being edited, then a click in the list: the title is written first, and the list rebuilt under the click
        () => { fresh("Clicked.md", "clicked\n"); fresh("Draft.md", "draft\n"); },
        () => { w.editor.focusTitle(); },
        () => { keys("Kept title"); click(listRow("Clicked.md")); },
        () => {
            check("a click in the list writes the title being edited", exists("Kept title.md") && !exists("Draft.md"), true);
            check("and opens the note clicked", rel(), "Clicked.md");
            w.openNote(root + "/Kept title.md");
        },
        () => { w.editor.focusTitle(); },
        () => { keys("Same note"); click(listRow("Kept title.md")); },
        () => {
            check("its own row clicked: renamed", exists("Same note.md") && !exists("Kept title.md"), true);
            check("its own row clicked: still open, no error", rel() + w.problem, "Same note.md");
        },
        () => { w.editor.focusTitle(); },
        () => {
            keys("Menu note");
            const r = listRow("Same note.md"), p = r.mapToItem(w.contentItem, r.width / 2, r.height / 2);
            rightAt(p.x, p.y);
        },
        () => {
            check("a right click on it: renamed, still open", rel() + w.problem, "Menu note.md");
            check("and its menu shows", find(w.contentItem, c => c.visible && c.text === Fili.tr("Move to Trash")) !== null, true);
        },
        () => {}
    ]
    Timer {
        interval: 200
        repeat: true
        running: true
        onTriggered: {
            if (test.stepNo >= test.steps.length) {
                stop();
                console.log(test.failures === 0 ? "ALL PASSED" : test.failures + " FAILED");
                Qt.exit(test.failures);
                return;
            }
            test.steps[test.stepNo++]();
        }
    }
}
