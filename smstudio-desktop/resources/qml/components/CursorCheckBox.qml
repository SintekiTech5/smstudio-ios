import QtQuick
import QtQuick.Controls

CheckBox {
    id: control

    HoverHandler {
        enabled: control.enabled
        cursorShape: Qt.PointingHandCursor
    }
}
