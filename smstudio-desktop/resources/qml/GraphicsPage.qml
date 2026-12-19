import QtQuick
import QtQuick.Controls
import "components"
import QtQuick.Dialogs
import QtQuick.Layouts

Item {
    id: root

    property var graphics: appController.graphics
    property string selectedLayerId: ""
    property var selectedLayer: ({})

    function selectLayer(layer) {
        if (!layer || !layer.layerId) {
            return
        }
        selectedLayerId = layer.layerId
        refreshEditor()
    }

    function refreshEditor() {
        selectedLayer = selectedLayerId.length > 0
                        ? graphics.layerById(selectedLayerId) : ({})
        layerNameField.text = selectedLayer.layerName || ""
        contentField.text = selectedLayer.content || ""
        subtitleField.text = selectedLayer.subtitle || ""
        xField.text = selectedLayer.x !== undefined ? Number(selectedLayer.x).toFixed(2) : ""
        yField.text = selectedLayer.y !== undefined ? Number(selectedLayer.y).toFixed(2) : ""
        widthField.text = selectedLayer.width !== undefined
                          ? Number(selectedLayer.width).toFixed(2) : ""
        heightField.text = selectedLayer.height !== undefined
                           ? Number(selectedLayer.height).toFixed(2) : ""
        rotationField.text = selectedLayer.rotation !== undefined
                             ? Number(selectedLayer.rotation).toFixed(0) : ""
        opacityField.text = selectedLayer.opacity !== undefined
                            ? Number(selectedLayer.opacity).toFixed(2) : ""
        fontFamilyField.text = selectedLayer.fontFamily || "Arial"
        fontSizeField.text = selectedLayer.fontSize !== undefined
                             ? String(selectedLayer.fontSize) : "36"
        fontWeightSelector.currentIndex = selectedLayer.fontWeight >= 75 ? 3
                                         : selectedLayer.fontWeight >= 63 ? 2
                                         : selectedLayer.fontWeight >= 50 ? 1 : 0
        textColorField.text = selectedLayer.textColor || "#FFFFFFFF"
        backgroundColorField.text = selectedLayer.backgroundColor || "#00000000"
        borderColorField.text = selectedLayer.borderColor || "#00000000"
        borderWidthField.text = selectedLayer.borderWidth !== undefined
                                ? Number(selectedLayer.borderWidth).toFixed(0) : "0"
        shadowColorField.text = selectedLayer.shadowColor || "#99000000"
        shadowBlurField.text = selectedLayer.shadowBlur !== undefined
                               ? Number(selectedLayer.shadowBlur).toFixed(2) : "0"
        alignmentSelector.currentIndex = selectedLayer.alignment === "Center" ? 1
                                         : selectedLayer.alignment === "Right" ? 2
                                         : selectedLayer.alignment === "Justify" ? 3 : 0
        entranceSelector.currentIndex = entranceSelector.model.indexOf(
                                            selectedLayer.entranceAnimation || "None")
        exitSelector.currentIndex = exitSelector.model.indexOf(
                                        selectedLayer.exitAnimation || "None")
        durationField.text = selectedLayer.animationDurationMs !== undefined
                             ? String(selectedLayer.animationDurationMs) : "350"
        tickerSpeedField.text = selectedLayer.tickerSpeed !== undefined
                                ? String(selectedLayer.tickerSpeed) : "90"
        countdownField.text = selectedLayer.countdownSeconds !== undefined
                              ? String(selectedLayer.countdownSeconds) : "60"
        templateNameField.text = ""
    }

    function addLayer(type) {
        const layer = graphics.addLayer(type)
        if (layer && layer.layerId)
            selectLayer(layer)
    }

    Connections {
        target: graphics
        function onLayerPropertiesChanged(layerId) {
            if (layerId === "" || layerId === root.selectedLayerId)
                root.refreshEditor()
        }
        function onLayerCountChanged() {
            if (root.selectedLayerId.length > 0
                    && !graphics.layerById(root.selectedLayerId).layerId) {
                root.selectedLayerId = ""
                root.refreshEditor()
            }
        }
        function onErrorMessageChanged() {
            if (graphics.errorMessage.length > 0)
                errorMessageTimer.restart()
        }
    }

    Timer {
        id: errorMessageTimer
        interval: 6000
        repeat: false
    }

    FileDialog {
        id: imagePicker
        title: "Import a graphic"
        nameFilters: ["Image files (*.png *.jpg *.jpeg *.webp)"]
        onAccepted: root.selectLayer(graphics.addImageLayer(selectedFile.toString()))
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Graphics & composition"
                color: "#f0f3f6"
                font.pixelSize: 20
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            CursorComboBox {
                id: compositionModeSelector
                model: ["Camera only", "Camera with graphics", "Full-screen background",
                        "Picture-in-picture", "Split-screen", "Full-screen announcement",
                        "Scripture presentation"]
                currentIndex: model.indexOf(graphics.compositionMode)
                onActivated: appController.scenes.setPreviewCompositionMode(currentText)
            }
        }

        Flickable {
            Layout.fillWidth: true
            contentWidth: toolbar.implicitWidth
            contentHeight: toolbar.implicitHeight
            clip: true
            implicitHeight: toolbar.implicitHeight
            ScrollBar.horizontal: ScrollBar {
                policy: ScrollBar.AsNeeded
            }
            RowLayout {
                id: toolbar
                spacing: 5

                CursorButton { text: "+ Text"; onClicked: root.addLayer("text") }
                CursorButton { text: "+ Lower third"; onClicked: root.addLayer("lowerThird") }
                CursorButton { text: "+ Image / logo"; onClicked: imagePicker.open() }
                CursorButton { text: "+ Background"; onClicked: root.addLayer("background") }
                CursorButton { text: "+ Announcement"; onClicked: root.addLayer("announcement") }
                CursorButton { text: "+ Scripture"; onClicked: root.addLayer("bibleVerse") }
                CursorButton { text: "+ Ticker"; onClicked: root.addLayer("ticker") }
                CursorButton { text: "+ Countdown"; onClicked: root.addLayer("countdown") }
                CursorButton { text: "+ Alert"; onClicked: root.addLayer("alert") }
                CursorButton { text: "+ QR"; onClicked: root.addLayer("qrCode") }
                CursorButton {
                    text: "Undo"
                    enabled: graphics.canUndo
                    onClicked: graphics.undo()
                }
                CursorButton {
                    text: "Redo"
                    enabled: graphics.canRedo
                    onClicked: graphics.redo()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 360
            spacing: 10

            PanelCard {
                Layout.preferredWidth: 190
                Layout.fillHeight: true
                title: "LAYERS"
                subtitle: graphics.layerCount + " TOTAL"

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: graphics
                        delegate: Rectangle {
                            required property int index
                            Layout.fillWidth: true
                            implicitHeight: 42
                            radius: 5
                            color: model.layerId === root.selectedLayerId
                                   ? "#1c3435" : "#0d1218"
                            border.color: model.layerId === root.selectedLayerId
                                          ? "#35766e" : "#222b35"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 5
                                anchors.rightMargin: 4
                                spacing: 2

                                CursorButton {
                                    Layout.fillWidth: true
                                    flat: true
                                    text: model.layerName + (model.locked ? "  [LOCK]" : "")
                                    onClicked: root.selectLayer(graphics.layerAt(index))
                                }
                                CursorToolButton {
                                    text: model.visible ? "V" : "H"
                                    ToolTip.visible: hovered
                                    ToolTip.text: model.visible ? "Hide layer" : "Show layer"
                                    onClicked: graphics.setLayerVisibility(
                                                   model.layerId, !model.visible)
                                }
                                CursorToolButton {
                                    text: "↑"
                                    enabled: index > 0 && !model.locked
                                    onClicked: graphics.moveLayer(index, index - 1)
                                }
                                CursorToolButton {
                                    text: "↓"
                                    enabled: index < graphics.layerCount - 1 && !model.locked
                                    onClicked: graphics.moveLayer(index, index + 1)
                                }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8
                Text {
                    text: "PROGRAM PREVIEW"
                    color: "#9aa7b3"
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 240
                    color: "#07090c"
                    radius: 8
                    clip: true
                    CompositionView {
                        anchors.fill: parent
                        composition: appController.programComposition
                        graphics: appController.graphics
                        sceneManager: appController.scenes
                        backgroundPlayback: appController.backgroundPlayback
                        bus: "preview"
                        fillMode: "Fit"
                    }
                }
                Text {
                    text: "Layer edits are persisted automatically and do not restart SRT reception."
                    color: "#6f7d8a"
                    font.pixelSize: 9
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }

            PanelCard {
                Layout.preferredWidth: 250
                Layout.fillHeight: true
                title: "LAYER INSPECTOR"
                subtitle: root.selectedLayerId.length > 0 ? "EDITING" : "NO SELECTION"

                ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    ScrollBar.vertical.policy: ScrollBar.AsNeeded

                    ColumnLayout {
                        width: parent.width
                        spacing: 7

                        TextField {
                            id: layerNameField
                            Layout.fillWidth: true
                            placeholderText: "Layer name"
                            enabled: root.selectedLayerId.length > 0
                            onEditingFinished: graphics.setLayerProperty(
                                                   root.selectedLayerId,
                                                   "layerName", text)
                        }
                        TextArea {
                            id: contentField
                            Layout.fillWidth: true
                            Layout.preferredHeight: 68
                            placeholderText: "Text / QR payload"
                            wrapMode: TextArea.Wrap
                            enabled: root.selectedLayerId.length > 0
                            onEditingFinished: graphics.setLayerProperty(
                                                   root.selectedLayerId,
                                                   "content", text)
                        }
                        TextField {
                            id: subtitleField
                            Layout.fillWidth: true
                            placeholderText: "Subtitle / reference"
                            enabled: root.selectedLayerId.length > 0
                            onEditingFinished: graphics.setLayerProperty(
                                                   root.selectedLayerId,
                                                   "subtitle", text)
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            TextField {
                                id: xField
                                Layout.fillWidth: true
                                placeholderText: "X"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId, "x",
                                                       Number(text))
                            }
                            TextField {
                                id: yField
                                Layout.fillWidth: true
                                placeholderText: "Y"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId, "y",
                                                       Number(text))
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            TextField {
                                id: widthField
                                Layout.fillWidth: true
                                placeholderText: "Width"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId, "width",
                                                       Number(text))
                            }
                            TextField {
                                id: heightField
                                Layout.fillWidth: true
                                placeholderText: "Height"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId, "height",
                                                       Number(text))
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            TextField {
                                id: rotationField
                                Layout.fillWidth: true
                                placeholderText: "Rotate °"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId, "rotation",
                                                       Number(text))
                            }
                            TextField {
                                id: opacityField
                                Layout.fillWidth: true
                                placeholderText: "Opacity"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId, "opacity",
                                                       Number(text))
                            }
                        }
                        TextField {
                            id: fontFamilyField
                            Layout.fillWidth: true
                            placeholderText: "Font family"
                            onEditingFinished: graphics.setLayerProperty(
                                                   root.selectedLayerId, "fontFamily", text)
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            TextField {
                                id: fontSizeField
                                Layout.fillWidth: true
                                placeholderText: "Font px"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId, "fontSize",
                                                       Number(text))
                            }
                            CursorComboBox {
                                id: fontWeightSelector
                                Layout.fillWidth: true
                                model: ["Regular", "Medium", "Demi", "Bold"]
                                onActivated: graphics.setLayerProperty(
                                                 root.selectedLayerId, "fontWeight",
                                                 [50, 57, 63, 75][currentIndex])
                            }
                        }
                        TextField {
                            id: textColorField
                            Layout.fillWidth: true
                            placeholderText: "Text colour (#AARRGGBB)"
                            onEditingFinished: graphics.setLayerProperty(
                                                   root.selectedLayerId, "textColor", text)
                        }
                        TextField {
                            id: backgroundColorField
                            Layout.fillWidth: true
                            placeholderText: "Background colour (#AARRGGBB)"
                            onEditingFinished: graphics.setLayerProperty(
                                                   root.selectedLayerId,
                                                   "backgroundColor", text)
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            TextField {
                                id: borderColorField
                                Layout.fillWidth: true
                                placeholderText: "Border colour"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId,
                                                       "borderColor", text)
                            }
                            TextField {
                                id: borderWidthField
                                Layout.preferredWidth: 50
                                placeholderText: "px"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId,
                                                       "borderWidth", Number(text))
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            TextField {
                                id: shadowColorField
                                Layout.fillWidth: true
                                placeholderText: "Shadow colour"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId,
                                                       "shadowColor", text)
                            }
                            TextField {
                                id: shadowBlurField
                                Layout.preferredWidth: 55
                                placeholderText: "Blur 0–1"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId,
                                                       "shadowBlur", Number(text))
                            }
                        }
                        CursorComboBox {
                            id: alignmentSelector
                            Layout.fillWidth: true
                            model: ["Left", "Center", "Right", "Justify"]
                            onActivated: graphics.setLayerProperty(
                                             root.selectedLayerId, "alignment", currentText)
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            CursorComboBox {
                                id: entranceSelector
                                Layout.fillWidth: true
                                model: ["None", "Fade", "Slide", "Zoom",
                                        "Dissolve", "Bounce", "Pulse", "Rotate"]
                                onActivated: graphics.setLayerProperty(
                                                 root.selectedLayerId,
                                                 "entranceAnimation", currentText)
                            }
                            CursorComboBox {
                                id: exitSelector
                                Layout.fillWidth: true
                                model: ["None", "Fade", "Slide", "Zoom",
                                        "Dissolve", "Bounce", "Pulse", "Rotate"]
                                onActivated: graphics.setLayerProperty(
                                                 root.selectedLayerId,
                                                 "exitAnimation", currentText)
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            TextField {
                                id: durationField
                                Layout.fillWidth: true
                                placeholderText: "Animation ms"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId,
                                                       "animationDurationMs",
                                                       Number(text))
                            }
                            TextField {
                                id: tickerSpeedField
                                Layout.fillWidth: true
                                placeholderText: "Ticker px/s"
                                onEditingFinished: graphics.setLayerProperty(
                                                       root.selectedLayerId,
                                                       "tickerSpeed", Number(text))
                            }
                        }
                        TextField {
                            id: countdownField
                            Layout.fillWidth: true
                            placeholderText: "Countdown seconds"
                            onEditingFinished: graphics.setLayerProperty(
                                                   root.selectedLayerId,
                                                   "countdownSeconds", Number(text))
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            TextField {
                                id: templateNameField
                                Layout.fillWidth: true
                                placeholderText: "Save as template"
                            }
                            CursorButton {
                                text: "Save"
                                enabled: root.selectedLayerId.length > 0
                                onClicked: graphics.saveTemplate(
                                               templateNameField.text,
                                               root.selectedLayerId)
                            }
                        }
                        CursorComboBox {
                            id: templateSelector
                            Layout.fillWidth: true
                            model: graphics.templateNames
                        }
                        CursorButton {
                            Layout.fillWidth: true
                            text: "Add selected template"
                            onClicked: root.selectLayer(
                                           graphics.applyTemplate(templateSelector.currentText))
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            CursorButton {
                                Layout.fillWidth: true
                                text: root.selectedLayer.locked ? "Unlock" : "Lock"
                                enabled: root.selectedLayerId.length > 0
                                onClicked: graphics.setLayerLocked(
                                               root.selectedLayerId,
                                               !root.selectedLayer.locked)
                            }
                            CursorButton {
                                Layout.fillWidth: true
                                text: "Delete"
                                enabled: root.selectedLayerId.length > 0
                                         && !root.selectedLayer.locked
                                onClicked: graphics.removeLayer(root.selectedLayerId)
                            }
                        }
                        Text {
                            visible: errorMessageTimer.running
                                     && graphics.errorMessage.length > 0
                            text: graphics.errorMessage
                            color: "#ef8c8c"
                            font.pixelSize: 9
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }
                }
            }
        }
    }
}
