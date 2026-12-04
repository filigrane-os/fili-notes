// Scripted test of the block editor, run without a screen: `make test-editor`. Each step calls the editor the way a key
// or a click would, then checks the blocks and the file written. Prints PASS/FAIL lines and quits with the count of failures.
import QtQuick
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
        () => { ed.insertBlocks(4, JSON.parse(FiliMarkdown.blocks("> quoted\n\n- [ ] task\n"))); ed.changed("struct", 4); check("paste markdown", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|quote:quoted|todo:task|para:end"); },
        () => { ed.saveNow(); check("pasted blocks written", read(), "# Title\n\nPara one\n\n- a\n- b\n\n> quoted\n\n- [ ] task\n\nend\n"); ed.undo(); },
        () => { ed.saveNow(); check("back to the original", read(), original); },
        () => { edit(1).cursorPosition = 0; edit(1).select(0, 4); key(1, Qt.Key_B, Qt.ControlModifier); },
        () => { check("Ctrl+B wraps the selection", ed.model.get(1).text, "**Para** one"); check("selection kept inside the marks", edit(1).selectedText, "Para"); },
        () => { check("the edited block keeps its source", ed.view.itemAtIndex(1).plain(), "**Para** one"); ed.undo(); },
        () => { ed.saveNow(); src.open(); check("source view shows the file", src.children[0].contentItem.children[0].text, original); },
        () => { const e = src.children[0].contentItem.children[0]; e.insert(e.length, "\nadded\n"); src.saveNow(); ed.reload(); },
        () => { check("back to blocks reads the source edit", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|para:end|para:added"); ed.undo(); },
        () => { check("the source edit is one undo step", texts(), "heading:Title|para:Para one|bullet:a|bullet:b|para:end"); ed.saveNow(); check("and the file follows", read(), original); },
        // Text without a file (a message being written), and what is sent
        () => { ed.openText("---\na: secret\n---\n\nHello **you** [[Page|there]]\n"); },
        () => { check("text opened without a file", ed.model.get(1).text, "Hello **you** [[Page|there]]"); edit(1).insert(edit(1).length, "!"); },
        () => { check("given back as Markdown", ed.text(), "---\na: secret\n---\n\nHello **you** [[Page|there]]!\n"); check("nothing waits to be written", ed.pending, false); ed.saveNow(); check("the file is not touched", read(), original); },
        () => { const out = JSON.parse(FiliMarkdown.convert(ed.text(), "")); check("converted to HTML", out.html.indexOf("<strong>you</strong> there!") > 0, true); check("without the properties", out.html.indexOf("secret") + out.text.indexOf("secret"), -2); ed.undo(); },
        () => { check("undo works in memory", ed.model.get(1).text, "Hello **you** [[Page|there]]"); }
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
