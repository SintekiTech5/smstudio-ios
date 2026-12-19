import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "components"

Item {
    id: root

    property var fallbackImages: []

    function refreshFallbackImages() {
        const items = appController.mediaLibrary.items().filter(
                          function(item) { return item.mediaType === "image" })
        fallbackImages = [{
            mediaId: "",
            displayName: "Select a still image"
        }].concat(items)
        const selectedId = String(settingsManager.value("emergency/fallbackMediaId", ""))
        for (let i = 0; i < fallbackImages.length; ++i) {
            if (fallbackImages[i].mediaId === selectedId) {
                fallbackSelector.currentIndex = i
                return
            }
        }
        fallbackSelector.currentIndex = 0
    }

    Component.onCompleted: refreshFallbackImages()

    Connections {
        target: appController.mediaLibrary
        function onCountChanged() { root.refreshFallbackImages() }
    }

    Timer {
        id: emergencyMessageSaveTimer
        interval: 300
        repeat: false
        onTriggered: settingsManager.setValue(
                         "emergency/message", emergencyMessage.text.trim())
    }

    FileDialog {
        id: backupDialog
        title: "Back up settings"
        fileMode: FileDialog.SaveFile
        nameFilters: ["SMSTUDIO settings backup (*.smbak)"]
        onAccepted: appController.projects.backupSettings(selectedFile.toString())
    }

    FileDialog {
        id: restoreDialog
        title: "Restore settings"
        fileMode: FileDialog.OpenFile
        nameFilters: ["SMSTUDIO settings backup (*.smbak)"]
        onAccepted: appController.projects.restoreSettings(selectedFile.toString())
    }

    ListModel {
        id: settingsModel
        ListElement { section: "SRT connection"; label: "Receiver latency (ms)"; key: "srt/latencyMs"; defaultValue: 120 }
        ListElement { section: "Video decoding"; label: "Decoder preference"; key: "video/decoder"; defaultValue: "Automatic" }
        ListElement { section: "Audio processing"; label: "Output processing"; key: "audio/processing"; defaultValue: "Disabled (video-only source)" }
        ListElement { section: "Video rendering"; label: "Renderer"; key: "video/renderer"; defaultValue: "GPU accelerated" }
        ListElement { section: "Graphics"; label: "Canvas aspect ratio"; key: "graphics/aspectRatio"; defaultValue: "16:9" }
        ListElement { section: "Transitions"; label: "Default transition and duration"; key: "transitions/default"; defaultValue: "Dissolve, 500 ms" }
        ListElement { section: "Projector output"; label: "Output mode"; key: "projector/outputMode"; defaultValue: "Windowed preview" }
        ListElement { section: "Display management"; label: "Preferred display"; key: "display/preferredId"; defaultValue: "Primary display" }
        ListElement { section: "Media storage"; label: "Media folder"; key: "media/storagePath"; defaultValue: "Default library folder" }
        ListElement { section: "Bible translations"; label: "Preferred translation"; key: "bible/preferredTranslation"; defaultValue: "Select an installed translation" }
        ListElement { section: "Application appearance"; label: "Theme"; key: "appearance/theme"; defaultValue: "Dark" }
        ListElement { section: "Keyboard shortcuts"; label: "TAKE shortcut"; key: "shortcuts/take"; defaultValue: "Ctrl+Enter" }
        ListElement { section: "Keyboard shortcuts"; label: "LIVE camera"; key: "shortcuts/emergencyLive"; defaultValue: "Ctrl+Alt+Shift+1" }
        ListElement { section: "Keyboard shortcuts"; label: "ALERT announcement"; key: "shortcuts/emergencyAlert"; defaultValue: "Ctrl+Alt+Shift+2" }
        ListElement { section: "Keyboard shortcuts"; label: "BLACK output"; key: "shortcuts/emergencyBlack"; defaultValue: "Ctrl+Alt+Shift+3" }
        ListElement { section: "Keyboard shortcuts"; label: "BACKGROUND fallback"; key: "shortcuts/emergencyBackground"; defaultValue: "Ctrl+Alt+Shift+4" }
        ListElement { section: "Keyboard shortcuts"; label: "RESTORE previous"; key: "shortcuts/emergencyRestore"; defaultValue: "Ctrl+Alt+Shift+5" }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                Label {
                    text: "Settings"
                    color: "#f2f5f8"
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
                Label {
                    text: "Preferences apply to the desktop application only. No Android settings are changed."
                    color: "#82909e"
                    wrapMode: Text.WordWrap
                }
            }
            CursorButton {
                text: "Back up"
                onClicked: backupDialog.open()
            }
            CursorButton {
                text: "Restore"
                onClicked: restoreDialog.open()
            }
        }

        PanelCard {
            Layout.fillWidth: true
            title: "EMERGENCY PRESENTATION"
            subtitle: "Configure the on-air ALERT and still-image BACKGROUND actions."

            RowLayout {
                Layout.fillWidth: true
                Label {
                    text: "Alert title"
                    color: "#c5cdd5"
                    Layout.preferredWidth: 130
                }
                TextField {
                    Layout.fillWidth: true
                    text: String(settingsManager.value(
                                     "emergency/title", "EMERGENCY ANNOUNCEMENT"))
                    onEditingFinished: settingsManager.setValue(
                                           "emergency/title", text.trim())
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Label {
                    text: "Alert message"
                    color: "#c5cdd5"
                    Layout.preferredWidth: 130
                }
                TextArea {
                    id: emergencyMessage
                    property bool readyForSave: false
                    Layout.fillWidth: true
                    Layout.preferredHeight: 72
                    wrapMode: TextEdit.Wrap
                    placeholderText: "Enter the emergency announcement to display on Program."
                    text: String(settingsManager.value("emergency/message", ""))
                    onTextChanged: {
                        if (readyForSave)
                            emergencyMessageSaveTimer.restart()
                    }
                    Component.onCompleted: readyForSave = true
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Label {
                    text: "Fallback still image"
                    color: "#c5cdd5"
                    Layout.preferredWidth: 130
                }
                CursorComboBox {
                    id: fallbackSelector
                    Layout.fillWidth: true
                    model: root.fallbackImages
                    textRole: "displayName"
                    valueRole: "mediaId"
                    onActivated: settingsManager.setValue(
                                     "emergency/fallbackMediaId", currentValue)
                }
                Label {
                    text: "Import/select images in Media Library first."
                    color: "#778391"
                    font.pixelSize: 10
                }
            }
        }

        PanelCard {
            Layout.fillWidth: true
            Layout.fillHeight: true
            title: "PRODUCTION PREFERENCES"
            subtitle: "Edit a value and press Enter to save it."

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                ScrollBar.vertical.policy: ScrollBar.AsNeeded

                ColumnLayout {
                    width: parent.width
                    spacing: 3

                    Repeater {
                        model: settingsModel
                        delegate: ColumnLayout {
                            required property int index
                            required property string section
                            required property string label
                            required property string key
                            required property var defaultValue
                            Layout.fillWidth: true
                            spacing: 4

                            Label {
                                visible: index === 0
                                         || settingsModel.get(index - 1).section !== section
                                text: section.toUpperCase()
                                color: "#55d6be"
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                Layout.topMargin: 8
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Label {
                                    Layout.fillWidth: true
                                    text: label
                                    color: "#c5cdd5"
                                    font.pixelSize: 11
                                }
                                TextField {
                                    Layout.preferredWidth: 250
                                    text: String(settingsManager.value(key, defaultValue))
                                    selectByMouse: true
                                    onEditingFinished: {
                                        const value = typeof defaultValue === "number"
                                                ? Number(text) : text.trim()
                                        if (typeof value === "number" && !isFinite(value))
                                            return
                                        settingsManager.setValue(key, value)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Label {
            Layout.fillWidth: true
            visible: appController.projects.errorMessage.length > 0
            text: appController.projects.errorMessage
            color: "#ef8c8c"
            wrapMode: Text.WordWrap
        }
    }
}
