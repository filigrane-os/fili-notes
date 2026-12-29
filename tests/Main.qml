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
    function edit(i) {
        return ed.view.itemAtIndex(i).editItem;
    }
    function key(i, k, mods) {
        return ed.key(i, { key: k, modifiers: mods || 0 }, edit(i));
    }

    property string original: ""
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
        () => { edit(1).forceActiveFocus(); edit(1).cursorPosition = 22; key(1, Qt.Key_Backspace); check("Backspace at the start joins the blocks", texts(), "para:ab <!--fili: color=red-->c<!--/fili--> ef<!--fili: color=red-->gh<!--/fili-->|para:end"); }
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
