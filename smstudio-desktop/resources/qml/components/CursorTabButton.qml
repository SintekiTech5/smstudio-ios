import QtQuick
import QtQuick.Controls

TabButton {
    id: control

    palette.buttonText: control.enabled ? "#e1e7ed" : "#778391"

    background: Rectangle {
        radius: 5
        color: !control.enabled ? "#151a20" : control.down ? "#202a34" : control.checked ? "#1a2928" : control.hovered ? "#1c252e" : "#151b22"
        border.width: 1
        border.color: control.checked ? "#55d6be" : control.hovered ? "#536271" : "#35404b"
    }

    HoverHandler {
        enabled: control.enabled
        cursorShape: Qt.PointingHandCursor
    }
}
