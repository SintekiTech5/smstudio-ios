pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls

CursorComboBox {
    id: control

    palette.text: "#111827"
    palette.buttonText: "#111827"
    contentItem: Text {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: control.indicator ? control.indicator.width + 10 : 24
        text: control.displayText
        color: "#111827"
        font: control.font
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }

    background: Rectangle {
        implicitHeight: 34
        color: "#FFFFFF"
        border.color: control.activeFocus ? "#147CEF" : "#64748B"
        radius: 4
    }

    delegate: ItemDelegate {
        id: optionDelegate
        required property int index

        width: control.width
        height: 34
        text: control.textAt(index)
        highlighted: control.highlightedIndex === index
        hoverEnabled: true

        contentItem: Text {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            text: optionDelegate.text
            color: optionDelegate.highlighted || optionDelegate.hovered
                   ? "#FFFFFF" : "#111827"
            font: optionDelegate.font
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }

        background: Rectangle {
            color: optionDelegate.highlighted || optionDelegate.hovered
                   ? "#147CEF" : "#FFFFFF"
        }
    }

    popup.width: control.width
    popup.padding: 0
    popup.background: Rectangle {
        color: "#FFFFFF"
        border.color: "#64748B"
        radius: 4
    }
}
