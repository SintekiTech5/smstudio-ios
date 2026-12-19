import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    default property alias content: body.data

    color: "#12171f"
    radius: 10
    border.color: "#222b35"
    implicitHeight: column.implicitHeight + 24

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: 14
        spacing: 11

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                text: root.title
                color: "#e5eaf0"
                font.pixelSize: 12
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            Text {
                text: root.subtitle
                color: "#778391"
                font.pixelSize: 10
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: "#222b35"
        }

        ColumnLayout {
            id: body
            Layout.fillWidth: true
            spacing: 8
        }
    }
}
