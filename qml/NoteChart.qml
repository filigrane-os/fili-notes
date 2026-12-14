// A view as a chart: how many notes hold each value of one property (a select, a status, a list, a tag, a folder...), as
// horizontal bars, the most frequent first. Notes without the property count as "No value". The table stays the
// source: nothing of the chart is written in the `.base` file (the choice is kept in the state of use).
pragma ComponentBehavior: Bound
import QtQuick
import Fili.Carnet
import Fili.UI

Item {
    id: chart
    // Table of vault.rs, as for NoteTable
    property var data_: ({ columns: [], kinds: {}, rows: [] })
    property var schema: ({})
    // The column counted by ("" = the first that suits)
    property string by: ""
    // The column menu is the window's: it opens at a point of this item
    signal pickColumn(point at)

    readonly property var candidates: (data_.columns || []).filter(c => !c.startsWith("file."))
    readonly property string column: candidates.indexOf(by) >= 0 ? by : (candidates.find(c => ((schema || {})[c] || {}).type === "status") || candidates.find(c => ["select", "multi-select"].indexOf(((schema || {})[c] || {}).type) >= 0) || candidates[0] || "")

    function labelOf(c) { return c; }
    function colourOf(name) {
        const o = (((schema || {})[column] || {}).options || []).find(o => o.name === name);
        return o ? o.color : "";
    }
    function valuesOf(row) {
        const v = (row.values || {})[column];
        if (!v)
            return [];
        return v.kind === "list" ? v.items : v.text !== "" ? [v.text] : [];
    }
    // [{name, count}] largest first, the notes without a value last
    readonly property var counts: {
        const map = {};
        let none = 0;
        for (const row of (data_.rows || [])) {
            const vs = valuesOf(row);
            if (vs.length === 0)
                none++;
            for (const v of vs)
                map[v] = (map[v] || 0) + 1;
        }
        const list = Object.keys(map).map(name => ({ name: name, count: map[name], none: false }));
        list.sort((a, b) => b.count - a.count || a.name.localeCompare(b.name));
        if (none > 0)
            list.push({ name: Fili.tr("No value"), count: none, none: true });
        return list;
    }
    readonly property int most: counts.reduce((m, x) => Math.max(m, x.count), 1)

    Rectangle { anchors.fill: parent; color: FiliTheme.background }

    Row {
        id: head
        anchors { left: parent.left; leftMargin: FiliTheme.margin; top: parent.top; topMargin: FiliTheme.space3 }
        spacing: FiliTheme.space2
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Fili.tr("Notes by")
            color: FiliTheme.muted
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.size
        }
        FiliButton {
            anchors.verticalCenter: parent.verticalCenter
            label: chart.column === "" ? Fili.tr("Choose…") : chart.labelOf(chart.column)
            enabled: chart.candidates.length > 0
            onClicked: chart.pickColumn(mapToItem(null, 0, height))
        }
    }

    Text {
        visible: chart.candidates.length === 0 || (chart.data_.rows || []).length === 0
        anchors.centerIn: parent
        text: chart.candidates.length === 0 ? Fili.tr("This view has no property to count by") : Fili.tr("No notes in this view")
        color: FiliTheme.muted
        font.family: FiliTheme.font
        font.pixelSize: FiliTheme.size
    }

    ListView {
        id: bars
        anchors { top: head.bottom; topMargin: FiliTheme.space3; bottom: parent.bottom; left: parent.left; right: parent.right }
        clip: true
        model: chart.counts
        boundsBehavior: Flickable.StopAtBounds
        KineticScroll {}
        FiliScrollBar { flick: bars; anchors { top: bars.top; bottom: bars.bottom; right: bars.right } }
        delegate: Item {
            id: bar
            required property var modelData
            width: bars.width
            height: 32
            readonly property real labelWidth: Math.min(220, bars.width * 0.35)
            FiliChip {
                anchors { left: parent.left; leftMargin: FiliTheme.margin; verticalCenter: parent.verticalCenter }
                text: bar.modelData.name
                hue: bar.modelData.none ? "gray" : chart.colourOf(bar.modelData.name)
                maxWidth: bar.labelWidth - FiliTheme.space3
            }
            Rectangle {
                id: fill
                anchors { left: parent.left; leftMargin: FiliTheme.margin + bar.labelWidth; verticalCenter: parent.verticalCenter }
                height: 16
                radius: 3
                width: Math.max(3, (bar.width - FiliTheme.margin * 2 - bar.labelWidth - 48) * bar.modelData.count / chart.most)
                color: bar.modelData.none ? FiliTheme.muted : FiliTheme.accentColor
            }
            Text {
                anchors { left: fill.right; leftMargin: FiliTheme.space2; verticalCenter: parent.verticalCenter }
                text: String(bar.modelData.count)
                color: FiliTheme.text
                font.family: FiliTheme.font
                font.pixelSize: FiliTheme.size
            }
            Accessible.role: Accessible.StaticText
            Accessible.name: bar.modelData.name + ": " + bar.modelData.count
        }
    }
}
