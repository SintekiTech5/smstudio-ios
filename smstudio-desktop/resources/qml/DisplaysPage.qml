import QtQuick
import QtQuick.Controls
import "components"
import QtQuick.Layouts

Item {
    id: root

    property var selectedDisplay: displayManager.displays.length > 0
                                  && displaySelector.currentIndex >= 0
                                  ? displayManager.displays[displaySelector.currentIndex]
                                  : null
    property var pendingDisplayMode: null

    function updateModeSelection() {
        if (!selectedDisplay || !selectedDisplay.availableModes) {
            resolutionSelector.currentIndex = -1
            return
        }
        for (var i = 0; i < selectedDisplay.availableModes.length; ++i) {
            var mode = selectedDisplay.availableModes[i]
            if (mode.width === selectedDisplay.currentWidth
                    && mode.height === selectedDisplay.currentHeight
                    && mode.refreshRate === selectedDisplay.currentRefreshRate) {
                resolutionSelector.currentIndex = i
                return
            }
        }
        resolutionSelector.currentIndex = -1
    }

    function toggleDisplay(displayId, enabled) {
        var ids = presentationManager.selectedDisplayIds.slice()
        var index = ids.indexOf(displayId)
        if (enabled && index < 0)
            ids.push(displayId)
        else if (!enabled && index >= 0)
            ids.splice(index, 1)
        presentationManager.setSelectedDisplayIds(ids)
    }

    Component.onCompleted: updateModeSelection()

    Connections {
        target: displayManager
        function onDisplaysChanged() { root.updateModeSelection() }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 15

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "External displays"
                color: "#f0f3f6"
                font.pixelSize: 21
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            CursorButton {
                text: "Refresh"
                onClicked: displayManager.refreshDisplays()
            }
        }

        Text {
            text: "For separate audience output, set Windows to Extend these displays, select an audience display, then choose a full-screen mode. The workstation display is reserved for controls and is never used for programme output."
            color: "#7f8a98"
            font.pixelSize: 11
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 300
            spacing: 14

            PanelCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                title: "CONNECTED DISPLAYS"
                subtitle: displayManager.displayCount + " DETECTED"

                Repeater {
                    model: displayManager.displays
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 62
                        radius: 7
                        color: "#0e1319"
                        border.color: "#252d36"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            CursorCheckBox {
                                checked: presentationManager.selectedDisplayIds
                                         .indexOf(modelData.id) >= 0
                                onToggled: root.toggleDisplay(modelData.id, checked)
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3
                                Text {
                                    text: modelData.name
                                    color: "#dce2e8"
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: modelData.currentWidth + " × "
                                          + modelData.currentHeight + " @ "
                                          + modelData.currentRefreshRate + " Hz"
                                    color: "#7b8793"
                                    font.pixelSize: 9
                                }
                            }
                            Text {
                                visible: modelData.primary
                                text: "PRIMARY"
                                color: "#e9aa62"
                                font.pixelSize: 8
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
                Item {
                    visible: displayManager.displayCount === 0
                    Layout.fillWidth: true
                    implicitHeight: 34
                    Text {
                        anchors.fill: parent
                        text: "No connected displays were detected."
                        color: "#7f8a98"
                        font.pixelSize: 10
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                spacing: 14

                PanelCard {
                    Layout.fillWidth: true
                    title: "PROGRAMME OUTPUT"
                    subtitle: presentationManager.activeOutputCount > 0
                              ? "LIVE" : "STANDBY"

                    Text {
                        text: "Output mode"
                        color: "#aeb8c3"
                        font.pixelSize: 10
                    }
                    CursorComboBox {
                        Layout.fillWidth: true
                        model: ["Disabled", "Windowed preview",
                                "Full-screen projector output",
                                "Full-screen television output",
                                "Mirrored programme output"]
                        currentIndex: Math.max(0, model.indexOf(presentationManager.mode))
                        onActivated: presentationManager.setMode(currentText)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Aspect handling"
                            color: "#aeb8c3"
                            font.pixelSize: 10
                            Layout.fillWidth: true
                        }
                        CursorComboBox {
                            model: ["Fit", "Fill"]
                            currentIndex: presentationManager.fillMode === "Fill" ? 1 : 0
                            onActivated: presentationManager.setFillMode(currentText)
                        }
                    }

                    Text {
                        text: presentationManager.status
                        color: presentationManager.activeOutputCount > 0
                               ? "#55d6be" : "#e9aa62"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }

                PanelCard {
                    Layout.fillWidth: true
                    title: "DISPLAY MODE"
                    subtitle: "OPTIONAL"

                    Text {
                        text: "Choose a display and apply one of its supported modes. Windows will confirm support before switching."
                        color: "#7f8a98"
                        font.pixelSize: 9
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    CursorComboBox {
                        id: displaySelector
                        Layout.fillWidth: true
                        model: displayManager.displays
                        textRole: "name"
                        onCurrentIndexChanged: root.updateModeSelection()
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            id: resolutionSelector
                            Layout.fillWidth: true
                            model: root.selectedDisplay
                                   ? root.selectedDisplay.availableModes : []
                            textRole: "label"
                        }
                        CursorButton {
                            text: "Apply"
                            enabled: root.selectedDisplay
                                     && resolutionSelector.currentIndex >= 0
                            onClicked: {
                                root.pendingDisplayMode =
                                        root.selectedDisplay.availableModes[
                                                resolutionSelector.currentIndex]
                                applyModeDialog.open()
                            }
                        }
                    }

                    Text {
                        visible: displayManager.errorMessage.length > 0
                        text: displayManager.errorMessage
                        color: "#ef8c8c"
                        font.pixelSize: 9
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            radius: 7
            color: "#171b20"
            border.color: "#3d3426"
            implicitHeight: notificationNote.implicitHeight + 20
            Text {
                id: notificationNote
                anchors.fill: parent
                anchors.margins: 10
                text: "Windows notifications are controlled by the operating system. Enable Focus Assist / Do not disturb for uninterrupted projection."
                color: "#c5a873"
                font.pixelSize: 9
                wrapMode: Text.WordWrap
                verticalAlignment: Text.AlignVCenter
            }
        }
    }

    Dialog {
        id: applyModeDialog
        title: "Change display mode?"
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        anchors.centerIn: Overlay.overlay
        contentItem: Text {
            text: root.pendingDisplayMode
                  ? "Apply " + root.pendingDisplayMode.label + " to "
                    + root.selectedDisplay.name + "?"
                  : "Apply this display mode?"
            color: "#dce2e8"
            wrapMode: Text.WordWrap
            width: 360
        }
        onAccepted: {
            if (root.pendingDisplayMode && root.selectedDisplay) {
                displayManager.setDisplayMode(root.selectedDisplay.id,
                                              root.pendingDisplayMode.width,
                                              root.pendingDisplayMode.height,
                                              root.pendingDisplayMode.refreshRate)
            }
        }
    }
}
