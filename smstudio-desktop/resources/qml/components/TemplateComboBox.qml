import QtQuick
import QtQuick.Controls

ComboBox {
    id: control

    palette.buttonText: "#000000"
    palette.text: "#000000"

    contentItem: Text {
        leftPadding: 8
        rightPadding: control.indicator.width + 8
        text: control.displayText
        font: control.font
        color: "#000000"
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        implicitHeight: 32
        radius: 5
        color: control.enabled ? "#FFFFFF" : "#E2E8F0"
        border.color: control.activeFocus ? "#0284C7" : "#64748B"
    }

    delegate: ItemDelegate {
        id: itemDelegate
        width: control.width
        text: control.textAt(index)
        highlighted: control.highlightedIndex === index

        contentItem: Text {
            text: itemDelegate.text
            font: control.font
            color: "#000000"
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        background: Rectangle {
            color: itemDelegate.highlighted ? "#DBEAFE" : "#FFFFFF"
        }
    }

    popup: Popup {
        y: control.height - 1
        width: control.width
        implicitHeight: Math.min(contentItem.implicitHeight, 280)
        padding: 1

        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: control.popup.visible ? control.delegateModel : null
            currentIndex: control.highlightedIndex
        }

        background: Rectangle {
            radius: 5
            color: "#FFFFFF"
            border.color: "#64748B"
        }
    }

    HoverHandler {
        enabled: control.enabled
        cursorShape: Qt.PointingHandCursor
    }
}
