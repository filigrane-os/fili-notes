// Scripted test of the block editor, run without a screen: `make test-editor`. Each step calls the editor the way a key
// or a click would, then checks the blocks and the file written. Prints PASS/FAIL lines and quits with the count of failures.
import QtQuick
import QtTest
import Fili.Carnet
import Fili.UI

Window {
    id: win
    width: 900
    height: 700
    visible: true
    readonly property bool kitReady: { FiliHost.backend = Fili; return true; }
    readonly property string file: Fili.startFile()
    property int failures: 0
    property int stepNo: 0
    property int waited: 0

    FiliBlockEditor { id: ed; anchors.fill: parent; path: win.file }
    SourceView { id: src; anchors.fill: parent; path: win.file; visible: false }

    function read() {
        const x = new XMLHttpRequest();
        x.open("GET", "file://" + file, false);
        x.send();
        return x.responseText;
    }
    function check(name, got, want) {
        if (got === want) {
            console.log("PASS " + name);
        } else {
            failures++;
            console.log("FAIL " + name + "\n  got:  " + JSON.stringify(got) + "\n  want: " + JSON.stringify(want));
        }
    }
    function texts() {
        const out = [];
        for (let i = 0; i < ed.model.count; i++)
            out.push(ed.model.get(i).kind + ":" + ed.model.get(i).text);
        return out.join("|");
    }
    // The column of each block, "- c0 c1 -"
    function cols() {
        const out = [];
        for (let i = 0; i < ed.model.count; i++) {
            const b = ed.model.get(i);
            out.push(b.region > 0 ? "c" + b.col : "-");
        }
        return out.join(" ");
    }
    // How many regions each block is in
    function ups() {
        const out = [];
        for (let i = 0; i < ed.model.count; i++)
            out.push(ed.columns.path(i).length);
        return out.join(" ");
    }
    // The outermost region of a block, and where its blocks start in the content of the list
    function region(i) {
        return ed.columns.regions[ed.columns.path(i)[0][0]];
    }
    function top(i) {
        return ed.columns.topOf(i) - ed.view.contentY + ed.view.y;
    }
    function viewY(i) {
        const it = ed.view.itemAtIndex(i);
        return it.drawnY + it.clearance;
    }
    // The blocks shown at the edges, "top / bottom"
    function pinned() {
        const of = l => l.map(p => p.rows.map(r => r.i).join()).join(" ");
        return of(ed.standing.top) + " / " + of(ed.standing.bottom);
    }
    function menu(from, to) {
        ed.selectBlocks(from, to);
        ed.menuTarget = { i: -1 };
    }
    function ids() {
        return ed.blockEntries().map(e => e.id || "");
    }
    function at(i) {
        const it = ed.view.itemAtIndex(i), p = it.drawing.mapToItem(ed, it.colX, it.clearance);
        return { x: Math.round(p.x), y: Math.round(p.y), w: Math.round(it.colW), h: it.natural };
    }
    // Drags the blocks from..to and lets them go at a point of the editor
    function drag(from, to, x, y) {
        ed.selectBlocks(from, to);
        ed.dragMove(ed.mapToItem(null, x, y));
        ed.dragEnd();
    }
    function edit(i) {
        return ed.view.itemAtIndex(i).editItem;
    }
    function key(i, k, mods) {
        return ed.key(i, { key: k, modifiers: mods || 0 }, edit(i));
    }

    // The block under a point of the window
    function under(y) {
        return ed.view.indexAt(ed.view.width / 2, ed.view.contentY + y);
    }
    property real reached: 0

    property string original: ""
    property string two: ""
    // Real mouse events, and the drawings of the block being edited
    TestEvent { id: mouse }
    property int drawn: 0
    Connections { id: watch; target: null; function onTextChanged() { win.drawn++; } }
    function click(item) {
        const p = item.mapToItem(win.contentItem, item.width / 2, item.height / 2);
        mouse.mouseMove(win.contentItem, p.x, p.y, 0, 0, 0);
        mouse.mousePress(win.contentItem, p.x, p.y, Qt.LeftButton, 0, 0);
        mouse.mouseRelease(win.contentItem, p.x, p.y, Qt.LeftButton, 0, 0);
    }
    // A click with Shift held, in the middle of an item
    function shiftClick(item, x) {
        const p = item.mapToItem(win.contentItem, x === undefined ? item.width / 2 : x, item.height / 2);
        mouse.mouseMove(win.contentItem, p.x, p.y, 0, 0, Qt.ShiftModifier);
        mouse.mousePress(win.contentItem, p.x, p.y, Qt.LeftButton, Qt.ShiftModifier, 0);
        mouse.mouseRelease(win.contentItem, p.x, p.y, Qt.LeftButton, Qt.ShiftModifier, 0);
    }
    // A drag of the handle of block `i` to the top quarter of block `to`
    function dragHandle(i, to) {
        const h = ed.view.itemAtIndex(i).handleItem, t = ed.view.itemAtIndex(to);
        const a = h.mapToItem(win.contentItem, h.width / 2, h.height / 2), b = t.mapToItem(win.contentItem, t.width / 2, t.height / 4);
        mouse.mouseMove(win.contentItem, a.x, a.y, 0, 0, 0);
        mouse.mousePress(win.contentItem, a.x, a.y, Qt.LeftButton, 0, 0);
        for (let k = 1; k <= 8; k++)
            mouse.mouseMove(win.contentItem, a.x, a.y + (b.y - a.y) * k / 8, 0, Qt.LeftButton, 0);
        mouse.mouseRelease(win.contentItem, a.x, b.y, Qt.LeftButton, 0, 0);
    }
    // The keyboard leaves the text of the blocks
    function title() {
        ed.selectBlocks(0, 0);
        ed.clearSelection();
    }

    readonly property var steps: [
        () => { ed.grabToImage(r => r.saveToFile(file + ".png")); },
        () => { original = read(); ed.pending = true; ed.saveNow(); check("save without change keeps the file", read(), original); },
        () => { edit(1).cursorPosition = 4; edit(1).insert(4, "X"); },
        () => { ed.saveNow(); check("typing changes only its block", read(), original.replace("Para one", "ParaX one")); },
        () => { edit(1).cursorPosition = 5; check("Enter is taken", key(1, Qt.Key_Return), true); },
        () => { check("Enter splits", texts(), "heading:Title|para:ParaX|para: one|bullet:a|bullet:b|para:end"); },
        () => { edit(2).cursorPosition = 0; key(2, Qt.Key_Backspace); },
        () => { check("Backspace merges", texts(), "heading:Title|para:ParaX one|bullet:a|bullet:b|para:end"); },
        () => { ed.undo(); },
        () => { check("undo the merge", texts(), "heading:Title|para:ParaX|para: one|bullet:a|bullet:b|para:end"); ed.undo(); },
        () => { ed.undo(); },
        () => { check("undo the split and the typing", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|para:end"); ed.redo(); },
        () => { check("redo", texts(), "heading:Title|para:ParaX one|bullet:a|bullet:b|para:end"); ed.undo(); },
        () => { edit(4).cursorPosition = 0; edit(4).remove(0, edit(4).length); edit(4).insert(0, "## "); },
        () => { check("shortcut ## makes a heading", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|heading:"); check("level", ed.model.get(4).level, 2); ed.undo(); },
        () => { check("undo the shortcut gives the emptied block back", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|para:"); ed.undo(); },
        () => { check("then its text", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|para:end"); },
        () => { edit(3).cursorPosition = 0; check("Tab indents", key(3, Qt.Key_Tab), true); },
        () => { ed.saveNow(); check("nested item written with a tab", read(), original.replace("- b", "\t- b")); ed.undo(); },
        () => { ed.selectBlocks(2, 3); check("copy of blocks", ed.markdownOf(ed.selFrom, ed.selTo + 1), "- a\n- b\n"); },
        () => { ed.moveBlocks(2, 2, 1); check("move blocks up", texts(), "heading:Title|bullet:a|bullet:b|para:Para one|para:end"); },
        () => { ed.saveNow(); check("moved blocks written", read(), "# Title\n\n- a\n- b\n\nPara one\n\nend\n"); ed.undo(); },
        () => { ed.selectBlocks(1, 2); ed.deleteSelection(); check("delete blocks", texts(), "heading:Title|bullet:b|para:end"); ed.undo(); },
        // Blocks selected while one of them is being typed in: the keys must go to the selection
        () => { win.requestActivate(); edit(1).forceActiveFocus(); },
        () => { check("typing in a block", edit(1).activeFocus, true); ed.selectBlocks(1, 3); },
        () => { check("selecting blocks takes the keys from the text", edit(1).activeFocus, false); check("and keeps the selection", ed.selTo - ed.selFrom, 2); ed.clearSelection(); },
        () => { ed.insertBlocks(4, JSON.parse(FiliMarkdown.blocks("> quoted\n\n- [ ] task\n"))); ed.changed("struct", 4); check("paste markdown", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|quote:quoted|todo:task|para:end"); },
        () => { ed.saveNow(); check("pasted blocks written", read(), "# Title\n\nPara one\n\n- a\n- b\n\n> quoted\n\n- [ ] task\n\nend\n"); ed.undo(); },
        () => { ed.saveNow(); check("back to the original", read(), original); },
        // Several lines pasted in a callout (or a quote, or code) stay in it
        () => { ed.insertBlocks(4, [Object.assign(ed.blank("callout"), { lang: "note", text: "in: " })]); ed.changed("struct", 4); },
        () => { FiliMarkdown.copyText("one\ntwo\n"); edit(4).forceActiveFocus(); edit(4).cursorPosition = 4; check("paste is taken", key(4, Qt.Key_V, Qt.ControlModifier), true); },
        () => { check("pasted inside the callout", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|callout:in: one\ntwo|para:end"); ed.undo(); },
        () => { ed.undo(); },
        // Kinds chosen with real keys: what the text field holds in rich text never ends in a block of plain text
        () => { ed.insertBlocks(4, [ed.blank("para")]); ed.changed("struct", 4); ed.focusBlock(4, 0); },
        () => { for (const c of "/code") mouse.keyClickChar(c, Qt.NoModifier, 0); },
        () => { mouse.keyClick(Qt.Key_Return, Qt.NoModifier, 0); },
        () => { check("/code gives an empty block of code", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|code:|para:end"); check("and an empty field", edit(4).text, ""); for (const c of "a <b>") mouse.keyClickChar(c, Qt.NoModifier, 0); },
        () => { check("code typed", ed.model.get(4).text, "a <b>"); ed.turnInto("text"); },
        () => { check("back to text", ed.model.get(4).kind + ":" + edit(4).getText(0, 99), "para:" + ed.model.get(4).text); edit(4).forceActiveFocus(); ed.turnInto("code"); },
        () => { check("and to code again", ed.model.get(4).kind + ":" + edit(4).text, "code:" + ed.model.get(4).text); check("without the source of the field", /DOCTYPE|qrichtext/.test(texts()), false); while (ed.model.get(4).kind !== "para" || ed.model.get(4).text !== "end") ed.undo(); },
        () => { check("all of it undone", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|para:end"); ed.insertBlocks(4, [ed.blank("para")]); ed.changed("struct", 4); ed.focusBlock(4, 0); },
        () => { for (const c of "```") mouse.keyClickChar(c, Qt.NoModifier, 0); },
        () => { check("``` gives an empty block of code", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|code:|para:end"); while (ed.model.get(4).kind !== "para" || ed.model.get(4).text !== "end") ed.undo(); },
        // The selected blocks become one block of the kind chosen
        () => { ed.selectBlocks(2, 3); ed.turnInto("todo"); },
        () => { check("selected blocks merged into one to-do", texts(), "heading:Title|para:Para one|todo:a\nb|para:end"); ed.saveNow(); check("written as one item", FiliMarkdown.readText(ed.path).indexOf("- [ ] a\n  b\n") > 0, true); check("read back as one", FiliMarkdown.parse(FiliMarkdown.readText(ed.path)).indexOf("a\\nb") > 0, true); ed.undo(); },
        () => { check("one undo step", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|para:end"); ed.selectBlocks(1, 3); ed.turnInto("code"); },
        () => { check("several kinds into one block of code", texts(), "heading:Title|code:Para one\na\nb|para:end"); ed.undo(); },
        () => { ed.selectBlocks(2, 3); ed.turnInto("h2"); },
        () => { check("a heading is one line", texts(), "heading:Title|para:Para one|heading:a b|para:end"); ed.undo(); },
        // The context menu: on the text being edited, then on a block
        () => { ed.clearSelection(); edit(1).forceActiveFocus(); edit(1).select(0, 4); },
        () => { ed.openContextMenu(1, edit(1).mapToItem(null, 5, 5)); },
        () => { check("the text keeps its selection under the menu", edit(1).selectedText, "Para"); ed.runContext("mark:~~"); },
        () => { check("formatted from the menu", texts().split("|")[1], "para:~~Para~~ one"); ed.undo(); },
        () => { edit(1).forceActiveFocus(); edit(1).select(0, 4); ed.openContextMenu(1, edit(1).mapToItem(null, 5, 5)); ed.runContext("copy"); },
        () => { check("copied", FiliMarkdown.clipboardText(), "Para"); ed.runContext("turn:quote"); },
        () => { check("only the block of the text turns", texts(), "heading:Title|quote:Para one|bullet:a|bullet:b|para:end"); ed.undo(); },
        () => { ed.clearSelection(); title(); ed.openContextMenu(2, Qt.point(300, 300)); },
        () => { check("on a block not being edited: the block menu", ed.selFrom + "-" + ed.selTo, "2-2"); ed.runContext("duplicate"); },
        () => { check("duplicated", texts(), "heading:Title|para:Para one|bullet:a|bullet:a|bullet:b|para:end"); ed.undo(); ed.clearSelection(); },
        // The type of a property
        () => { ed.insertBlocks(0, [Object.assign(ed.blank("front"), { text: "due: 2026-12-10\ntags: [a, b]" })]); ed.changed("struct", 0); },
        () => { ed.openTypeMenu(0, 0, "date", Qt.point(100, 100)); ed.setPropertyType("text"); ed.openTypeMenu(0, 1, "list", Qt.point(100, 100)); ed.setPropertyType("text"); },
        () => { check("made text", ed.model.get(0).text, "due: \"2026-12-10\"\ntags: a, b"); ed.openTypeMenu(0, 1, "text", Qt.point(100, 100)); ed.setPropertyType("list"); ed.openTypeMenu(0, 0, "text", Qt.point(100, 100)); ed.setPropertyType("check"); },
        () => { check("made a list and a box", ed.model.get(0).text, "due: false\ntags: [a, b]"); ed.undo(); ed.undo(); ed.undo(); ed.undo(); ed.undo(); },
        () => { check("all undone", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|para:end"); },
        () => { edit(1).cursorPosition = 0; edit(1).select(0, 4); key(1, Qt.Key_B, Qt.ControlModifier); },
        () => { check("Ctrl+B wraps the selection", ed.model.get(1).text, "**Para** one"); check("selection kept inside the marks", edit(1).selectedText, "Para"); },
        // The bar over a selection
        () => { ed.menu.visible = false; },
        () => { edit(1).forceActiveFocus(); edit(1).select(2, 6); },
        () => { check("the bar shows over a selection", ed.selectionBar.visible, true); check("bold is shown pressed", ed.selectionBar.active.join(), "mark:**"); ed.runBar("mark:**", ed.selectionBar.button("mark:**")); },
        () => { check("pressed again, the mark goes", ed.model.get(1).text, "Para one"); ed.runBar("mark:==", ed.selectionBar.button("mark:==")); },
        () => { check("highlighted from the bar", ed.model.get(1).text, "==Para== one"); ed.runBar("clear", ed.selectionBar.button("clear")); },
        () => { check("formatting cleared", ed.model.get(1).text, "Para one"); edit(1).select(0, 8); ed.runBar("case", ed.selectionBar.button("case")); ed.runContext("case:upper"); ed.menu.close(); },
        () => { check("upper case", ed.model.get(1).text, "PARA ONE"); ed.undo(); },
        () => { edit(1).forceActiveFocus(); edit(1).select(0, 4); ed.runBar("mark:**", ed.selectionBar.button("mark:**")); },
        () => { edit(1).deselect(); },
        () => { check("no selection, no bar", ed.selectionBar.visible, false); edit(1).select(2, 6); },
        () => { watch.target = edit(1); drawn = 0; },
        () => { check("a block at rest is not drawn again", drawn, 0); watch.target = null; click(ed.selectionBar.button("mark:~~")); },
        () => { check("a click on the bar applies the mark", ed.model.get(1).text, "**~~Para~~** one"); check("and the bar stays", ed.selectionBar.visible, true); click(ed.selectionBar.button("mark:~~")); },
        () => { check("clicked again, it goes", ed.model.get(1).text, "**Para** one"); },
        () => { check("the edited block keeps its source", ed.view.itemAtIndex(1).plain(), "**Para** one"); ed.undo(); },
        // Shift+click selects whole blocks, from the block being edited to the one clicked
        () => { ed.clearSelection(); edit(1).forceActiveFocus(); edit(1).cursorPosition = 2; },
        () => { shiftClick(edit(3), 4); },
        () => { check("Shift+click on another block selects the blocks between", ed.selFrom + "-" + ed.selTo, "1-3"); check("the text is not edited", edit(3).activeFocus, false); shiftClick(ed.view.itemAtIndex(4).handleItem); },
        () => { check("Shift+click on a handle extends the selection", ed.selFrom + "-" + ed.selTo, "1-4"); ed.clearSelection(); edit(1).forceActiveFocus(); edit(1).cursorPosition = 0; },
        () => { shiftClick(edit(1), 30); },
        () => { check("Shift+click in the block being edited stays a text selection", ed.blockMode, false); check("of its text", edit(1).selectedText.length > 0, true); },
        // The selected blocks move together, dragged by the handle of any of them
        () => { ed.selectBlocks(2, 3); dragHandle(3, 1); },
        () => { check("selected blocks dragged together", texts(), "heading:Title|bullet:a|bullet:b|para:Para one|para:end"); check("and still selected", ed.selFrom + "-" + ed.selTo, "1-2"); ed.undo(); },
        () => { edit(3).forceActiveFocus(); edit(3).cursorPosition = 0; key(3, Qt.Key_Tab); },
        () => { ed.selectBlocks(2, 3); dragHandle(3, 1); },
        () => { check("an indented item's handle drags the whole selection", texts(), "heading:Title|bullet:a|bullet:b|para:Para one|para:end"); ed.undo(); ed.undo(); ed.clearSelection(); },
        () => { check("back after the drags", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|para:end"); },
        () => { ed.saveNow(); src.open(); check("source view shows the file", src.children[0].contentItem.children[0].text, original); },
        () => { const e = src.children[0].contentItem.children[0]; e.insert(e.length, "\nadded\n"); src.saveNow(); ed.reload(); },
        () => { check("back to blocks reads the source edit", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|para:end|para:added"); ed.undo(); },
        () => { check("the source edit is one undo step", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|para:end"); ed.saveNow(); check("and the file follows", read(), original); },
        // Text without a file (a message being written), and what is sent
        () => { ed.openText("---\na: secret\n---\n\nHello **you** [[Page|there]]\n"); },
        () => { check("text opened without a file", ed.model.get(1).text, "Hello **you** [[Page|there]]"); edit(1).insert(edit(1).length, "!"); },
        () => { check("given back as Markdown", ed.text(), "---\na: secret\n---\n\nHello **you** [[Page|there]]!\n"); check("nothing waits to be written", ed.pending, false); ed.saveNow(); check("the file is not touched", read(), original); },
        () => { const out = JSON.parse(FiliMarkdown.convert(ed.text(), "")); check("converted to HTML", out.html.indexOf("<strong>you</strong> there!") > 0, true); check("without the properties", out.html.indexOf("secret") + out.text.indexOf("secret"), -2); ed.undo(); },
        () => { check("undo works in memory", ed.model.get(1).text, "Hello **you** [[Page|there]]"); },
        // Coloured text and styles (Fili Layout)
        () => { ed.openText("One two three\n\nend\n"); },
        () => { edit(0).forceActiveFocus(); edit(0).select(4, 7); },
        () => { ed.runBar("colour", ed.selectionBar.button("colour")); check("the colours open under the bar", ed.menu.visible, true); ed.menu.close(); ed.runContext("color:red"); },
        () => { check("coloured", ed.model.get(0).text, "One <!--fili: color=red-->two<!--/fili--> three"); check("the words stay selected", edit(0).selectedText, "two"); check("the bar says so", ed.selectionBar.active.join(), "colour"); },
        () => { check("the row keeps its source", ed.view.itemAtIndex(0).plain(), ed.model.get(0).text); check("drawn in the red of the theme", edit(0).text.toLowerCase().indexOf(FiliTheme.red.toString()) > 0, true); },
        () => { ed.runBar("colour", ed.selectionBar.button("colour")); ed.menu.close(); ed.runContext("fill:yellow"); },
        () => { check("with a background, one comment", ed.model.get(0).text, "One <!--fili: fill=yellow color=red-->two<!--/fili--> three"); ed.runBar("style", ed.selectionBar.button("style")); ed.menu.close(); ed.runContext("style-new"); },
        () => { check("the name is asked for", ed.valueCard.visible, true); ed.valueCard.field.text = "1"; check("a name starts with a letter", ed.valueCard.problem !== "", true); ed.valueCard.field.text = "To Check"; ed.valueCard.apply(); },
        () => { check("the look is a style of the note", ed.model.get(1).text, "One <!--fili: .to-check-->two<!--/fili--> three"); check("in its front matter", ed.model.get(0).kind + (ed.model.get(0).text.indexOf("to-check") > 0), "fronttrue"); check("still selected", edit(1).selectedText, "two"); check("the bar shows the style", ed.selectionBar.active.join(), "colour,style"); },
        () => { check("offered in the menu", ed.styleEntries(ed.lookAt(1, edit(1).selectionStart, edit(1).selectionEnd)).filter(e => e.checked).map(e => e.label).join(), "To check"); ed.undo(); },
        () => { check("one undo step", ed.model.get(0).text, "One <!--fili: fill=yellow color=red-->two<!--/fili--> three"); check("the style is gone", ed.styles.some(s => s.name === "to-check"), false); edit(0).forceActiveFocus(); edit(0).cursorPosition = ed.model.get(0).text.indexOf("wo"); key(0, Qt.Key_Return); },
        () => { check("Enter colours both halves", texts(), "para:One <!--fili: fill=yellow color=red-->t<!--/fili-->|para:<!--fili: fill=yellow color=red-->wo<!--/fili--> three|para:end"); edit(1).cursorPosition = 0; key(1, Qt.Key_Backspace); },
        () => { check("Backspace makes them one again", ed.model.get(0).text, "One <!--fili: fill=yellow color=red-->two<!--/fili--> three"); const t = ed.model.get(0).text; edit(0).remove(t.indexOf("two") + 2, t.length - 6); },
        () => { check("half a comment deleted is put back", ed.model.get(0).text, "One <!--fili: fill=yellow color=red-->tw<!--/fili--> three"); check("the row follows", ed.view.itemAtIndex(0).plain(), ed.model.get(0).text); },
        () => { const t = ed.model.get(0).text, a = t.indexOf("tw"); edit(0).select(a, a + 2); ed.runBar("colour", ed.selectionBar.button("colour")); ed.menu.close(); ed.runContext("color-other"); },
        () => { check("an exact colour is asked for", ed.valueCard.visible, true); ed.valueCard.field.text = "zz"; check("checked while typed", ed.valueCard.problem !== "", true); ed.valueCard.field.text = "F80"; ed.valueCard.apply(); },
        () => { check("an exact colour", ed.model.get(0).text, "One <!--fili: fill=yellow color=#ff8800-->tw<!--/fili--> three"); ed.runBar("clear", ed.selectionBar.button("clear")); },
        () => { check("Clear Formatting takes the colours away", ed.model.get(0).text, "One tw three"); ed.openText("ab <!--fili: color=red-->cd<!--/fili--> ef\n\n<!--fili: color=red-->gh<!--/fili-->\n\nend\n"); },
        // "ab " 0-3, comment 3-25, "cd" 25-27, comment 27-39, " ef" 39-42
        () => { edit(0).forceActiveFocus(); const e = edit(0); check("the comments take no room", [e.positionToRectangle(25).x - e.positionToRectangle(3).x, e.positionToRectangle(39).x - e.positionToRectangle(27).x].join(), "0,0"); check("the word does", e.positionToRectangle(27).x > e.positionToRectangle(25).x + 5, true); },
        () => { const e = edit(0); e.cursorPosition = 12; check("no stop inside a comment", e.cursorPosition, 3); check("the arrow goes on", key(0, Qt.Key_Right), false); check("from the text after it", e.cursorPosition, 25); e.cursorPosition = 39; key(0, Qt.Key_Left); check("and back", e.cursorPosition, 27); },
        () => { const e = edit(0); e.select(1, 3); key(0, Qt.Key_Right, Qt.ShiftModifier); check("Shift extends past it", e.selectionStart + "-" + e.selectionEnd, "1-25"); e.select(1, 30); check("nor a selection ending in one", e.selectionStart + "-" + e.selectionEnd, "1-27"); },
        () => { const e = edit(0); e.cursorPosition = 39; check("Backspace goes on", key(0, Qt.Key_Backspace), false); e.remove(e.cursorPosition - 1, e.cursorPosition); check("to the letter that is seen", ed.model.get(0).text, "ab <!--fili: color=red-->c<!--/fili--> ef"); },
        () => { edit(1).forceActiveFocus(); const e = edit(1); e.cursorPosition = 24; check("Right at the end goes out of the colour", key(1, Qt.Key_Right) + "," + (e.cursorPosition === e.length), "true,true"); check("then to the next block", key(1, Qt.Key_Right), true); },
        () => { check("which has the cursor", ed.current, 2); },
        () => { edit(1).forceActiveFocus(); edit(1).cursorPosition = 22; key(1, Qt.Key_Backspace); check("Backspace at the start joins the blocks", texts(), "para:ab <!--fili: color=red-->c<!--/fili--> ef<!--fili: color=red-->gh<!--/fili-->|para:end"); },
        // Columns
        () => { win.two = "top\n\n<!-- fili: begin columns=2 gap=l -->\na\n\nbb\n<!-- fili: break=column -->\nc\n<!-- fili: end -->\n\nunder\n"; ed.openText(win.two); },
        () => { check("a region is read", texts() + " " + cols(), "para:top|para:a|para:bb|para:c|para:under - c0 c0 c1 -"); check("and written back", ed.text(), win.two); },
        () => { const a = at(1), b = at(2), c = at(3), u = at(4); check("beside each other", [a.y === c.y, c.x > a.x + a.w, b.y > a.y, b.x === a.x].join(), "true,true,true,true"); check("the page goes on under the longest", u.y >= b.y + b.h - 1 && u.y <= b.y + b.h + 2, true); },
        () => { edit(0).forceActiveFocus(); key(0, Qt.Key_Down); },
        () => { check("Down goes into the columns", ed.current, 1); },
        () => { edit(2).forceActiveFocus(); edit(2).cursorPosition = 2; key(2, Qt.Key_Down); },
        () => { check("Down out of them", ed.current, 4); },
        () => { edit(3).forceActiveFocus(); key(3, Qt.Key_Up); },
        () => { check("Up out of them", ed.current, 0); },
        () => { edit(3).forceActiveFocus(); edit(3).cursorPosition = 0; key(3, Qt.Key_Backspace); },
        () => { check("Backspace at the top of a column joins nothing", texts() + " " + ed.current, "para:top|para:a|para:bb|para:c|para:under 2"); },
        () => { edit(3).forceActiveFocus(); edit(3).cursorPosition = 1; key(3, Qt.Key_Return); },
        () => { check("Enter stays in the column", cols(), "- c0 c0 c1 c1 -"); ed.undo(); },
        () => { check("undone", ed.text(), win.two); key(1, Qt.Key_Up, Qt.ControlModifier | Qt.ShiftModifier); },
        () => { check("moved up out of the region", texts() + " " + cols(), "para:top|para:a|para:bb|para:c|para:under - - c0 c1 -"); key(1, Qt.Key_Down, Qt.ControlModifier | Qt.ShiftModifier); },
        () => { check("and back", cols(), "- c0 c0 c1 -"); key(3, Qt.Key_Up, Qt.ControlModifier | Qt.ShiftModifier); },
        () => { check("one column left is no column", texts() + " " + cols(), "para:top|para:a|para:bb|para:c|para:under - - - - -"); check("nor a comment", ed.text(), "top\n\na\n\nbb\n\nc\n\nunder\n"); },
        () => { const t = at(1); drag(3, 3, t.x + t.w - 10, t.y + 12); },
        () => { check("a block dropped at the right of another", texts() + " " + cols(), "para:top|para:a|para:c|para:bb|para:under - c0 c1 - -"); check("is written", ed.text(), "top\n\n<!-- fili: begin columns=2 -->\na\n\n<!-- fili: break=column -->\nc\n<!-- fili: end -->\n\nbb\n\nunder\n"); },
        () => { const t = at(2); drag(3, 3, t.x + 20, t.y + t.h - 3); },
        () => { check("dropped in a column", texts() + " " + cols(), "para:top|para:a|para:c|para:bb|para:under - c0 c1 c1 -"); const t = at(1); drag(4, 4, t.x + t.w - 10, t.y + 12); },
        () => { check("a column between", texts() + " " + cols(), "para:top|para:a|para:under|para:c|para:bb - c0 c1 c2 c2"); check("counted", ed.text().indexOf("columns=3") > 0, true); check("no paragraph lost under the last", at(4).y > at(3).y, true); edit(4).forceActiveFocus(); edit(4).cursorPosition = 2; key(4, Qt.Key_Down); },
        () => { check("Down under columns that end the note", texts() + " " + cols(), "para:top|para:a|para:under|para:c|para:bb|para: - c0 c1 c2 c2 -"); ed.selectBlocks(1, 1); ed.menuTarget = { i: -1 }; ed.runContext("columns:none"); },
        () => { check("Remove Columns", cols(), "- - - - - -"); ed.openText("x\n"); },
        () => { edit(0).forceActiveFocus(); edit(0).cursorPosition = 1; key(0, Qt.Key_Return); },
        () => { edit(1).insert(0, "/2"); },
        () => { check("columns in the slash menu", ed.slashMenu.visible, true); key(1, Qt.Key_Return); },
        () => { check("made", texts() + " " + cols() + " " + ed.current, "para:x|para:|para:|para: - c0 c1 - 1"); edit(1).insert(0, "l"); check("the empty one is kept", ed.text(), "x\n\n<!-- fili: begin columns=2 -->\nl\n<!-- fili: end -->\n\n\n"); ed.selectBlocks(1, 1); ed.menuTarget = { i: -1 }; ed.runContext("columns:add"); },
        () => { check("Add Column", cols(), "- c0 c1 c2 -"); ed.openText(ed.text()); },
        () => { check("read again with its empty columns", cols(), "- c0 c1 c2"); edit(3).forceActiveFocus(); key(3, Qt.Key_Backspace); },
        () => { check("Backspace takes an empty column away", cols(), "- c0 c1"); ed.selectBlocks(1, 2); ed.duplicateSelection(); },
        () => { check("a region is copied whole", cols(), "- c0 c1 c0 c1"); check("apart from the first", ed.model.get(1).region !== ed.model.get(3).region, true); ed.anchors.rightMargin = win.width - 380; },
        () => { check("one under the other on a narrow page", at(2).y > at(1).y && at(2).x === at(1).x, true); ed.anchors.rightMargin = 0; },
        // ---- The look of a block (Fili Layout)
        () => { win.two = "<!-- fili: .boxed -->\n# Head\n\n<!-- fili: fill=yellow width=wide -->\n- a\n  - b\n- c\n\n<!-- fili: border=thin -->\n| x | y |\n| - | - |\n| 1 | 2 |\n\nend\n"; ed.openText(win.two); },
        () => {
            check("annotations are not in the text", texts().startsWith("heading:Head|bullet:a|bullet:b|bullet:c|table:"), true);
            check("written back as they were", ed.text(), win.two);
            const g = uid => (ed.groups[uid] || []).map(x => x.first + "" + x.last).join(";"), u = i => ed.model.get(i).uid;
            check("the frame of a list goes around its items", [g(u(1)), g(u(2)), g(u(3))].join(" "), "truefalse falsefalse falsetrue");
            const a = ed.view.itemAtIndex(1), h = ed.view.itemAtIndex(0);
            check("a wide list is wider than the column", a.wide.w > ed.columnWidth, true);
            check("a boxed heading is drawn in its box", h.wide.boxes.length, 1);
        },
        // Enter at the start of the first item, then the first item removed: the frame stays that of the list
        () => { edit(1).cursorPosition = 0; ed.split(1, 0, 0); },
        () => { check("an item before the first takes the frame", ed.text().indexOf("<!-- fili: fill=yellow width=wide -->\n-\n- a\n") > 0, true); ed.selectBlocks(1, 2); ed.deleteSelection(); },
        () => { check("the first item gone, the frame stays", ed.text().indexOf("<!-- fili: fill=yellow width=wide -->\n") > 0, true); ed.undo(); },
        () => { check("undone", ed.text().indexOf("width=wide -->\n-\n- a\n") > 0, true); },
        // The menu
        () => { ed.openText("one\n\n- a\n- b\n\n| x | y |\n| - | - |\n| 1 | 2 |\n"); },
        () => {
            const flat = l => l.reduce((o, e) => o.concat(e.children ? flat(e.children) : e.id ? [e] : []), []);
            const ids = flat(ed.layoutEntries(0, 0)).map(e => e.id);
            check("every entry has its own id", new Set(ids).size, ids.length);
            check("nothing on, the defaults are checked", flat(ed.layoutEntries(0, 0)).filter(e => e.checked).map(e => e.id).join(" "), "frame:style= frame:fill= frame:width= frame:align= frame:text= frame:padding= frame:margin= frame:border= frame:radius= frame:pin=");
            ed.selectBlocks(0, 3); ed.runLayout("frame:fill=blue", 0, 3);
        },
        () => { check("a background for several blocks, once for a list", ed.text(), "<!-- fili: fill=blue -->\none\n\n<!-- fili: fill=blue -->\n- a\n- b\n\n<!-- fili: fill=blue -->\n| x | y |\n| - | - |\n| 1 | 2 |\n"); ed.undo(); },
        () => { check("in one undo step", ed.text(), "one\n\n- a\n- b\n\n| x | y |\n| - | - |\n| 1 | 2 |\n"); ed.runLayout("frame:border=thick,red", 0, 0); },
        () => { ed.runLayout("frame:style=boxed", 0, 0); },
        () => { check("a style and a key", ed.text().split("\n")[0], "<!-- fili: .boxed border=thick,red -->"); ed.runLayout("frame-style", 0, 0); },
        () => { check("a name is asked for", ed.valueFor.what, "style"); ed.defineFrameStyle(ed.valueFor.uids, "Alarm", ed.valueFor.base, ed.valueFor.keys); },
        () => { check("a style made from the block", ed.text().startsWith("---\n") && ed.text().indexOf("\n<!-- fili: .alarm -->\none\n") > 0, true); ed.runLayout("frame:clear-look=", 1, 1); },
        () => { check("cleared", ed.text().indexOf("<!-- fili") < 0, true); },
        () => { ed.selectBlocks(1, 1); check("the menu opens on a block", ed.openLookMenu("layout"), true); },
        () => { ed.openText("<!-- fili: width=50% align=right -->\nshort\n\n<!-- fili: text=center padding=l -->\nmiddle\n\nplain\n"); },
        () => {
            const a = ed.view.itemAtIndex(0), b = ed.view.itemAtIndex(1), c = ed.view.itemAtIndex(2);
            check("half the column", Math.abs(a.wide.w - ed.columnWidth / 2) <= 1, true);
            check("against the right", Math.abs(a.wide.x + a.wide.w - a.colX - ed.columnWidth) <= 1, true);
            check("the text is centred", b.editItem.horizontalAlignment, Text.AlignHCenter);
            check("padding makes it taller", b.height > c.height + 20, true);
        },
        // ---- Blocks selected with the mouse while the page scrolls
        () => { ed.openText(Array.from({ length: 80 }, (x, i) => i % 9 ? "Line " + i : "Line " + i + " long enough to be folded ".repeat(12)).join("\n\n") + "\n"); },
        () => {
            ed.view.positionViewAtBeginning();
            const y = ed.view.itemAtIndex(1).mapToItem(win.contentItem, 0, 12).y;
            mouse.mouseMove(win.contentItem, 300, y, 0, 0, 0);
            mouse.mousePress(win.contentItem, 300, y, Qt.LeftButton, 0, 0);
            for (let k = 1; k <= 10; k++)
                mouse.mouseMove(win.contentItem, 300, y + (win.height - 3 - y) * k / 10, 0, Qt.LeftButton, 0);
            win.reached = ed.selTo;
            check("the selection goes to the block under the mouse", [ed.selFrom, ed.selTo].join(" "), "1 " + under(win.height - 3));
        },
        () => {},
        () => {},
        () => {
            check("the mouse still at the edge, it goes on", ed.selTo > win.reached, true);
            check("down to the block under the mouse", ed.selTo, under(win.height - 3));
            mouse.mouseMove(win.contentItem, 300, win.height + 200, 0, Qt.LeftButton, 0);
        },
        // As long as it takes on a busy machine
        () => { if (ed.selTo < 79 && ++win.waited < 100) win.stepNo--; },
        () => { check("out of the window, to the last block", [ed.selFrom, ed.selTo].join(" "), "1 79"); mouse.mouseMove(win.contentItem, 300, 300, 0, Qt.LeftButton, 0); win.reached = ed.view.contentY; },
        () => {},
        () => {
            check("away from the edge it stops", ed.view.contentY, win.reached);
            check("and the selection comes back", ed.selTo, under(300));
            mouse.mouseRelease(win.contentItem, 300, 300, Qt.LeftButton, 0, 0);
            win.reached = ed.selTo;
        },
        () => { check("kept once let go", [ed.selFrom, ed.selTo].join(" "), "1 " + win.reached); ed.clearSelection(); },
        // ---- Regions in one another: a box around columns
        () => { win.two = "top\n\n<!-- fili: begin .boxed -->\na\n\n<!-- fili: begin columns=2 -->\nb\n<!-- fili: break=column -->\nc\n<!-- fili: end -->\n\nd\n<!-- fili: end -->\n\nend\n"; ed.openText(win.two); },
        () => {
            check("regions in regions are read", texts() + " " + ups(), "para:top|para:a|para:b|para:c|para:d|para:end 0 1 2 2 1 0");
            check("and written back as they were", ed.text(), win.two);
            const t = at(0), a = at(1), b = at(2), c = at(3), d = at(4), e = at(5), r = region(1);
            check("the text is inside the box", [a.x > t.x, a.w < t.w, r.x <= t.x, d.x === a.x].join(), "true,true,true,true");
            check("the columns are in it too", [b.y === c.y, b.x === a.x, c.x + c.w <= a.x + a.w + 1, d.y > b.y].join(), "true,true,true,true");
            check("the box goes around all of them", [a.y > top(1) + r.top, top(1) + r.top + r.h >= d.y + d.h, e.y > d.y + d.h].join(), "true,true,true");
            edit(0).forceActiveFocus(); key(0, Qt.Key_Down, Qt.ControlModifier | Qt.ShiftModifier);
        },
        () => { check("moved down into the box", texts() + " " + ups(), "para:top|para:a|para:b|para:c|para:d|para:end 1 1 2 2 1 0"); key(0, Qt.Key_Down, Qt.ControlModifier | Qt.ShiftModifier); },
        () => { check("then past its neighbour", texts() + " " + ups(), "para:a|para:top|para:b|para:c|para:d|para:end 1 1 2 2 1 0"); key(1, Qt.Key_Down, Qt.ControlModifier | Qt.ShiftModifier); },
        () => { check("then into the columns", texts() + " " + ups() + " " + ed.model.get(1).col, "para:a|para:top|para:b|para:c|para:d|para:end 1 2 2 2 1 0 0"); ed.undo(); ed.undo(); ed.undo(); },
        () => { check("undone to the start", ed.text(), win.two); menu(2, 2); check("the box of a block in columns", ids().includes("boxes") && ids().includes("columns:add"), true); ed.runContext("box:select"); },
        () => { check("Select Box", [ed.selFrom, ed.selTo].join(), "1,4"); ed.duplicateSelection(); },
        () => { check("a box is copied whole", ups(), "0 1 2 2 1 1 2 2 1 0"); check("apart from the first", ed.model.get(1).region !== ed.model.get(5).region && ed.model.get(2).region !== ed.model.get(6).region, true); ed.undo(); },
        () => { menu(1, 1); ed.runContext("box-frame:fill=blue"); },
        () => { check("the look of the box", ed.text().split("\n")[2], "<!-- fili: begin .boxed fill=blue -->"); menu(3, 3); ed.runContext("box:none"); },
        () => { check("Remove Box leaves the columns", ups() + " " + cols(), "0 0 1 1 0 0 - - c0 c1 - -"); check("written", ed.text(), "top\n\na\n\n<!-- fili: begin columns=2 -->\nb\n<!-- fili: break=column -->\nc\n<!-- fili: end -->\n\nd\n\nend\n"); menu(1, 3); ed.runContext("box:make"); },
        () => { check("Put in a Box", ups(), "0 1 2 2 0 0"); check("the columns are in it", ed.text().startsWith("top\n\n<!-- fili: begin .boxed -->\na\n\n<!-- fili: begin columns=2 -->\nb\n"), true); win.original = ed.text(); ed.openText(win.original); },
        () => { check("read again", ed.text() === win.original && ups() === "0 1 2 2 0 0", true); menu(3, 3); ed.runContext("box:make"); },
        () => { check("a box in a column", ups() + " " + cols(), "0 1 2 3 0 0 - c0 c0 c0 - -"); ed.undo(); },
        () => { const t = at(1); drag(4, 4, t.x + 20, t.y + t.h - 3); },
        () => { check("dropped in a box", texts() + " " + ups(), "para:top|para:a|para:d|para:b|para:c|para:end 0 1 1 2 2 0"); ed.openText("x\n\n<!-- fili: begin fill=red -->\nwritten by hand\n\nend\n"); },
        () => { check("a region never closed is kept as text", ed.text(), "x\n\n<!-- fili: begin fill=red -->\nwritten by hand\n\nend\n"); },
        // ---- Pinned blocks
        () => { ed.openText(Array.from({ length: 90 }, (x, i) => (i === 3 || i === 20 ? "<!-- fili: pin=top -->\n" : i === 70 ? "<!-- fili: pin=bottom -->\n" : "") + "Line " + i).join("\n\n") + "\n"); ed.view.positionViewAtBeginning(); },
        () => {},
        () => { check("read", ed.pins.map(p => p.side + p.from).join(" "), "top3 top20 bottom70"); check("what is to come is at the bottom", pinned(), " / 70"); ed.view.contentY = viewY(4); },
        () => {},
        () => { check("what was passed is at the top", pinned(), "3 / 70"); ed.view.positionViewAtEnd(); },
        () => {},
        () => {},
        () => {
            check("one under the other", pinned(), "3 20 / ");
            check("no higher than they are", Math.abs(ed.standing.topTall - 2 * at(85).h) < 2, true);
            edit(80).forceActiveFocus(); ed.view.contentY = viewY(80) + 5; ed.clearPins(80);
        },
        () => { check("they do not cover the block being written", at(80).y >= ed.standing.topTall - 1, true); ed.focusBlock(3, 0); },
        () => {},
        () => { check("gone once the block is there", pinned(), " / 70"); ed.selectBlocks(5, 5); ed.menuTarget = { i: -1 }; ed.runContext("frame:pin=top"); },
        () => { check("Pin at the Top", ed.text().includes("<!-- fili: pin=top -->\nLine 5\n") && ed.pins.length === 4, true); ed.runContext("frame:pin="); },
        () => { check("and None", ed.pins.length, 3); ed.openText("<!-- fili: begin .boxed pin=top -->\nhead\n\n<!-- fili: begin columns=2 -->\nl\n<!-- fili: break=column -->\nr\n<!-- fili: end -->\n<!-- fili: end -->\n\n" + Array.from({ length: 60 }, (x, i) => "Line " + i).join("\n\n") + "\n"); },
        () => { ed.valueCard.close(); win.reached = region(0).h; ed.view.positionViewAtEnd(); },
        () => {},
        () => {},
        () => { check("a box is pinned whole", pinned(), "0,1,2 / "); check("as high as it is", Math.abs(ed.standing.topTall - win.reached) < 2, true); ed.grabToImage(r => r.saveToFile(file + ".pin.png")); },
        () => { mouse.mouseMove(win.contentItem, win.width / 2, 20, 0, 0, 0); mouse.mousePress(win.contentItem, win.width / 2, 20, Qt.LeftButton, 0, 0); mouse.mouseRelease(win.contentItem, win.width / 2, 20, Qt.LeftButton, 0, 0); },
        () => {},
        () => { check("a click goes to the block", ed.current + " " + pinned(), "0  / "); ed.openText("x\n"); },
        () => { check("no pin left", ed.pins.length + pinned(), "0 / "); }
    ]
    Timer {
        interval: 120
        repeat: true
        running: true
        onTriggered: {
            if (win.stepNo >= win.steps.length) {
                stop();
                console.log(win.failures === 0 ? "ALL PASSED" : win.failures + " FAILED");
                Qt.exit(win.failures);
                return;
            }
            win.steps[win.stepNo++]();
        }
    }
}
