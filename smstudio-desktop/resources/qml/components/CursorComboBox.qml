import QtQuick
import QtQuick.Controls

ComboBox {
    id: control

    HoverHandler {
        enabled: control.enabled
        cursorShape: Qt.PointingHandCursor
    }
}
