// The "/" menu: typed at the start of an empty block, it lists the kinds of block, filtered by the letters typed after
// the slash. Up/Down and Enter (or Tab) are sent here by the editor while it is open; Esc closes it. The same menu lists
// the notes after "[[" (`all` given by the editor).
import QtQuick
import Fili.UI

Rectangle {
    id: menu
    // Block being typed in, and the letters after the slash
    property int index: -1
    property string query: ""
    property int current: 0
    signal picked(var item)

    property int limit: 20
    property var all: [
        { id: "text", label: FiliHost.tr("Text"), hint: "", spec: { kind: "para" } },
        { id: "h1", label: FiliHost.tr("Heading 1"), hint: "#", spec: { kind: "heading", level: 1 } },
        { id: "h2", label: FiliHost.tr("Heading 2"), hint: "##", spec: { kind: "heading", level: 2 } },
        { id: "h3", label: FiliHost.tr("Heading 3"), hint: "###", spec: { kind: "heading", level: 3 } },
        { id: "bullet", label: FiliHost.tr("Bulleted List"), hint: "-", spec: { kind: "bullet", marker: "-" } },
        { id: "number", label: FiliHost.tr("Numbered List"), hint: "1.", spec: { kind: "number", marker: ".", number: 1 } },
        { id: "todo", label: FiliHost.tr("To-do List"), hint: "[]", spec: { kind: "todo", marker: "-", checked: false } },
        { id: "quote", label: FiliHost.tr("Quote"), hint: ">", spec: { kind: "quote" } },
        { id: "callout", label: FiliHost.tr("Callout"), hint: "> [!]", spec: { kind: "callout", lang: "note", title: "" } },
        { id: "code", label: FiliHost.tr("Code"), hint: "```", spec: { kind: "code", fence: "```" } },
        { id: "divider", label: FiliHost.tr("Divider"), hint: "---", spec: { kind: "rule" } },
        { id: "property", label: FiliHost.tr("Property"), hint: "Ctrl+;", spec: {} }
    ]
    readonly property var items: {
        const q = query.toLowerCase();
        return all.filter(it => q === "" || it.label.toLowerCase().indexOf(q) >= 0 || it.id.indexOf(q) === 0).slice(0, limit);
    }
    onItemsChanged: current = 0
    readonly property bool open: visible && items.length > 0

    function step(delta) {
        if (items.length > 0)
            current = (current + delta + items.length) % items.length;
    }
    function pick() {
        if (items.length > 0)
            picked(items[current]);
    }

    width: 240
    height: list.height + 2 * FiliTheme.space1
    radius: FiliTheme.radiusControl
    color: FiliTheme.surface
    border.color: FiliTheme.border
    border.width: FiliTheme.borderWidth
    z: 100
    opacity: items.length > 0 ? 1 : 0

    Column {
        id: list
        x: FiliTheme.space1
        y: FiliTheme.space1
        width: parent.width - 2 * FiliTheme.space1
        Repeater {
            model: menu.items
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: list.width
                height: 28
                radius: FiliTheme.radiusMark
                color: index === menu.current ? FiliTheme.selection : "transparent"
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: FiliTheme.space2
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width - 2 * FiliTheme.space2 - (modelData.hint !== "" ? 56 : 0))
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: modelData.label
                    color: FiliTheme.text
                    font.family: FiliTheme.font
                    font.pixelSize: FiliTheme.size
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: FiliTheme.space2
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.hint
                    color: FiliTheme.muted
                    font.family: FiliTheme.mono
                    font.pixelSize: FiliTheme.sizeSmall
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: menu.current = index
                    onClicked: menu.picked(modelData)
                }
            }
        }
    }
}
