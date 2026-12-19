import QtQuick

Rectangle {
    property string label: ""
    property color accent: "#55d6be"

    implicitWidth: row.implicitWidth + 18
    implicitHeight: 26
    radius: 13
    color: "#18221f"
    border.color: "#263c37"

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7

        Rectangle {
            width: 6
            height: 6
            radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: accent
        }
        Text {
            text: label
            color: "#c5d0d5"
            font.pixelSize: 10
            font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
