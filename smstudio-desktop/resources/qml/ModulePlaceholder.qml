import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    property string pageName: ""

    ColumnLayout {
        anchors.fill: parent
        spacing: 14

        Text {
            text: pageName
            color: "#f0f3f6"
            font.pixelSize: 21
            font.weight: Font.DemiBold
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 260
            color: "#11171e"
            radius: 12
            border.color: "#252d36"

            Column {
                anchors.centerIn: parent
                spacing: 10
                Text {
                    text: "MODULE FOUNDATION READY"
                    color: "#d8e0e7"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    anchors.horizontalCenter: parent.horizontalCenter
                }
                Text {
                    text: pageName + " functionality is intentionally deferred to a later stage."
                    color: "#7f8a98"
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                    width: 360
                    horizontalAlignment: Text.AlignHCenter
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
        }
    }
}
