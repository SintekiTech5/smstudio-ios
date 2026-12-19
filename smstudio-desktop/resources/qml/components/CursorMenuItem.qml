import QtQuick
import QtQuick.Controls

MenuItem {
    id: control

    HoverHandler {
        enabled: control.enabled
        cursorShape: Qt.PointingHandCursor
    }
}
