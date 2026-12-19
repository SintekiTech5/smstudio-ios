import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: root

    spacing: 10

    property var receiver: appController.receiver
    readonly property bool isActive: receiver.status !== "Disconnected" && receiver.status !== "Error"
    readonly property bool isConnected: receiver.status === "Connected" || receiver.status === "Receiving video"

    Text {
        Layout.fillWidth: true
        text: "Connect to Android Master on your local network."
        color: "#91a4b8"
        font.pixelSize: 10
        wrapMode: Text.WordWrap
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 190
        Layout.minimumHeight: 160

        Rectangle {
            width: 170
            height: 170
            radius: 85
            anchors.centerIn: parent
            color: "#0d1925"
            border.color: "#1d4554"

            Rectangle {
                width: 136
                height: 136
                radius: 68
                anchors.centerIn: parent
                color: "transparent"
                border.color: "#1b615e"
            }

            Rectangle {
                width: 104
                height: 104
                radius: 52
                anchors.centerIn: parent
                color: "transparent"
                border.color: "#24445a"
            }

            Rectangle {
                width: 7
                height: 7
                radius: 4
                x: 129
                y: 33
                color: "#48d79a"
            }
            Rectangle {
                width: 6
                height: 6
                radius: 3
                x: 36
                y: 127
                color: "#3bd6e5"
            }
        }

        Column {
            anchors.centerIn: parent
            width: Math.min(148, parent.width - 12)
            spacing: 7

            Text {
                width: parent.width
                text: "PAIRING CODE"
                color: "#91a4b8"
                font.pixelSize: 8
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                horizontalAlignment: Text.AlignHCenter
            }

            TextField {
                id: pairingCode
                width: parent.width
                height: 38
                placeholderText: "------"
                maximumLength: 6
                echoMode: TextInput.Normal
                font.pixelSize: 20
                font.letterSpacing: 2
                color: "#FFFFFF"
                horizontalAlignment: TextInput.AlignHCenter
                verticalAlignment: TextInput.AlignVCenter
                validator: RegularExpressionValidator {
                    regularExpression: /^[0-9]{0,6}$/
                }
                inputMethodHints: Qt.ImhDigitsOnly
                selectByMouse: true
                background: Rectangle {
                    radius: 5
                    color: "#0b1420"
                    border.width: 1
                    border.color: pairingCode.activeFocus ? "#40d9e8" : "#334b5d"
                }
            }
        }
    }

    CursorButton {
        id: connectButton

        Layout.fillWidth: true
        implicitHeight: 34
        text: root.isConnected ? "CONNECTED" : root.isActive ? "CONNECTING" : "CONNECT"
        enabled: root.isActive || (pairingCode.text.length === 6 && pairingCode.acceptableInput)
        highlighted: enabled && !root.isConnected
        font.pixelSize: 10
        font.weight: Font.DemiBold
        contentItem: Text {
            text: connectButton.text
            color: connectButton.enabled ? "#eaf7fb" : "#8192a3"
            font: connectButton.font
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        onClicked: {
            if (root.isActive) {
                receiver.disconnectReceiver();
            } else {
                receiver.connectToAndroid(pairingCode.text);
            }
        }
    }

    Text {
        Layout.fillWidth: true
        text: receiver.status.toUpperCase()
        color: receiver.receivingVideo ? "#52dba9" : receiver.status === "Error" ? "#ef7184" : "#e9aa62"
        font.pixelSize: 9
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    Text {
        Layout.fillWidth: true
        visible: receiver.status === "Waiting for Android SRT Caller"
        text: "Start production on Android Master. Both devices must be on the same Wi-Fi or LAN."
        color: "#e9aa62"
        font.pixelSize: 9
        wrapMode: Text.WordWrap
    }

    Text {
        Layout.fillWidth: true
        visible: receiver.errorMessage.length > 0
        text: receiver.errorMessage
        color: "#ef7184"
        font.pixelSize: 9
        wrapMode: Text.WordWrap
    }

    Item {
        Layout.fillHeight: true
    }
}
