import QtQuick
import QtQuick.Controls

Item {
    id: root

    property string label: ""
    property string glyph: ""
    property bool selected: false
    readonly property color accent: glyph === "ST" ? "#43d9e8"
                                  : glyph === "SO" ? "#ff8245"
                                  : glyph === "TK" ? "#7186f6"
                                  : glyph === "TP" ? "#d653b9"
                                  : "#58d487"
    signal activated()

    implicitHeight: 52
    implicitWidth: 64

    Rectangle {
        width: 42
        height: 42
        radius: 21
        anchors.centerIn: parent
        color: root.selected ? "#15323a" : mouseArea.containsMouse ? "#182433" : "#101a26"
        border.width: root.selected ? 2 : 1
        border.color: root.accent

        Text {
            anchors.centerIn: parent
            text: root.glyph
            color: root.accent
            font.pixelSize: 12
            font.weight: Font.Bold
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }

    ToolTip.visible: mouseArea.containsMouse
    ToolTip.text: root.label
    ToolTip.delay: 450
}
