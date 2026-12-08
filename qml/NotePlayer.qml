// The player of a note: what FiliBlockEditor creates on a click on play (`source`, `video`). Space of the frame is the
// picture; a bar under it (or the whole card for a sound) has play, the position and the time.
import QtQuick
import Fili.UI
import Fili.Carnet

Item {
    id: player
    property string source: ""
    property bool video: false
    property alias screen: screen
    property bool failed: false

    onSourceChanged: if (source !== "") failed = !screen.open(source, video)

    function clock(s) {
        const t = Math.max(0, Math.floor(s));
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0");
    }

    Timer {
        interval: 33
        repeat: true
        running: player.visible && !player.failed && player.source !== ""
        onTriggered: screen.tick(Math.round(picture.width), Math.round(picture.height))
    }
    // A click on the picture pauses; presses do not go to what is under the player
    MouseArea {
        anchors.fill: parent
        onClicked: if (player.video) screen.toggle()
    }
    NoteScreen { id: screen }
    Image {
        id: picture
        objectName: "picture"
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: bar.top }
        visible: player.video
        source: screen.frame
        cache: false
    }
    Rectangle {
        id: bar
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: player.video ? 36 : player.height
        color: FiliTheme.surface
        Item {
            id: button
            objectName: "pause"
            width: 36
            height: parent.height
            Accessible.role: Accessible.Button
            Accessible.name: screen.playing ? Fili.tr("Pause") : Fili.tr("Play")
            // Two bars for pause, the triangle for play
            Row {
                anchors.centerIn: parent
                visible: screen.playing
                spacing: 4
                Repeater { model: 2; Rectangle { width: 4; height: 14; color: FiliTheme.accentColor } }
            }
            FiliIcon { anchors.centerIn: parent; visible: !screen.playing; name: "play"; size: 18; color: FiliTheme.accentColor }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: screen.toggle() }
        }
        Item {
            id: track
            objectName: "track"
            anchors { left: button.right; right: time.left; rightMargin: FiliTheme.space3; top: parent.top; bottom: parent.bottom }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 4
                radius: 2
                color: FiliTheme.border
                Rectangle {
                    width: screen.duration > 0 ? parent.width * Math.min(1, screen.position / screen.duration) : 0
                    height: parent.height
                    radius: 2
                    color: FiliTheme.accentColor
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => screen.seek(screen.duration * mouse.x / width)
            }
        }
        Text {
            id: time
            // Room for the resize grip of the corner, under a video
            anchors { right: parent.right; rightMargin: player.video ? FiliTheme.space3 * 2 : FiliTheme.space3; verticalCenter: parent.verticalCenter }
            text: player.failed ? Fili.tr("Cannot play") : player.clock(screen.position) + " / " + player.clock(screen.duration)
            textFormat: Text.PlainText
            color: FiliTheme.muted
            font.family: FiliTheme.font
            font.pixelSize: FiliTheme.sizeSmall
        }
    }
}
