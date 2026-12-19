pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "components"

Dialog {
    id: editModal

    property string templateName: ""
    property string originalTemplateName: ""
    property string templateCategory: "General"
    property string templateBehavior: "static"
    property string behaviorValue: ""
    property real hostWidth: 1440
    property real hostHeight: 900
    property int selectedIndex: -1
    property var selectedIndices: []
    property int modelRevision: 0
    property bool saveSucceeded: false
    property string saveErrorMessage: ""
    property var pendingLayers: []
    property var undoStack: []
    property var redoStack: []
    property bool restoringHistory: false
    property string lastHistoryKey: ""
    property double lastHistoryTimestamp: 0
    property var graphics: null
    property var mediaLibrary: null
    property int mediaCatalogRevision: 0
    property int imageImportSession: 0
    property var pendingTemplateImageImports: ({})
    property string imageBoundsWarning: ""
    property string imageImportMessage: ""
    property bool imageImportFailed: false
    readonly property real canvasWidth: canvasArea.width
    readonly property real canvasHeight: canvasArea.height
    signal saveRequested(string templateName, var layers, var metadata)

    ListModel {
        id: layersModel
    }

    Shortcut {
        sequence: "Ctrl+Z"
        context: Qt.WindowShortcut
        enabled: editModal.visible && editModal.undoStack.length > 0
        onActivated: editModal.undo()
    }

    Shortcut {
        sequence: "Ctrl+Y"
        context: Qt.WindowShortcut
        enabled: editModal.visible && editModal.redoStack.length > 0
        onActivated: editModal.redo()
    }

    Shortcut {
        sequence: "Ctrl+D"
        context: Qt.WindowShortcut
        enabled: editModal.visible && editModal.selectedIndices.length > 0
        onActivated: editModal.duplicateSelectedLayers()
    }

    FileDialog {
        id: imagePicker
        title: "Select Image Layer"
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp)"]
        onAccepted: editModal.importTemplateImage(selectedFile.toString())
    }

    Menu {
        id: imageSourceMenu

        MenuItem {
            text: "Import image to Backgrounds…"
            onTriggered: imagePicker.open()
        }
        MenuItem {
            text: "Saved broadcast backgrounds"
            onTriggered: savedBackgroundPicker.open()
        }
    }

    Dialog {
        id: savedBackgroundPicker
        title: "Saved Broadcast Backgrounds"
        modal: true
        standardButtons: Dialog.NoButton
        width: Math.min(620, editModal.hostWidth - 48)
        height: Math.min(460, editModal.hostHeight - 48)
        anchors.centerIn: Overlay.overlay
        padding: 12

        background: Rectangle {
            radius: 9
            color: "#071426"
            border.color: "#2871B6"
        }

        contentItem: ColumnLayout {
            spacing: 8

            Label {
                Layout.fillWidth: true
                text: "Choose an image already saved in Broadcast Backgrounds."
                color: "#94A3B8"
                font.pixelSize: 11
            }

            GridView {
                id: savedBackgroundGrid
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                cellWidth: 148
                cellHeight: 132
                model: editModal.savedBackgroundImages()

                delegate: CursorButton {
                    id: savedImageButton
                    required property var modelData
                    width: 140
                    height: 124
                    padding: 6
                    onClicked: {
                        editModal.addLayer("image", modelData.fileUrl,
                                           modelData.displayName)
                        savedBackgroundPicker.close()
                    }

                    contentItem: ColumnLayout {
                        spacing: 4

                        Image {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 86
                            source: savedImageButton.modelData.thumbnailUrl
                                    || savedImageButton.modelData.fileUrl
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: true
                        }

                        Label {
                            Layout.fillWidth: true
                            text: savedImageButton.modelData.displayName
                            color: "#F8FAFC"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }

                    background: Rectangle {
                        radius: 5
                        color: savedImageButton.down ? "#20334C"
                               : savedImageButton.hovered ? "#1A2B41" : "#101C2D"
                        border.color: savedImageButton.hovered
                                      ? "#38BDF8" : "#34475F"
                    }
                }
            }

            Label {
                Layout.fillWidth: true
                visible: savedBackgroundGrid.count === 0
                text: "No saved background images found. Import one from Broadcast Backgrounds or choose Import image to Backgrounds from + Add Image."
                color: "#94A3B8"
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                CursorButton {
                    text: "Close"
                    palette.buttonText: "#FFFFFF"
                    onClicked: savedBackgroundPicker.close()
                }
            }
        }
    }

    Connections {
        target: editModal.mediaLibrary
        ignoreUnknownSignals: true
        function onCatalogChanged() {
            editModal.mediaCatalogRevision++
        }
        function onImportCompleted(mediaId, success, message) {
            editModal.completeTemplateImageImport(mediaId, success, message)
        }
    }

    FileDialog {
        id: videoPicker
        title: "Select Video Layer"
        nameFilters: ["Videos (*.mp4 *.mov *.mkv *.webm)"]
        onAccepted: editModal.addLayer("video", selectedFile.toString(),
                                       "Video Layer")
    }

    Dialog {
        id: colorPicker
        title: "Choose colour"
        modal: true
        width: Math.min(380, editModal.hostWidth - 48)
        anchors.centerIn: Overlay.overlay
        standardButtons: Dialog.NoButton
        property int targetIndex: -1
        property string targetProperty: "bgColor"
        property string validationError: ""
        property color selectedColor: "#FFFFFFFF"

        function openFor(index, propertyName, currentColor) {
            targetIndex = index
            targetProperty = propertyName
            validationError = ""
            setColor(colorToHex(Qt.color(currentColor || "#FFFFFFFF")))
            open()
        }

        function byteToHex(value) {
            const hex = Math.round(value).toString(16).toUpperCase()
            return hex.length < 2 ? "0" + hex : hex
        }

        function colorToHex(color) {
            return "#" + byteToHex(color.a * 255) + byteToHex(color.r * 255)
                    + byteToHex(color.g * 255) + byteToHex(color.b * 255)
        }

        function setColor(value, updateHexField) {
            const colorText = String(value).trim()
            if (!editModal.isValidColor(colorText)) {
                validationError = "Enter a valid hex colour, such as #FF336699."
                return
            }
            selectedColor = Qt.color(colorText)
            validationError = ""
            if (updateHexField !== false)
                colorValueField.text = colorToHex(selectedColor)
            redValueField.text = String(Math.round(selectedColor.r * 255))
            greenValueField.text = String(Math.round(selectedColor.g * 255))
            blueValueField.text = String(Math.round(selectedColor.b * 255))
        }

        function updateFromRgb() {
            const red = Number(redValueField.text)
            const green = Number(greenValueField.text)
            const blue = Number(blueValueField.text)
            if (!Number.isInteger(red) || !Number.isInteger(green)
                    || !Number.isInteger(blue)
                    || red < 0 || red > 255 || green < 0 || green > 255
                    || blue < 0 || blue > 255) {
                validationError = "RGB values must be whole numbers from 0 to 255."
                return
            }
            setColor("#FF" + byteToHex(red)
                     + byteToHex(green) + byteToHex(blue))
        }

        ColorDialog {
            id: nativeColorDialog
            title: "Choose colour"
            selectedColor: colorPicker.selectedColor
            options: ColorDialog.ShowAlphaChannel
            onAccepted: colorPicker.setColor(
                            colorPicker.colorToHex(selectedColor))
        }

        contentItem: ColumnLayout {
            spacing: 10

            Label {
                text: "HEX colour (#AARRGGBB or #RRGGBB)"
                color: "#94A3B8"
                font.pixelSize: 11
            }

            RowLayout {
                Layout.fillWidth: true

                TextField {
                    id: colorValueField
                    Layout.fillWidth: true
                    color: "#000000"
                    placeholderTextColor: "#000000"
                    selectByMouse: true
                    background: Rectangle {
                        radius: 5
                        color: "#FFFFFF"
                        border.color: "#64748B"
                    }
                    onTextEdited: {
                        colorPicker.validationError = ""
                        if (editModal.isValidColor(text.trim()))
                            colorPicker.setColor(text.trim(), false)
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    color: colorPicker.selectedColor
                    border.color: "#64748B"
                    radius: 4
                }

                CursorButton {
                    text: "Pick…"
                    onClicked: nativeColorDialog.open()
                }
            }

            Label {
                text: "RGB"
                color: "#94A3B8"
                font.pixelSize: 11
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Label { text: "R"; color: "#CBD5E1" }
                TextField {
                    id: redValueField
                    Layout.fillWidth: true
                    color: "#000000"
                    validator: IntValidator { bottom: 0; top: 255 }
                    selectByMouse: true
                    background: Rectangle {
                        radius: 5
                        color: "#FFFFFF"
                        border.color: "#64748B"
                    }
                    onEditingFinished: colorPicker.updateFromRgb()
                }
                Label { text: "G"; color: "#CBD5E1" }
                TextField {
                    id: greenValueField
                    Layout.fillWidth: true
                    color: "#000000"
                    validator: IntValidator { bottom: 0; top: 255 }
                    selectByMouse: true
                    background: Rectangle {
                        radius: 5
                        color: "#FFFFFF"
                        border.color: "#64748B"
                    }
                    onEditingFinished: colorPicker.updateFromRgb()
                }
                Label { text: "B"; color: "#CBD5E1" }
                TextField {
                    id: blueValueField
                    Layout.fillWidth: true
                    color: "#000000"
                    validator: IntValidator { bottom: 0; top: 255 }
                    selectByMouse: true
                    background: Rectangle {
                        radius: 5
                        color: "#FFFFFF"
                        border.color: "#64748B"
                    }
                    onEditingFinished: colorPicker.updateFromRgb()
                }
            }

            Label {
                visible: colorPicker.validationError.length > 0
                text: colorPicker.validationError
                color: "#FCA5A5"
                font.pixelSize: 10
            }

            Label {
                text: "Palette"
                color: "#94A3B8"
                font.pixelSize: 11
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 6
                rowSpacing: 6
                columnSpacing: 6

                Repeater {
                    model: ["#00000000", "#FFFFFFFF", "#FF111827", "#FFEF4444",
                            "#FFF59E0B", "#FF10B981", "#FF06B6D4", "#FF3B82F6",
                            "#FF8B5CF6", "#FFF43F5E", "#FFEC4899", "#FF854D0E"]

                    delegate: CursorButton {
                        required property string modelData
                        Layout.preferredWidth: 42
                        Layout.preferredHeight: 28
                        text: ""
                        background: Rectangle {
                            radius: 4
                            color: modelData
                            border.color: "#64748B"
                        }
                        onClicked: colorPicker.setColor(modelData)
                    }
                }
            }
        }

        footer: RowLayout {
            spacing: 8
            CursorButton {
                text: "Remove text background"
                visible: colorPicker.targetIndex >= 0
                         && colorPicker.targetProperty === "bgColor"
                         && layersModel.get(colorPicker.targetIndex).kind === "text"
                onClicked: {
                    editModal.setLayerProperty(
                        colorPicker.targetIndex, colorPicker.targetProperty,
                        "#00000000")
                    colorPicker.accept()
                }
            }
            CursorButton {
                text: "Cancel"
                onClicked: colorPicker.reject()
            }
            CursorButton {
                text: "Apply"
                onClicked: {
                    const selectedColor = colorValueField.text.trim()
                    if (!editModal.isValidColor(selectedColor)) {
                        colorPicker.validationError =
                                "Enter a valid hex colour, such as #FF336699."
                        return
                    }
                    editModal.setLayerProperty(
                        colorPicker.targetIndex,
                        colorPicker.targetProperty,
                        colorPicker.colorToHex(colorPicker.selectedColor))
                    colorPicker.accept()
                }
            }
        }
    }

    title: "EDIT TEMPLATE"
    modal: true
    standardButtons: Dialog.NoButton
    width: Math.min(940, hostWidth - 48)
    height: Math.min(600, hostHeight - 48)
    anchors.centerIn: Overlay.overlay
    padding: 10
    palette.buttonText: "#FFFFFF"

    function openForTemplate(name, layers, metadata) {
        ++imageImportSession
        imageImportMessage = ""
        imageImportFailed = false
        templateName = name
        originalTemplateName = name
        const templateMetadata = metadata || ({})
        templateCategory = templateMetadata.category || "General"
        templateBehavior = templateMetadata.behavior || "static"
        behaviorValue = templateMetadata.behaviorValue || ""
        pendingLayers = Array.isArray(layers) ? layers.slice() : []
        layersModel.clear()
        selectedIndex = -1
        selectedIndices = []
        saveSucceeded = false
        saveErrorMessage = ""
        undoStack = []
        redoStack = []
        lastHistoryKey = ""
        lastHistoryTimestamp = 0
        open()
    }

    function importTemplateImage(fileUrl) {
        if (!mediaLibrary || typeof mediaLibrary.importFilesWithIds !== "function") {
            imageImportMessage = "The Backgrounds library is unavailable; the image was not added."
            imageImportFailed = true
            return
        }
        const mediaIds = mediaLibrary.importFilesWithIds([fileUrl], "Backgrounds")
        if (!mediaIds || mediaIds.length !== 1) {
            imageImportMessage = mediaLibrary.statusMessage
                    || "The image could not be saved to Backgrounds."
            imageImportFailed = true
            return
        }
        const mediaId = String(mediaIds[0])
        const pending = Object.assign({}, pendingTemplateImageImports)
        pending[mediaId] = imageImportSession
        pendingTemplateImageImports = pending
        imageImportMessage = "Saving image to Backgrounds…"
        imageImportFailed = false
    }

    function completeTemplateImageImport(mediaId, success, message) {
        const id = String(mediaId || "")
        const pendingSession = pendingTemplateImageImports[id]
        if (pendingSession === undefined)
            return
        const pending = Object.assign({}, pendingTemplateImageImports)
        delete pending[id]
        pendingTemplateImageImports = pending
        if (pendingSession !== imageImportSession || !visible)
            return
        if (!success) {
            imageImportMessage = message
                    || "The image could not be saved to Backgrounds."
            imageImportFailed = true
            return
        }
        const item = mediaLibrary.itemById(id)
        if (!item || !item.fileUrl || item.category !== "Backgrounds") {
            imageImportMessage =
                    "The image was saved, but could not be added to this template."
            imageImportFailed = true
            return
        }
        addLayer("image", item.fileUrl, item.displayName)
        imageImportMessage = "Image saved to Backgrounds and added to this template."
        imageImportFailed = false
    }

    function historySnapshot() {
        const layers = []
        for (let i = 0; i < layersModel.count; ++i) {
            layers.push(JSON.parse(JSON.stringify(
                Object.assign({}, layersModel.get(i)))))
        }
        return {
            "layers": layers,
            "templateName": templateName,
            "templateCategory": templateCategory,
            "templateBehavior": templateBehavior,
            "behaviorValue": behaviorValue,
            "selectedIndex": selectedIndex,
            "selectedIndices": selectedIndices.slice()
        }
    }

    function recordHistory(key, coalesce) {
        if (restoringHistory)
            return
        const now = Date.now()
        if (coalesce !== false && key === lastHistoryKey
                && now - lastHistoryTimestamp < 500) {
            lastHistoryTimestamp = now
            return
        }
        const nextStack = undoStack.slice()
        nextStack.push(historySnapshot())
        if (nextStack.length > 100)
            nextStack.shift()
        undoStack = nextStack
        redoStack = []
        lastHistoryKey = key
        lastHistoryTimestamp = now
    }

    function restoreHistorySnapshot(snapshot) {
        restoringHistory = true
        layersModel.clear()
        for (let i = 0; i < snapshot.layers.length; ++i)
            layersModel.append(snapshot.layers[i])
        templateName = snapshot.templateName
        templateCategory = snapshot.templateCategory
        templateBehavior = snapshot.templateBehavior
        behaviorValue = snapshot.behaviorValue
        selectedIndices = snapshot.selectedIndices.filter(function(index) {
            return index >= 0 && index < layersModel.count
        })
        selectedIndex = selectedIndices.indexOf(snapshot.selectedIndex) >= 0
                ? snapshot.selectedIndex
                : selectedIndices.length > 0 ? selectedIndices[0] : -1
        ++modelRevision
        restoringHistory = false
        lastHistoryKey = ""
        lastHistoryTimestamp = 0
    }

    function undo() {
        if (undoStack.length === 0)
            return
        const previous = undoStack[undoStack.length - 1]
        undoStack = undoStack.slice(0, -1)
        redoStack = redoStack.concat([historySnapshot()])
        restoreHistorySnapshot(previous)
    }

    function redo() {
        if (redoStack.length === 0)
            return
        const next = redoStack[redoStack.length - 1]
        redoStack = redoStack.slice(0, -1)
        undoStack = undoStack.concat([historySnapshot()])
        restoreHistorySnapshot(next)
    }

    function detectedImageBounds(source, trimWhitespace) {
        if (!graphics || !source || typeof graphics.imageContentBounds !== "function") {
            return {
                "valid": false,
                "error": "Image boundary detection is unavailable."
            }
        }
        return graphics.imageContentBounds(source, trimWhitespace)
    }

    function isValidColor(value) {
        return /^#(?:[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$/.test(value)
    }

    function savedBackgroundImages() {
        mediaCatalogRevision
        if (!mediaLibrary || typeof mediaLibrary.items !== "function")
            return []
        return mediaLibrary.items().filter(function(item) {
            return item.category === "Backgrounds"
                    && item.mediaType === "image"
        })
    }

    function updateImageTrim(index, trimWhitespace) {
        if (index < 0 || index >= layersModel.count)
            return
        const layer = layersModel.get(index)
        const bounds = detectedImageBounds(layer.source, trimWhitespace)
        if (!bounds.valid) {
            imageBoundsWarning = bounds.error || "Could not detect image boundaries."
            return
        }
        const oldCropX = Number(layer.cropX) || 0
        const oldCropY = Number(layer.cropY) || 0
        const oldCropWidth = Number(layer.cropWidth) || 1
        const oldCropHeight = Number(layer.cropHeight) || 1
        const fullWidth = layer.wSize / oldCropWidth
        const fullHeight = layer.hSize / oldCropHeight
        const fullX = layer.xPos - oldCropX * fullWidth
        const fullY = layer.yPos - oldCropY * fullHeight
        setLayerProperty(index, "cropX", bounds.cropX)
        setLayerProperty(index, "cropY", bounds.cropY)
        setLayerProperty(index, "cropWidth", bounds.cropWidth)
        setLayerProperty(index, "cropHeight", bounds.cropHeight)
        setLayerProperty(index, "imageWidth", bounds.imageWidth)
        setLayerProperty(index, "imageHeight", bounds.imageHeight)
        setLayerProperty(index, "hasTransparency", bounds.hasTransparency)
        setLayerProperty(index, "trimWhitespace", trimWhitespace)
        setLayerProperty(index, "xPos", fullX + bounds.cropX * fullWidth)
        setLayerProperty(index, "yPos", fullY + bounds.cropY * fullHeight)
        setLayerProperty(index, "wSize", bounds.cropWidth * fullWidth)
        setLayerProperty(index, "hSize", bounds.cropHeight * fullHeight)
        imageBoundsWarning = ""
    }

    function schedulePendingLayerRestore() {
        if (editModal.visible && pendingLayers.length > 0)
            layoutSettleTimer.restart()
    }

    function restorePendingLayers() {
        imageBoundsWarning = ""
        const currentWidth = Math.max(1, canvasArea.width)
        const currentHeight = Math.max(1, canvasArea.height)
        for (let i = 0; i < pendingLayers.length; ++i) {
            const layer = pendingLayers[i]
            const previousWidth = Number(layer.canvasWidth)
            const previousHeight = Number(layer.canvasHeight)
            const scaleX = Number.isFinite(previousWidth) && previousWidth > 0
                    ? currentWidth / previousWidth : 1
            const scaleY = Number.isFinite(previousHeight) && previousHeight > 0
                    ? currentHeight / previousHeight : 1
            let scaledWidth = Number(layer.wSize) * scaleX
            let scaledHeight = Number(layer.hSize) * scaleY
            const imageLayer = layer.kind === "image"
            const imageObject = imageLayer && layer.imageObject !== false
            const minWidth = imageObject || layer.kind === "text" ? 1 : 70
            const minHeight = imageObject || layer.kind === "text" ? 1 : 36
            let layerWidth = Math.max(
                Math.min(minWidth, currentWidth),
                Math.min(currentWidth, Number.isFinite(scaledWidth) && scaledWidth > 0
                         ? scaledWidth : currentWidth))
            let layerHeight = Math.max(
                Math.min(minHeight, currentHeight),
                Math.min(currentHeight, Number.isFinite(scaledHeight) && scaledHeight > 0
                         ? scaledHeight : currentHeight))
            let scaledX = Number(layer.xPos) * scaleX
            let scaledY = Number(layer.yPos) * scaleY
            const trimWhitespace = imageObject && layer.trimWhitespace === true
            const hasStoredCrop = imageLayer && (!imageObject || (
                    Number.isFinite(Number(layer.cropX))
                    && Number.isFinite(Number(layer.cropY))
                    && Number.isFinite(Number(layer.cropWidth))
                    && Number.isFinite(Number(layer.cropHeight))))
            const detectedBounds = imageLayer
                    ? detectedImageBounds(layer.source, trimWhitespace) : ({})
            const cropX = !imageObject ? 0 : hasStoredCrop ? Number(layer.cropX)
                       : detectedBounds.valid ? detectedBounds.cropX : 0
            const cropY = !imageObject ? 0 : hasStoredCrop ? Number(layer.cropY)
                       : detectedBounds.valid ? detectedBounds.cropY : 0
            const cropWidth = !imageObject ? 1 : hasStoredCrop ? Number(layer.cropWidth)
                           : detectedBounds.valid ? detectedBounds.cropWidth : 1
            const cropHeight = !imageObject ? 1 : hasStoredCrop ? Number(layer.cropHeight)
                            : detectedBounds.valid ? detectedBounds.cropHeight : 1
            const imageWidth = Number(layer.imageWidth)
                    || (detectedBounds.valid ? detectedBounds.imageWidth : 0)
            const imageHeight = Number(layer.imageHeight)
                    || (detectedBounds.valid ? detectedBounds.imageHeight : 0)
            const shapeType = layer.shapeType || "rectangle"
            if (imageObject && !hasStoredCrop && detectedBounds.valid) {
                scaledX += cropX * scaledWidth
                scaledY += cropY * scaledHeight
                scaledWidth *= cropWidth
                scaledHeight *= cropHeight
            } else if (imageObject && !detectedBounds.valid) {
                imageBoundsWarning = detectedBounds.error
                        || "Could not detect image boundaries."
            }
            if (imageObject && layer.aspectLocked !== false
                    && imageWidth > 0 && imageHeight > 0
                    && cropWidth > 0 && cropHeight > 0
                    && scaledWidth > 0 && scaledHeight > 0) {
                const aspect = imageWidth * cropWidth / (imageHeight * cropHeight)
                const fittedWidth = Math.min(scaledWidth, scaledHeight * aspect)
                const fittedHeight = fittedWidth / aspect
                scaledX += (scaledWidth - fittedWidth) / 2
                scaledY += (scaledHeight - fittedHeight) / 2
                scaledWidth = fittedWidth
                scaledHeight = fittedHeight
            }
            if (layer.kind === "shape"
                    && (shapeType === "circle" || shapeType === "square")) {
                const side = Math.min(scaledWidth, scaledHeight)
                scaledX += (scaledWidth - side) / 2
                scaledY += (scaledHeight - side) / 2
                scaledWidth = side
                scaledHeight = side
            }
            if (imageObject || layer.kind === "shape") {
                layerWidth = Math.max(minWidth, Math.min(currentWidth, scaledWidth))
                layerHeight = Math.max(minHeight, Math.min(currentHeight, scaledHeight))
            }
            layersModel.append(Object.assign({}, layer, {
                "xPos": Math.max(0, Math.min(
                                  currentWidth - layerWidth,
                                  Number.isFinite(scaledX) ? scaledX : 0)),
                "yPos": Math.max(0, Math.min(
                                  currentHeight - layerHeight,
                                  Number.isFinite(scaledY) ? scaledY : 0)),
                "wSize": layerWidth,
                "hSize": layerHeight,
                "cropX": cropX,
                "cropY": cropY,
                "cropWidth": cropWidth,
                "cropHeight": cropHeight,
                "imageWidth": imageWidth,
                "imageHeight": imageHeight,
                "hasTransparency": imageObject && detectedBounds.valid
                                   ? detectedBounds.hasTransparency : false,
                "imageObject": imageObject,
                "trimWhitespace": trimWhitespace,
                "aspectLocked": imageObject ? layer.aspectLocked !== false
                                 : layer.kind === "shape"
                                   ? shapeType === "circle" || shapeType === "square"
                                     || layer.aspectLocked === true
                                   : false,
                "imageRotation": imageLayer || layer.kind === "shape"
                                 ? Number(layer.rotation !== undefined
                                          ? layer.rotation : layer.imageRotation) || 0
                                 : 0,
                "fontFamily": layer.fontFamily || "Arial",
                "entranceAnimation": layer.entranceAnimation || "Fade",
                "entranceSlideDirection": layer.entranceSlideDirection || "Left",
                "exitAnimation": layer.exitAnimation || "Fade",
                "animationDurationMs": Number(layer.animationDurationMs) || 550,
                "shapeType": shapeType,
                "cornerRadius": Number(layer.cornerRadius) || 0,
                "outlineColor": layer.outlineColor || "#FFFFFFFF",
                "outlineWidth": layer.outlineWidth === undefined
                                 ? 3 : Number(layer.outlineWidth),
                "outlineEnabled": layer.outlineEnabled === true,
                "elementOpacity": layer.opacity === undefined ? 1 : Number(layer.opacity),
                "groupId": layer.groupId || "",
                "activeAfterMs": Number(layer.activeAfterMs) || 0,
                "activeDurationMs": Number(layer.activeDurationMs) || 0,
                "animationRepeat": layer.animationRepeat === true,
                "fitToContent": layer.fitToContent === undefined
                                ? layer.kind === "text"
                                : layer.fitToContent === true,
                "canvasWidth": currentWidth,
                "canvasHeight": currentHeight
            }))
        }
        pendingLayers = []
        selectedIndex = layersModel.count > 0 ? 0 : -1
        selectedIndices = selectedIndex >= 0 ? [selectedIndex] : []
        canvasArea.forceActiveFocus()
    }

    Timer {
        id: layoutSettleTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (editModal.visible)
                editModal.restorePendingLayers()
        }
    }

    onOpened: layoutSettleTimer.restart()
    onClosed: layoutSettleTimer.stop()

    function metadataSnapshot() {
        return {
            "category": templateCategory,
            "behavior": templateBehavior,
            "behaviorValue": behaviorValue
        }
    }

    function addLayer(kind, sourceOrText, label) {
        recordHistory("layers:add", false)
        const index = layersModel.count
        const bounds = kind === "image"
                ? detectedImageBounds(sourceOrText, true) : ({})
        let imageWidth = 260
        let imageHeight = 160
        if (kind === "image" && bounds.valid
                && bounds.cropWidth > 0 && bounds.cropHeight > 0) {
            const aspect = bounds.imageWidth * bounds.cropWidth
                    / (bounds.imageHeight * bounds.cropHeight)
            if (aspect >= imageWidth / imageHeight)
                imageHeight = imageWidth / aspect
            else
                imageWidth = imageHeight * aspect
        }
        if (kind === "image" && !bounds.valid)
            imageBoundsWarning = bounds.error || "Could not detect image boundaries."
        else if (kind === "image")
            imageBoundsWarning = ""
        layersModel.append({
            "kind": kind,
            "label": label,
            "source": kind === "image" || kind === "video" ? sourceOrText : "",
            "textContent": kind === "text" ? sourceOrText : "",
            "xPos": 80 + (index * 24) % 240,
            "yPos": 70 + (index * 24) % 160,
            "wSize": kind === "text" ? 340 : kind === "shape" ? 160 : imageWidth,
            "hSize": kind === "text" ? 72 : kind === "shape" ? 160 : imageHeight,
            "cropX": bounds.valid ? bounds.cropX : 0,
            "cropY": bounds.valid ? bounds.cropY : 0,
            "cropWidth": bounds.valid ? bounds.cropWidth : 1,
            "cropHeight": bounds.valid ? bounds.cropHeight : 1,
            "imageWidth": bounds.valid ? bounds.imageWidth : 0,
            "imageHeight": bounds.valid ? bounds.imageHeight : 0,
            "hasTransparency": bounds.valid ? bounds.hasTransparency : false,
            "imageObject": kind === "image",
            "trimWhitespace": kind === "image",
            "aspectLocked": kind === "image"
                            || (kind === "shape"
                                && (sourceOrText === "circle"
                                    || sourceOrText === "square")),
            "imageRotation": 0,
            "shapeType": kind === "shape" ? sourceOrText : "rectangle",
            "cornerRadius": 0,
            "outlineColor": "#FFFFFFFF",
            "outlineWidth": 3,
            "outlineEnabled": false,
            "elementOpacity": 1,
            "groupId": "",
            "activeAfterMs": 0,
            "activeDurationMs": 0,
            "animationRepeat": false,
            "textColor": "#F8FAFC",
            "bgColor": kind === "text" ? "#00000000" : "#9960A5FA",
            "fontFamily": "Arial",
            "fontSize": 22,
            "fontWeight": 75,
            "alignment": "Center",
            "entranceAnimation": "Fade",
            "entranceSlideDirection": "Left",
            "exitAnimation": "Fade",
            "animationDurationMs": 550,
            "fitToContent": kind === "image" || kind === "text"
        })
        selectedIndex = index
        selectedIndices = [index]
    }

    function currentLayer() {
        modelRevision
        return selectedIndex >= 0 && selectedIndex < layersModel.count
                ? layersModel.get(selectedIndex) : null
    }

    function setLayerProperty(index, propertyName, value, shouldRecord) {
        if (index < 0 || index >= layersModel.count)
            return
        const layer = layersModel.get(index)
        if (layer[propertyName] === value)
            return
        const geometryProperties = [
            "xPos", "yPos", "wSize", "hSize", "cropX", "cropY",
            "cropWidth", "cropHeight", "imageRotation"
        ]
        const historySubject = layer.groupId
                ? "group:" + layer.groupId : "layer:" + index
        if (shouldRecord !== false) {
            recordHistory(historySubject + ":"
                          + (geometryProperties.indexOf(propertyName) >= 0
                             ? "geometry" : propertyName))
        }
        const textProperties = ["textContent", "fontFamily", "fontSize",
                                "fontWeight", "alignment"]
        if (layer.kind === "text" && textProperties.indexOf(propertyName) >= 0)
            layersModel.setProperty(index, "fitToContent", true)
        if (layer.kind === "shape" && propertyName === "outlineColor")
            layersModel.setProperty(index, "outlineEnabled", true)
        else if (layer.kind === "shape" && propertyName === "outlineWidth")
            layersModel.setProperty(index, "outlineEnabled", Number(value) > 0)
        const groupProperties = ["entranceAnimation", "entranceSlideDirection",
                                 "exitAnimation",
                                 "animationDurationMs", "activeAfterMs",
                                 "activeDurationMs", "animationRepeat"]
        const groupId = layer.groupId || ""
        if (groupId && groupProperties.indexOf(propertyName) >= 0) {
            for (let i = 0; i < layersModel.count; ++i) {
                if (layersModel.get(i).groupId === groupId)
                    layersModel.setProperty(i, propertyName, value)
            }
        } else {
            layersModel.setProperty(index, propertyName, value)
        }
        ++modelRevision
    }

    function duplicateSelectedLayers() {
        const selected = selectedIndices.filter(function(index) {
            return index >= 0 && index < layersModel.count
        }).sort(function(a, b) { return a - b })
        if (selected.length === 0)
            return

        recordHistory("layers:duplicate", false)
        const duplicatedGroups = ({})
        const duplicateIndices = []
        for (let i = 0; i < selected.length; ++i) {
            const layer = layersModel.get(selected[i])
            const oldGroupId = String(layer.groupId || "")
            let groupId = ""
            if (oldGroupId.length > 0) {
                if (!duplicatedGroups[oldGroupId])
                    duplicatedGroups[oldGroupId] =
                            "group-copy-" + Date.now().toString(36)
                            + "-" + layersModel.count.toString(36)
                groupId = duplicatedGroups[oldGroupId]
            }
            const nextX = layer.xPos + 24 <= canvasArea.width - layer.wSize
                    ? layer.xPos + 24 : Math.max(0, layer.xPos - 24)
            const nextY = layer.yPos + 24 <= canvasArea.height - layer.hSize
                    ? layer.yPos + 24 : Math.max(0, layer.yPos - 24)
            layersModel.append(Object.assign({}, layer, {
                "label": "Copy of " + layer.label,
                "xPos": nextX,
                "yPos": nextY,
                "groupId": groupId
            }))
            duplicateIndices.push(layersModel.count - 1)
        }
        selectedIndices = duplicateIndices
        selectedIndex = duplicateIndices[duplicateIndices.length - 1]
        ++modelRevision
    }

    function deleteSelectedLayers() {
        const selected = selectedIndices.slice().sort(
            function(a, b) { return b - a })
        if (selected.length === 0)
            return
        recordHistory("layers:delete", false)
        const nextIndex = selected[selected.length - 1]
        for (let i = 0; i < selected.length; ++i)
            layersModel.remove(selected[i], 1)
        selectedIndex = layersModel.count > 0
                ? Math.min(nextIndex, layersModel.count - 1) : -1
        selectedIndices = selectedIndex >= 0 ? [selectedIndex] : []
        ++modelRevision
    }

    function selectLayer(index, modifiers) {
        const useToggle = modifiers
                && (modifiers & (Qt.ControlModifier | Qt.MetaModifier)) !== 0
        const layer = layersModel.get(index)
        if (useToggle) {
            const selection = selectedIndices.slice()
            const toggleIndices = []
            if (layer.groupId) {
                for (let i = 0; i < layersModel.count; ++i) {
                    if (layersModel.get(i).groupId === layer.groupId)
                        toggleIndices.push(i)
                }
            } else {
                toggleIndices.push(index)
            }
            const removeGroup = toggleIndices.some(function(groupIndex) {
                return selection.indexOf(groupIndex) >= 0
            })
            for (let i = 0; i < toggleIndices.length; ++i) {
                const toggleIndex = toggleIndices[i]
                const existing = selection.indexOf(toggleIndex)
                if (removeGroup) {
                    if (existing >= 0)
                        selection.splice(existing, 1)
                } else if (existing < 0) {
                    selection.push(toggleIndex)
                }
            }
            selectedIndices = selection
            selectedIndex = selection.length > 0
                    ? (selection.indexOf(index) >= 0 ? index
                       : selection[selection.length - 1]) : -1
            return
        }
        if (selectedIndices.indexOf(index) >= 0) {
            selectedIndex = index
            return
        }
        if (layer.groupId) {
            const groupSelection = []
            for (let i = 0; i < layersModel.count; ++i) {
                if (layersModel.get(i).groupId === layer.groupId)
                    groupSelection.push(i)
            }
            selectedIndices = groupSelection
        } else {
            selectedIndices = [index]
        }
        selectedIndex = index
    }

    function groupSelectedLayers() {
        if (selectedIndices.length < 2)
            return
        let groupId = ""
        for (let i = 0; i < selectedIndices.length && !groupId; ++i)
            groupId = layersModel.get(selectedIndices[i]).groupId || ""
        const alreadyGrouped = groupId && selectedIndices.every(function(index) {
            return layersModel.get(index).groupId === groupId
        })
        if (alreadyGrouped)
            return
        recordHistory("layers:group", false)
        if (!groupId)
            groupId = "group-" + Date.now().toString(36)
        const active = layersModel.get(selectedIndex)
        const sharedProperties = ["entranceAnimation", "entranceSlideDirection",
                                 "exitAnimation",
                                 "animationDurationMs", "activeAfterMs",
                                 "activeDurationMs", "animationRepeat"]
        for (let i = 0; i < selectedIndices.length; ++i) {
            const index = selectedIndices[i]
            layersModel.setProperty(index, "groupId", groupId)
            for (let p = 0; p < sharedProperties.length; ++p) {
                const property = sharedProperties[p]
                layersModel.setProperty(index, property, active[property])
            }
        }
        ++modelRevision
    }

    function moveSelectedLayers(deltaX, deltaY) {
        if (selectedIndices.length === 0)
            return
        const activeLayer = layersModel.get(selectedIndex)
        recordHistory(activeLayer.groupId
                      ? "group:" + activeLayer.groupId + ":geometry"
                      : "selection:geometry")
        for (let i = 0; i < selectedIndices.length; ++i) {
            const index = selectedIndices[i]
            const layer = layersModel.get(index)
            layersModel.setProperty(index, "xPos", Math.max(
                0, Math.min(canvasArea.width - layer.wSize,
                            layer.xPos + deltaX)))
            layersModel.setProperty(index, "yPos", Math.max(
                0, Math.min(canvasArea.height - layer.hSize,
                            layer.yPos + deltaY)))
        }
        ++modelRevision
    }

    function ungroupSelectedLayers() {
        if (selectedIndex < 0 || selectedIndex >= layersModel.count)
            return
        const groupId = layersModel.get(selectedIndex).groupId
        if (!groupId)
            return
        recordHistory("layers:ungroup", false)
        for (let i = 0; i < layersModel.count; ++i) {
            if (layersModel.get(i).groupId === groupId)
                layersModel.setProperty(i, "groupId", "")
        }
        selectedIndices = [selectedIndex]
        ++modelRevision
    }

    function resizeLayer(index, width, height, axis) {
        const layer = layersModel.get(index)
        if ((layer.kind !== "image" && layer.kind !== "shape")
                || !layer.aspectLocked) {
            setLayerProperty(index, "wSize", Math.round(width))
            setLayerProperty(index, "hSize", Math.round(height))
            return
        }
        const currentWidth = Math.max(1, Number(layer.wSize))
        const currentHeight = Math.max(1, Number(layer.hSize))
        let scale
        if (axis === "width")
            scale = width / currentWidth
        else if (axis === "height")
            scale = height / currentHeight
        else
            scale = Math.abs(width - currentWidth) / currentWidth
                    >= Math.abs(height - currentHeight) / currentHeight
                    ? width / currentWidth : height / currentHeight
        const maximumScale = Math.max(0.01, Math.min(
            (canvasArea.width - Number(layer.xPos)) / currentWidth,
            (canvasArea.height - Number(layer.yPos)) / currentHeight))
        const minimumScale = Math.min(
            maximumScale,
            Math.max(layerItemMinimumWidth / currentWidth,
                     layerItemMinimumHeight / currentHeight))
        scale = Math.max(minimumScale, Math.min(maximumScale, scale))
        setLayerProperty(index, "wSize", Math.round(currentWidth * scale))
        setLayerProperty(index, "hSize", Math.round(currentHeight * scale))
    }

    readonly property real layerItemMinimumWidth: 1
    readonly property real layerItemMinimumHeight: 1

    function layersSnapshot() {
        const result = []
        for (let i = 0; i < layersModel.count; ++i) {
            const layer = layersModel.get(i)
            result.push({
                "kind": layer.kind,
                "label": layer.label,
                "source": layer.source,
                "textContent": layer.textContent,
                "xPos": layer.xPos,
                "yPos": layer.yPos,
                "wSize": layer.wSize,
                "hSize": layer.hSize,
                "cropX": layer.cropX,
                "cropY": layer.cropY,
                "cropWidth": layer.cropWidth,
                "cropHeight": layer.cropHeight,
                "imageWidth": layer.imageWidth,
                "imageHeight": layer.imageHeight,
                "imageObject": layer.imageObject,
                "trimWhitespace": layer.trimWhitespace,
                "aspectLocked": layer.aspectLocked,
                "rotation": layer.imageRotation,
                "shapeType": layer.shapeType,
                "cornerRadius": layer.cornerRadius,
                "outlineColor": String(layer.outlineColor),
                "outlineWidth": layer.outlineWidth,
                "outlineEnabled": layer.outlineEnabled,
                "opacity": layer.elementOpacity,
                "groupId": layer.groupId,
                "activeAfterMs": layer.activeAfterMs,
                "activeDurationMs": layer.activeDurationMs,
                "animationRepeat": layer.animationRepeat,
                "textColor": String(layer.textColor),
                "bgColor": String(layer.bgColor),
                "fontFamily": layer.fontFamily || "Arial",
                "fontSize": layer.fontSize,
                "fontWeight": layer.fontWeight,
                "alignment": layer.alignment,
                "entranceAnimation": layer.entranceAnimation,
                "entranceSlideDirection": layer.entranceSlideDirection,
                "exitAnimation": layer.exitAnimation,
                "animationDurationMs": layer.animationDurationMs,
                "fitToContent": false,
                "canvasWidth": canvasArea.width,
                "canvasHeight": canvasArea.height
            })
        }
        return result
    }

    background: Rectangle {
        radius: 12
        color: "#09101C"
        border.color: "#06E6D4"
        border.width: 1.5
    }

    header: Rectangle {
        color: "#0D1626"
        implicitHeight: 48
        radius: 12

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 14

            Label {
                Layout.fillWidth: true
                text: editModal.templateName.length > 0
                      ? "EDIT TEMPLATE  ·  " + editModal.templateName
                      : editModal.title
                color: "#F8FAFC"
                font.pixelSize: 15
                font.bold: true
                font.letterSpacing: 1
                elide: Text.ElideRight
            }

            CursorToolButton {
                id: closeButton
                text: "✕"
                onClicked: editModal.reject()
                contentItem: Label {
                    text: closeButton.text
                    color: "#FFFFFF"
                    font.pixelSize: 14
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }

    contentItem: ColumnLayout {
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            CursorButton {
                id: addImageButton
                text: "+ Add Image"
                implicitHeight: 34
                onClicked: imageSourceMenu.open()
                contentItem: Label {
                    text: addImageButton.text
                    color: "#FFFFFF"
                    font.pixelSize: 12
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    radius: 6
                    color: "#0B5B56"
                }
                leftPadding: 14
                rightPadding: 14
            }

            CursorButton {
                id: addTextButton
                text: "+ Add Text"
                implicitHeight: 34
                onClicked:
                    editModal.addLayer("text", "NEW OVERLAY TEXT", "Text Layer")
                contentItem: Label {
                    text: addTextButton.text
                    color: "#FFFFFF"
                    font.pixelSize: 12
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    radius: 6
                    color: "#5B468C"
                }
                leftPadding: 14
                rightPadding: 14
            }

            TemplateComboBox {
                id: shapeSelector
                Layout.preferredWidth: 112
                model: ["circle", "square", "triangle", "rectangle",
                        "horizontal-line", "vertical-line", "vertical-lines", "trapezium",
                        "parallelogram", "diamond", "pentagon", "hexagon",
                        "star", "arrow"]
            }

            CursorButton {
                id: addShapeButton
                text: "+ Add Shape"
                implicitHeight: 34
                onClicked: editModal.addLayer(
                               "shape", shapeSelector.currentText, "Shape Layer")
            }

            CursorButton {
                id: addVideoButton
                text: "+ Add Video"
                implicitHeight: 34
                onClicked: videoPicker.open()
                contentItem: Label {
                    text: addVideoButton.text
                    color: "#FFFFFF"
                    font.pixelSize: 12
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    radius: 6
                    color: "#047857"
                }
                leftPadding: 14
                rightPadding: 14
            }

            Item {
                Layout.fillWidth: true
            }

            CursorButton {
                id: bringFrontButton
                text: "Bring Front"
                enabled: editModal.selectedIndex >= 0
                         && editModal.selectedIndex < layersModel.count - 1
                onClicked: {
                    editModal.recordHistory("layers:reorder", false)
                    layersModel.move(editModal.selectedIndex,
                                     layersModel.count - 1, 1)
                    editModal.selectedIndex = layersModel.count - 1
                    editModal.selectedIndices = [editModal.selectedIndex]
                }
                contentItem: Label {
                    text: bringFrontButton.text
                    color: "#FFFFFF"
                    font.pixelSize: 11
                }
                background: Rectangle {
                    radius: 5
                    color: "#172437"
                    border.color: "#34475F"
                }
                leftPadding: 10
                rightPadding: 10
            }

            CursorButton {
                id: deleteLayerButton
                text: "Delete Layer"
                enabled: editModal.selectedIndex >= 0
                onClicked: editModal.deleteSelectedLayers()
                contentItem: Label {
                    text: deleteLayerButton.text
                    color: "#FFFFFF"
                    font.pixelSize: 11
                    font.bold: true
                }
                background: Rectangle {
                    radius: 5
                    color: "#7F1D1D"
                    border.color: "#EF4444"
                }
                leftPadding: 10
                rightPadding: 10
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            TextField {
                Layout.fillWidth: true
                text: editModal.templateName
                placeholderText: "Template name"
                color: "#000000"
                placeholderTextColor: "#000000"
                background: Rectangle {
                    radius: 6
                    color: "#FFFFFF"
                    border.color: "#64748B"
                }
                onTextEdited: {
                    if (editModal.templateName !== text) {
                        editModal.recordHistory("template:name")
                        editModal.templateName = text
                    }
                }
            }

            Label {
                visible: inspectorLayout.activeItem !== null
                         && inspectorLayout.activeItem.entranceAnimation === "Slide"
                text: "Slide in from"
                color: "#94A3B8"
                font.pixelSize: 10
            }

            TemplateComboBox {
                id: entranceSlideDirectionSelector
                visible: inspectorLayout.activeItem !== null
                         && inspectorLayout.activeItem.entranceAnimation === "Slide"
                Layout.fillWidth: true
                model: ["Left", "Right", "Top", "Bottom"]
                currentIndex: model.indexOf(
                                  inspectorLayout.activeItem
                                  ? inspectorLayout.activeItem.entranceSlideDirection
                                  : "Left")
                onActivated: function(index) {
                    if (editModal.selectedIndex >= 0)
                        editModal.setLayerProperty(
                            editModal.selectedIndex, "entranceSlideDirection",
                            model[index])
                }
            }

            TemplateComboBox {
                id: categorySelector
                Layout.preferredWidth: 150
                model: ["General", "Worship", "Sermons", "Events", "Announcements",
                        "Giving", "Transitions", "Camera layouts"]
                currentIndex: model.indexOf(editModal.templateCategory)
                onActivated: function(index) {
                    if (editModal.templateCategory === model[index])
                        return
                    editModal.recordHistory("template:category")
                    editModal.templateCategory = model[index]
                }
            }

            TemplateComboBox {
                id: behaviorSelector
                Layout.preferredWidth: 175
                model: ["static", "ticker", "date-time", "countdown", "credits",
                        "sponsor-rotation", "slide-rotation", "instant-replay",
                        "audio-visualizer", "animated-background"]
                currentIndex: model.indexOf(editModal.templateBehavior)
                onActivated: function(index) {
                    if (editModal.templateBehavior === model[index])
                        return
                    editModal.recordHistory("template:behavior")
                    editModal.templateBehavior = model[index]
                }
            }

            TextField {
                Layout.fillWidth: true
                text: editModal.behaviorValue
                placeholderText: "Behavior values (use | to separate)"
                color: "#000000"
                placeholderTextColor: "#000000"
                background: Rectangle {
                    radius: 6
                    color: "#FFFFFF"
                    border.color: "#64748B"
                }
                onTextEdited: {
                    if (editModal.behaviorValue !== text) {
                        editModal.recordHistory("template:behaviorValue")
                        editModal.behaviorValue = text
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 14

            Rectangle {
                id: canvasArea
                Layout.fillWidth: true
                Layout.fillHeight: true
                focus: true
                radius: 8
                clip: true
                color: "#050811"
                border.color: "#1E2F47"
                border.width: 1
                onWidthChanged: editModal.schedulePendingLayerRestore()
                onHeightChanged: editModal.schedulePendingLayerRestore()

                Keys.onPressed: function(event) {
                    if ((event.key === Qt.Key_Delete
                         || event.key === Qt.Key_Backspace)
                            && editModal.selectedIndices.length > 0) {
                        editModal.deleteSelectedLayers()
                        event.accepted = true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        canvasArea.forceActiveFocus()
                        editModal.selectedIndex = -1
                        editModal.selectedIndices = []
                    }
                }

                Repeater {
                    model: layersModel

                    delegate: Rectangle {
                        id: layerItem
                        required property int index
                        required property string kind
                        required property string label
                        required property string source
                        required property string textContent
                        required property string shapeType
                        required property real cornerRadius
                        required property color outlineColor
                        required property real outlineWidth
                        required property bool outlineEnabled
                        required property real elementOpacity
                        required property string groupId
                        required property real activeAfterMs
                        required property real activeDurationMs
                        required property bool animationRepeat
                        required property int imageWidth
                        required property int imageHeight
                        required property bool hasTransparency
                        required property bool imageObject
                        required property real cropX
                        required property real cropY
                        required property real cropWidth
                        required property real cropHeight
                        required property bool trimWhitespace
                        required property bool aspectLocked
                        required property real imageRotation
                        required property real xPos
                        required property real yPos
                        required property real wSize
                        required property real hSize
                        required property color textColor
                        required property color bgColor
                        required property string fontFamily
                        required property int fontSize
                        required property int fontWeight
                        required property string alignment
                        required property string entranceAnimation
                        required property string entranceSlideDirection
                        required property string exitAnimation
                        required property int animationDurationMs
                        required property bool fitToContent

                        readonly property bool isSelected:
                            editModal.selectedIndices.indexOf(index) >= 0
                        readonly property int minW:
                            imageObject || kind === "text" ? 1 : 70
                        readonly property int minH:
                            imageObject || kind === "text" ? 1 : 36
                        readonly property real textBackgroundPadding:
                            kind === "text" && bgColor.a > 0 ? 8 : 0
                        property real previewProgress: 1

                        function scheduleTextFit() {
                            Qt.callLater(function() { layerItem.fitTextToContent() })
                        }

                        function playEntranceAnimation() {
                            editorEntranceAnimation.stop()
                            previewProgress = entranceAnimation === "None" ? 1 : 0
                            if (entranceAnimation !== "None")
                                editorEntranceAnimation.restart()
                        }

                        function fitTextToContent() {
                            if (!layerItem.fitToContent || layerItem.kind !== "text")
                                return
                            const textWidth = Number(textSizeMeasure.implicitWidth)
                            const textHeight = Number(wrappedTextMeasure.paintedHeight)
                            if (!Number.isFinite(textWidth) || !Number.isFinite(textHeight)
                                    || textWidth <= 0 || textHeight <= 0)
                                return
                            const padding = layerItem.textBackgroundPadding * 2
                            const newWidth = Math.max(
                                1, Math.min(canvasArea.width, Math.ceil(textWidth) + padding))
                            const newHeight = Math.max(
                                1, Math.min(canvasArea.height, Math.ceil(textHeight) + padding))
                            const oldRight = layerItem.x + layerItem.width
                            const textX = layerItem.alignment === "Center"
                                    ? layerItem.x + (layerItem.width - newWidth) / 2
                                    : layerItem.alignment === "Right"
                                      ? oldRight - newWidth : layerItem.x
                            const textY = layerItem.y
                                    + (layerItem.height - newHeight) / 2
                            editModal.setLayerProperty(
                                layerItem.index, "fitToContent", false, false)
                            editModal.setLayerProperty(
                                layerItem.index, "xPos",
                                Math.max(0, Math.min(
                                    canvasArea.width - newWidth, Math.round(textX))), false)
                            editModal.setLayerProperty(
                                layerItem.index, "yPos",
                                Math.max(0, Math.min(
                                    canvasArea.height - newHeight, Math.round(textY))), false)
                            editModal.setLayerProperty(
                                layerItem.index, "wSize", newWidth, false)
                            editModal.setLayerProperty(
                                layerItem.index, "hSize", newHeight, false)
                        }

                        visible: true
                        width: Math.min(canvasArea.width, Math.max(minW, wSize))
                        height: Math.min(canvasArea.height, Math.max(minH, hSize))
                        x: entranceAnimation === "Slide"
                           ? xPos + (entranceSlideDirection === "Left"
                                     ? -(xPos + width) * (1 - previewProgress)
                                     : entranceSlideDirection === "Right"
                                       ? (canvasArea.width - xPos)
                                         * (1 - previewProgress) : 0)
                           : Math.max(0, Math.min(canvasArea.width - width, xPos))
                        y: entranceAnimation === "Slide"
                           ? yPos + (entranceSlideDirection === "Top"
                                     ? -(yPos + height) * (1 - previewProgress)
                                     : entranceSlideDirection === "Bottom"
                                       ? (canvasArea.height - yPos)
                                         * (1 - previewProgress) : 0)
                           : entranceAnimation === "Bounce"
                             ? Math.max(0, Math.min(
                                   canvasArea.height - height,
                                   yPos + Math.min(48, canvasArea.height * 0.12)
                                       * (1 - previewProgress)))
                             : Math.max(0, Math.min(canvasArea.height - height, yPos))
                        z: 100 + index
                        rotation: (imageObject || kind === "shape" ? imageRotation : 0)
                                  + (entranceAnimation === "Rotate"
                                     ? 360 * (1 - previewProgress) : 0)
                        opacity: entranceAnimation === "Fade"
                                 || entranceAnimation === "Dissolve"
                                 ? previewProgress : 1
                        scale: entranceAnimation === "Bounce"
                               ? 0.35 + 0.65 * previewProgress
                               : entranceAnimation === "Pulse"
                                 ? 1 + 0.18 * Math.sin(Math.PI * previewProgress)
                               : entranceAnimation === "Zoom"
                                 ? 0.6 + 0.4 * previewProgress : 1
                        transformOrigin: Item.Center
                        color: kind === "text"
                               ? Qt.rgba(bgColor.r, bgColor.g, bgColor.b,
                                         bgColor.a * elementOpacity)
                               : "transparent"
                        radius: 6
                        border.width: kind === "shape"
                                      ? 0 : isSelected ? 2 : 1
                        border.color: isSelected ? "#06E6D4" : "#334155"

                        Component.onCompleted:
                            Qt.callLater(function() { layerItem.playEntranceAnimation() })
                        onEntranceAnimationChanged: layerItem.playEntranceAnimation()
                        onEntranceSlideDirectionChanged: layerItem.playEntranceAnimation()
                        onAnimationDurationMsChanged: layerItem.playEntranceAnimation()
                        onAnimationRepeatChanged: layerItem.playEntranceAnimation()

                        NumberAnimation {
                            id: editorEntranceAnimation
                            target: layerItem
                            property: "previewProgress"
                            from: 0
                            to: 1
                            duration: Math.max(1, layerItem.animationDurationMs)
                            loops: layerItem.animationRepeat
                                   ? Animation.Infinite : 1
                            paused: layerItem.isSelected
                            easing.type: layerItem.entranceAnimation === "Bounce"
                                         ? Easing.OutBounce
                                         : layerItem.entranceAnimation === "Pulse"
                                           ? Easing.Linear : Easing.OutCubic
                        }

                        Image {
                            id: imagePreview
                            anchors.fill: parent
                            visible: layerItem.kind === "image"
                                     && layerItem.source.length > 0
                            source: layerItem.source
                            opacity: layerItem.elementOpacity
                            fillMode: layerItem.imageObject
                                      ? Image.Stretch : Image.PreserveAspectFit
                            sourceClipRect: layerItem.imageObject
                                            && layerItem.imageWidth > 0
                                            && layerItem.imageHeight > 0
                                            ? Qt.rect(layerItem.cropX * layerItem.imageWidth,
                                                      layerItem.cropY * layerItem.imageHeight,
                                                      layerItem.cropWidth * layerItem.imageWidth,
                                                      layerItem.cropHeight * layerItem.imageHeight)
                                            : undefined

                            onStatusChanged: {
                                if (status !== Image.Ready || !layerItem.fitToContent
                                        || layerItem.imageWidth <= 0
                                        || layerItem.imageHeight <= 0)
                                    return
                                const contentWidth = layerItem.imageWidth
                                        * layerItem.cropWidth
                                const contentHeight = layerItem.imageHeight
                                        * layerItem.cropHeight
                                const maxWidth = Math.max(1, canvasArea.width * 0.72)
                                const maxHeight = Math.max(1, canvasArea.height * 0.72)
                                const scale = Math.min(1, maxWidth / contentWidth,
                                                       maxHeight / contentHeight)
                                const width = Math.max(1, Math.round(contentWidth * scale))
                                const height = Math.max(1, Math.round(contentHeight * scale))
                                editModal.setLayerProperty(layerItem.index, "xPos",
                                    Math.max(0, Math.min(canvasArea.width - width,
                                                        layerItem.x)), false)
                                editModal.setLayerProperty(layerItem.index, "yPos",
                                    Math.max(0, Math.min(canvasArea.height - height,
                                                        layerItem.y)), false)
                                editModal.setLayerProperty(
                                    layerItem.index, "wSize", width, false)
                                editModal.setLayerProperty(
                                    layerItem.index, "hSize", height, false)
                                editModal.setLayerProperty(
                                    layerItem.index, "fitToContent", false, false)
                            }
                        }

                        Canvas {
                            id: shapePreview
                            anchors.fill: parent
                            visible: layerItem.kind === "shape"
                            opacity: layerItem.elementOpacity
                            onPaint: {
                                const context = getContext("2d")
                                context.clearRect(0, 0, width, height)
                                context.beginPath()
                                context.fillStyle = layerItem.bgColor
                                context.strokeStyle = layerItem.outlineColor
                                context.lineWidth = layerItem.outlineEnabled
                                        ? layerItem.outlineWidth : 0
                                context.lineJoin = "round"
                                context.lineCap = "round"
                                const inset = context.lineWidth / 2
                                const left = inset
                                const right = width - inset
                                const top = inset
                                const bottom = height - inset
                                const centerX = width / 2
                                const centerY = height / 2
                                const polygon = function(points) {
                                    context.moveTo(points[0][0], points[0][1])
                                    for (let i = 1; i < points.length; ++i)
                                        context.lineTo(points[i][0], points[i][1])
                                    context.closePath()
                                }
                                const roundedRect = function(x, y, rectWidth, rectHeight) {
                                    const radius = Math.max(0, Math.min(
                                        layerItem.cornerRadius
                                            * Math.min(rectWidth, rectHeight),
                                        rectWidth / 2, rectHeight / 2))
                                    if (radius === 0) {
                                        context.rect(x, y, rectWidth, rectHeight)
                                        return
                                    }
                                    context.moveTo(x + radius, y)
                                    context.lineTo(x + rectWidth - radius, y)
                                    context.quadraticCurveTo(
                                        x + rectWidth, y, x + rectWidth, y + radius)
                                    context.lineTo(x + rectWidth, y + rectHeight - radius)
                                    context.quadraticCurveTo(
                                        x + rectWidth, y + rectHeight,
                                        x + rectWidth - radius, y + rectHeight)
                                    context.lineTo(x + radius, y + rectHeight)
                                    context.quadraticCurveTo(
                                        x, y + rectHeight, x, y + rectHeight - radius)
                                    context.lineTo(x, y + radius)
                                    context.quadraticCurveTo(x, y, x + radius, y)
                                    context.closePath()
                                }
                                switch (layerItem.shapeType) {
                                case "circle": {
                                    const side = Math.min(right - left, bottom - top)
                                    context.arc(centerX, centerY, side / 2, 0,
                                                2 * Math.PI)
                                    break
                                }
                                case "square": {
                                    const side = Math.min(right - left, bottom - top)
                                    roundedRect(centerX - side / 2, centerY - side / 2,
                                                side, side)
                                    break
                                }
                                case "rectangle":
                                    roundedRect(left, top, right - left, bottom - top)
                                    break
                                case "triangle":
                                    polygon([[centerX, top], [right, bottom], [left, bottom]])
                                    break
                                case "horizontal-line":
                                    context.moveTo(left, centerY)
                                    context.lineTo(right, centerY)
                                    break
                                case "vertical-line":
                                    context.moveTo(centerX, top)
                                    context.lineTo(centerX, bottom)
                                    break
                                case "vertical-lines":
                                    for (let i = 1; i <= 3; ++i) {
                                        const lineX = left + (right-left) * i / 4
                                        context.moveTo(lineX, top)
                                        context.lineTo(lineX, bottom)
                                    }
                                    break
                                case "trapezium":
                                    polygon([[left + (right-left)*0.2, top],
                                             [right - (right-left)*0.2, top],
                                             [right, bottom], [left, bottom]])
                                    break
                                case "parallelogram":
                                    polygon([[left + (right-left)*0.2, top],
                                             [right, top],
                                             [right - (right-left)*0.2, bottom],
                                             [left, bottom]])
                                    break
                                case "diamond":
                                    polygon([[centerX, top], [right, centerY],
                                             [centerX, bottom], [left, centerY]])
                                    break
                                case "arrow":
                                    polygon([[left, centerY-height*0.18],
                                             [right-width*0.28, centerY-height*0.18],
                                             [right-width*0.28, top],
                                             [right, centerY],
                                             [right-width*0.28, bottom],
                                             [right-width*0.28, centerY+height*0.18],
                                             [left, centerY+height*0.18]])
                                    break
                                case "pentagon":
                                case "hexagon":
                                case "star": {
                                    const count = layerItem.shapeType === "pentagon" ? 5
                                                : layerItem.shapeType === "hexagon" ? 6 : 10
                                    const radius = Math.min(right-left, bottom-top) / 2
                                    const points = []
                                    for (let i = 0; i < count; ++i) {
                                        const angle = -Math.PI / 2
                                                + i * 2 * Math.PI / count
                                        const scale = layerItem.shapeType === "star"
                                                && i % 2 ? 0.44 : 1
                                        points.push([centerX + Math.cos(angle)
                                                     * radius * scale,
                                                     centerY + Math.sin(angle)
                                                     * radius * scale])
                                    }
                                    polygon(points)
                                    break
                                }
                                default:
                                    context.rect(left, top, right - left, bottom - top)
                                }
                                if (layerItem.shapeType !== "horizontal-line"
                                        && layerItem.shapeType !== "vertical-line"
                                        && layerItem.shapeType !== "vertical-lines")
                                    context.fill()
                                if (context.lineWidth > 0)
                                    context.stroke()
                            }
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                        }

                        Connections {
                            target: layerItem
                            function onShapeTypeChanged() { shapePreview.requestPaint() }
                            function onCornerRadiusChanged() { shapePreview.requestPaint() }
                            function onBgColorChanged() { shapePreview.requestPaint() }
                            function onOutlineColorChanged() { shapePreview.requestPaint() }
                            function onOutlineWidthChanged() { shapePreview.requestPaint() }
                            function onOutlineEnabledChanged() { shapePreview.requestPaint() }
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 2
                            visible: layerItem.kind === "video"
                            opacity: layerItem.elementOpacity
                            color: "#0A1424"
                            radius: 4

                            Column {
                                anchors.centerIn: parent
                                spacing: 4

                                Label {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "▶ VIDEO LAYER"
                                    color: "#34D399"
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                Label {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Math.max(40, layerItem.width - 20)
                                    text: layerItem.source || "No clip selected"
                                    color: "#94A3B8"
                                    font.pixelSize: 10
                                    elide: Text.ElideMiddle
                                    horizontalAlignment: Text.AlignHCenter
                                }
                            }
                        }

                        Text {
                            id: layerText
                            anchors.fill: parent
                            anchors.margins: layerItem.textBackgroundPadding
                            visible: layerItem.kind === "text"
                            opacity: layerItem.elementOpacity
                            text: layerItem.textContent
                            color: layerItem.textColor
                            font.family: layerItem.fontFamily
                            font.pixelSize: layerItem.fontSize
                            font.weight: layerItem.fontWeight
                            fontSizeMode: Text.Fit
                            minimumPixelSize: 1
                            wrapMode: Text.WrapAnywhere
                            clip: true
                            verticalAlignment: Text.AlignVCenter
                            horizontalAlignment: layerItem.alignment === "Center"
                                                 ? Text.AlignHCenter
                                                 : layerItem.alignment === "Right"
                                                   ? Text.AlignRight : Text.AlignLeft
                            Component.onCompleted: layerItem.scheduleTextFit()
                            onTextChanged: layerItem.scheduleTextFit()
                            onPaintedWidthChanged: layerItem.scheduleTextFit()
                            onPaintedHeightChanged: layerItem.scheduleTextFit()
                        }

                        Text {
                            id: textSizeMeasure
                            visible: false
                            text: layerItem.textContent
                            font.family: layerItem.fontFamily
                            font.pixelSize: layerItem.fontSize
                            font.weight: layerItem.fontWeight
                            wrapMode: Text.NoWrap
                        }

                        Text {
                            id: wrappedTextMeasure
                            visible: false
                            width: Math.max(1, Math.min(
                                canvasArea.width, textSizeMeasure.implicitWidth))
                            text: layerItem.textContent
                            font.family: layerItem.fontFamily
                            font.pixelSize: layerItem.fontSize
                            font.weight: layerItem.fontWeight
                            wrapMode: Text.WrapAnywhere
                        }

                        MouseArea {
                            id: dragArea
                            anchors.fill: parent
                            anchors.margins: layerItem.kind === "text" ? 0 : 8
                            cursorShape: Qt.SizeAllCursor
                            property real startX: 0
                            property real startY: 0

                            onPressed: function(mouse) {
                                canvasArea.forceActiveFocus()
                                editModal.selectLayer(layerItem.index, mouse.modifiers)
                                const point = mapToItem(canvasArea, mouse.x, mouse.y)
                                startX = point.x
                                startY = point.y
                            }

                            onPositionChanged: function(mouse) {
                                if (!pressed)
                                    return
                                const point = mapToItem(canvasArea, mouse.x, mouse.y)
                                editModal.moveSelectedLayers(
                                    point.x - startX, point.y - startY)
                                startX = point.x
                                startY = point.y
                            }

                            onDoubleClicked: function(mouse) {
                                canvasArea.forceActiveFocus()
                                editModal.selectLayer(layerItem.index, mouse.modifiers)
                                editModal.groupSelectedLayers()
                            }
                        }

                        Rectangle {
                            visible: layerItem.isSelected
                            width: 14
                            height: 14
                            radius: 3
                            color: "#06E6D4"
                            border.color: "#041318"
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: -3

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.SizeFDiagCursor
                                property real startX: 0
                                property real startY: 0
                                property real origW: 0
                                property real origH: 0

                                onPressed: function(mouse) {
                                    const point = mapToItem(canvasArea, mouse.x, mouse.y)
                                    startX = point.x
                                    startY = point.y
                                    origW = layerItem.width
                                    origH = layerItem.height
                                }

                                onPositionChanged: function(mouse) {
                                    if (!pressed)
                                        return
                                    const point = mapToItem(canvasArea, mouse.x, mouse.y)
                                    const nextW = Math.max(
                                        layerItem.minW,
                                        Math.min(canvasArea.width - layerItem.x,
                                                 origW + point.x - startX))
                                    const nextH = Math.max(
                                        layerItem.minH,
                                        Math.min(canvasArea.height - layerItem.y,
                                                 origH + point.y - startY))
                                    editModal.resizeLayer(
                                        layerItem.index, nextW, nextH, "both")
                                }
                            }
                        }

                        Rectangle {
                            visible: layerItem.isSelected
                            width: 6
                            height: 18
                            radius: 3
                            color: "#38BDF8"
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.rightMargin: -2

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.SizeHorCursor
                                property real startX: 0
                                property real origW: 0

                                onPressed: function(mouse) {
                                    startX = mapToItem(canvasArea, mouse.x, mouse.y).x
                                    origW = layerItem.width
                                }

                                onPositionChanged: function(mouse) {
                                    if (!pressed)
                                        return
                                    const x = mapToItem(canvasArea, mouse.x, mouse.y).x
                                    const nextW = Math.max(
                                        layerItem.minW,
                                        Math.min(canvasArea.width - layerItem.x,
                                                 origW + x - startX))
                                    editModal.resizeLayer(
                                        layerItem.index, nextW, layerItem.height, "width")
                                }
                            }
                        }

                        Rectangle {
                            visible: layerItem.isSelected
                            width: 18
                            height: 6
                            radius: 3
                            color: "#38BDF8"
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottomMargin: -2

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.SizeVerCursor
                                property real startY: 0
                                property real origH: 0

                                onPressed: function(mouse) {
                                    startY = mapToItem(canvasArea, mouse.x, mouse.y).y
                                    origH = layerItem.height
                                }

                                onPositionChanged: function(mouse) {
                                    if (!pressed)
                                        return
                                    const y = mapToItem(canvasArea, mouse.x, mouse.y).y
                                    const nextH = Math.max(
                                        layerItem.minH,
                                        Math.min(canvasArea.height - layerItem.y,
                                                 origH + y - startY))
                                    editModal.resizeLayer(
                                        layerItem.index, layerItem.width, nextH, "height")
                                }
                            }

                        }

                        Rectangle {
                            visible: layerItem.isSelected
                                     && (layerItem.imageObject
                                         || layerItem.kind === "shape")
                            width: 2
                            height: 14
                            color: "#38BDF8"
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.top
                            anchors.bottomMargin: -1
                        }

                        Rectangle {
                            visible: layerItem.isSelected
                                     && (layerItem.imageObject
                                         || layerItem.kind === "shape")
                            width: 14
                            height: 14
                            radius: 7
                            color: "#38BDF8"
                            border.color: "#041318"
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.top
                            anchors.bottomMargin: -23

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                property real startAngle: 0
                                property real startRotation: 0

                                onPressed: function(mouse) {
                                    const center = layerItem.mapToItem(
                                        canvasArea, layerItem.width / 2,
                                        layerItem.height / 2)
                                    const point = mapToItem(canvasArea, mouse.x, mouse.y)
                                    startAngle = Math.atan2(point.y - center.y,
                                                            point.x - center.x)
                                    startRotation = layerItem.imageRotation
                                }

                                onPositionChanged: function(mouse) {
                                    if (!pressed)
                                        return
                                    const center = layerItem.mapToItem(
                                        canvasArea, layerItem.width / 2,
                                        layerItem.height / 2)
                                    const point = mapToItem(canvasArea, mouse.x, mouse.y)
                                    const angle = Math.atan2(point.y - center.y,
                                                             point.x - center.x)
                                    const degrees = startRotation
                                            + (angle - startAngle) * 180 / Math.PI
                                    editModal.setLayerProperty(
                                        layerItem.index, "imageRotation",
                                        Math.round(degrees))
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 270
                Layout.fillHeight: true
                radius: 8
                color: "#0D1626"
                border.color: "#1E2F47"

                ScrollView {
                    id: inspectorScroll
                    anchors.fill: parent
                    anchors.margins: 12
                    clip: true
                    contentWidth: availableWidth

                    ColumnLayout {
                    id: inspectorLayout
                    width: inspectorScroll.availableWidth
                    spacing: 10

                    Label {
                        text: "TRANSFORM & LAYER"
                        color: "#06E6D4"
                        font.pixelSize: 11
                        font.bold: true
                    }

                    readonly property var activeItem: editModal.currentLayer()

                    Label {
                        Layout.fillWidth: true
                        text: inspectorLayout.activeItem
                              ? inspectorLayout.activeItem.label + " ("
                                + inspectorLayout.activeItem.kind.toUpperCase() + ")"
                              : "No layer selected"
                        color: "#F8FAFC"
                        font.pixelSize: 12
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        CursorButton {
                            Layout.fillWidth: true
                            text: "Group / add selected"
                            enabled: editModal.selectedIndices.length > 1
                            onClicked: editModal.groupSelectedLayers()
                        }
                        CursorButton {
                            Layout.fillWidth: true
                            text: "Ungroup"
                            enabled: editModal.selectedIndex >= 0
                                     && layersModel.get(
                                         editModal.selectedIndex).groupId !== ""
                            onClicked: editModal.ungroupSelectedLayers()
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "Ctrl-click layers, then double-click a selection to group or add it."
                        color: "#94A3B8"
                        font.pixelSize: 9
                        wrapMode: Text.WordWrap
                    }

                    GridLayout {
                        columns: 2
                        columnSpacing: 8
                        rowSpacing: 6
                        enabled: inspectorLayout.activeItem !== null

                        Label {
                            text: "X: " + (inspectorLayout.activeItem
                                               ? inspectorLayout.activeItem.xPos : 0) + " px"
                            color: "#94A3B8"
                            font.pixelSize: 11
                        }
                        Label {
                            text: "Y: " + (inspectorLayout.activeItem
                                               ? inspectorLayout.activeItem.yPos : 0) + " px"
                            color: "#94A3B8"
                            font.pixelSize: 11
                        }
                        Label {
                            text: "W: " + (inspectorLayout.activeItem
                                               ? inspectorLayout.activeItem.wSize : 0) + " px"
                            color: "#94A3B8"
                            font.pixelSize: 11
                        }
                        Label {
                            text: "H: " + (inspectorLayout.activeItem
                                               ? inspectorLayout.activeItem.hSize : 0) + " px"
                            color: "#94A3B8"
                            font.pixelSize: 11
                        }
                    }

                    CheckBox {
                        visible: inspectorLayout.activeItem !== null
                                 && (inspectorLayout.activeItem.imageObject
                                     || inspectorLayout.activeItem.kind === "shape")
                        text: inspectorLayout.activeItem
                              && (inspectorLayout.activeItem.imageObject
                                  || inspectorLayout.activeItem.kind === "shape")
                              ? "Lock image aspect ratio" : "Lock shape aspect ratio"
                        checked: inspectorLayout.activeItem
                                 ? inspectorLayout.activeItem.aspectLocked : true
                        onClicked: {
                            if (editModal.selectedIndex >= 0)
                                editModal.setLayerProperty(
                                    editModal.selectedIndex, "aspectLocked", checked)
                        }
                    }

                    CheckBox {
                        visible: inspectorLayout.activeItem !== null
                                 && inspectorLayout.activeItem.imageObject
                                 && !inspectorLayout.activeItem.hasTransparency
                        text: "Trim background whitespace"
                        checked: inspectorLayout.activeItem
                                 ? inspectorLayout.activeItem.trimWhitespace : false
                        onClicked: editModal.updateImageTrim(
                                       editModal.selectedIndex, checked)
                    }

                    Label {
                        visible: editModal.imageBoundsWarning.length > 0
                        Layout.fillWidth: true
                        text: editModal.imageBoundsWarning
                        color: "#FCA5A5"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                    }

                    Label {
                        visible: editModal.imageImportMessage.length > 0
                        Layout.fillWidth: true
                        text: editModal.imageImportMessage
                        color: editModal.imageImportFailed ? "#FCA5A5" : "#86EFAC"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                    }

                    Label {
                        visible: inspectorLayout.activeItem !== null
                                 && inspectorLayout.activeItem.imageObject
                        text: "Rotation: " + (inspectorLayout.activeItem
                                              ? inspectorLayout.activeItem.imageRotation : 0)
                              + "°"
                        color: "#94A3B8"
                        font.pixelSize: 11
                    }

                    TemplateComboBox {
                        visible: inspectorLayout.activeItem !== null
                                 && inspectorLayout.activeItem.kind === "shape"
                        Layout.fillWidth: true
                        model: ["circle", "square", "triangle", "rectangle",
                                "horizontal-line", "vertical-line", "vertical-lines",
                                "trapezium",
                                "parallelogram", "diamond", "pentagon", "hexagon",
                                "star", "arrow"]
                        currentIndex: model.indexOf(
                                          inspectorLayout.activeItem
                                          ? inspectorLayout.activeItem.shapeType
                                          : "rectangle")
                        onActivated: function(index) {
                            if (editModal.selectedIndex >= 0)
                                editModal.setLayerProperty(
                                    editModal.selectedIndex, "shapeType", model[index])
                        }
                    }

                    RowLayout {
                        visible: inspectorLayout.activeItem !== null
                                 && inspectorLayout.activeItem.kind === "shape"
                        Layout.fillWidth: true

                        CheckBox {
                            Layout.fillWidth: true
                            text: "Show outline"
                            checked: inspectorLayout.activeItem
                                     ? inspectorLayout.activeItem.outlineEnabled : false
                            onClicked: {
                                if (editModal.selectedIndex >= 0)
                                    editModal.setLayerProperty(
                                        editModal.selectedIndex,
                                        "outlineEnabled", checked)
                            }
                        }
                    }

                    RowLayout {
                        visible: inspectorLayout.activeItem !== null
                                 && inspectorLayout.activeItem.kind === "shape"
                        Layout.fillWidth: true

                        CursorButton {
                            text: "Fill"
                            onClicked: {
                                colorPicker.openFor(
                                    editModal.selectedIndex,
                                    "bgColor",
                                    inspectorLayout.activeItem.bgColor)
                            }
                            background: Rectangle {
                                radius: 4
                                color: inspectorLayout.activeItem
                                       ? inspectorLayout.activeItem.bgColor : "#00000000"
                                border.color: "#94A3B8"
                            }
                        }

                        CursorButton {
                            text: "Outline"
                            onClicked: {
                                colorPicker.openFor(
                                    editModal.selectedIndex,
                                    "outlineColor",
                                    inspectorLayout.activeItem.outlineColor)
                            }
                            background: Rectangle {
                                radius: 4
                                color: inspectorLayout.activeItem
                                       ? inspectorLayout.activeItem.outlineColor : "#00000000"
                                border.color: "#94A3B8"
                            }
                        }

                        SpinBox {
                            from: 0
                            to: 50
                            value: inspectorLayout.activeItem
                                   ? inspectorLayout.activeItem.outlineWidth : 3
                            onValueModified: {
                                if (editModal.selectedIndex >= 0)
                                    editModal.setLayerProperty(
                                        editModal.selectedIndex, "outlineWidth", value)
                            }
                        }
                    }

                    RowLayout {
                        visible: inspectorLayout.activeItem !== null
                                 && inspectorLayout.activeItem.kind === "shape"
                                 && (inspectorLayout.activeItem.shapeType === "rectangle"
                                     || inspectorLayout.activeItem.shapeType === "square")
                        Layout.fillWidth: true

                        Label {
                            text: "Corner radius"
                            color: "#94A3B8"
                            font.pixelSize: 11
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: 0
                            to: 0.5
                            stepSize: 0.01
                            value: inspectorLayout.activeItem
                                   ? inspectorLayout.activeItem.cornerRadius : 0
                            onMoved: {
                                if (editModal.selectedIndex >= 0)
                                    editModal.setLayerProperty(
                                        editModal.selectedIndex, "cornerRadius", value)
                            }
                        }
                        SpinBox {
                            from: 0
                            to: 50
                            value: inspectorLayout.activeItem
                                   ? Math.round(
                                         inspectorLayout.activeItem.cornerRadius * 100) : 0
                            onValueModified: {
                                if (editModal.selectedIndex >= 0)
                                    editModal.setLayerProperty(
                                        editModal.selectedIndex,
                                        "cornerRadius", value / 100)
                            }
                        }
                        Label {
                            text: Math.round((inspectorLayout.activeItem
                                              ? inspectorLayout.activeItem.cornerRadius : 0)
                                             * 100) + "%"
                            color: "#94A3B8"
                            font.pixelSize: 10
                        }
                    }

                    RowLayout {
                        visible: inspectorLayout.activeItem !== null
                        Layout.fillWidth: true

                        Label {
                            text: "Opacity"
                            color: "#94A3B8"
                            font.pixelSize: 11
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: 0
                            to: 1
                            stepSize: 0.05
                            value: inspectorLayout.activeItem
                                   ? inspectorLayout.activeItem.elementOpacity : 1
                            onMoved: {
                                if (editModal.selectedIndex >= 0)
                                    editModal.setLayerProperty(
                                        editModal.selectedIndex,
                                        "elementOpacity", value)
                            }
                        }
                        Label {
                            text: Math.round((inspectorLayout.activeItem
                                              ? inspectorLayout.activeItem.elementOpacity : 1)
                                             * 100) + "%"
                            color: "#94A3B8"
                            font.pixelSize: 10
                        }
                    }

                    TextField {
                        visible: inspectorLayout.activeItem !== null
                                 && inspectorLayout.activeItem.kind === "text"
                        Layout.fillWidth: true
                        text: inspectorLayout.activeItem
                              ? inspectorLayout.activeItem.textContent : ""
                        placeholderText: "Overlay text"
                        color: "#000000"
                        placeholderTextColor: "#000000"
                        background: Rectangle {
                            radius: 6
                            color: "#FFFFFF"
                            border.color: "#64748B"
                        }
                        onTextEdited: {
                            if (editModal.selectedIndex >= 0) {
                                editModal.setLayerProperty(
                                    editModal.selectedIndex, "textContent", text)
                            }
                        }
                    }

                    RowLayout {
                        visible: inspectorLayout.activeItem !== null
                                 && inspectorLayout.activeItem.kind === "text"
                        Layout.fillWidth: true

                        Label {
                            text: "Font size"
                            color: "#94A3B8"
                            font.pixelSize: 11
                        }
                        SpinBox {
                            Layout.fillWidth: true
                            from: 6
                            to: 300
                            value: inspectorLayout.activeItem
                                   ? inspectorLayout.activeItem.fontSize : 22
                            editable: true
                            onValueModified: {
                                if (editModal.selectedIndex >= 0)
                                    editModal.setLayerProperty(
                                        editModal.selectedIndex, "fontSize", value)
                            }
                        }
                    }

                    RowLayout {
                        visible: inspectorLayout.activeItem !== null
                                 && inspectorLayout.activeItem.kind === "text"
                        Layout.fillWidth: true

                        CursorButton {
                            text: "Text colour"
                            onClicked: colorPicker.openFor(
                                editModal.selectedIndex,
                                "textColor",
                                inspectorLayout.activeItem.textColor)
                            background: Rectangle {
                                radius: 4
                                color: inspectorLayout.activeItem
                                       ? inspectorLayout.activeItem.textColor : "#00000000"
                                border.color: "#94A3B8"
                            }
                            palette.buttonText: "#FFFFFF"
                        }

                        CursorButton {
                            text: "Background"
                            onClicked: colorPicker.openFor(
                                editModal.selectedIndex,
                                "bgColor",
                                inspectorLayout.activeItem.bgColor)
                            background: Rectangle {
                                radius: 4
                                color: inspectorLayout.activeItem
                                       ? inspectorLayout.activeItem.bgColor : "#00000000"
                                border.color: "#94A3B8"
                            }
                            palette.buttonText: "#FFFFFF"
                        }
                    }

                    Label {
                        visible: inspectorLayout.activeItem !== null
                        text: "ANIMATION"
                        color: "#06E6D4"
                        font.pixelSize: 10
                        font.bold: true
                    }

                    TemplateComboBox {
                        id: entranceAnimationSelector
                        visible: inspectorLayout.activeItem !== null
                        Layout.fillWidth: true
                        model: ["Fade", "Slide", "Zoom", "Dissolve", "Bounce",
                                "Pulse", "Rotate", "None"]
                        currentIndex: model.indexOf(
                                          inspectorLayout.activeItem
                                          ? inspectorLayout.activeItem.entranceAnimation
                                          : "Fade")
                        onActivated: function(index) {
                            if (editModal.selectedIndex >= 0)
                                editModal.setLayerProperty(
                                    editModal.selectedIndex, "entranceAnimation",
                                    model[index])
                        }
                    }

                    TemplateComboBox {
                        id: exitAnimationSelector
                        visible: inspectorLayout.activeItem !== null
                        Layout.fillWidth: true
                        model: ["Fade", "Slide", "Zoom", "Dissolve", "Bounce",
                                "Pulse", "Rotate", "None"]
                        currentIndex: model.indexOf(
                                          inspectorLayout.activeItem
                                          ? inspectorLayout.activeItem.exitAnimation
                                          : "Fade")
                        onActivated: function(index) {
                            if (editModal.selectedIndex >= 0)
                                editModal.setLayerProperty(
                                    editModal.selectedIndex, "exitAnimation",
                                    model[index])
                        }
                    }

                    RowLayout {
                        visible: inspectorLayout.activeItem !== null
                        Layout.fillWidth: true

                        Label {
                            text: "Show at (s)"
                            color: "#94A3B8"
                            font.pixelSize: 10
                        }
                        SpinBox {
                            id: showAtInput
                            from: 0
                            to: 3599
                            value: inspectorLayout.activeItem
                                   ? Math.round(inspectorLayout.activeItem.activeAfterMs / 1000)
                                   : 0
                            onValueModified: {
                                if (editModal.selectedIndex < 0)
                                    return
                                const layer = layersModel.get(editModal.selectedIndex)
                                const previousHideAt = layer.activeDurationMs > 0
                                        ? Math.ceil((layer.activeAfterMs
                                                     + layer.activeDurationMs) / 1000)
                                        : 0
                                const nextHideAt = previousHideAt > 0
                                        && previousHideAt <= value
                                        ? Math.min(3600, value + 1)
                                        : previousHideAt
                                editModal.setLayerProperty(
                                    editModal.selectedIndex, "activeAfterMs",
                                    value * 1000)
                                editModal.setLayerProperty(
                                    editModal.selectedIndex, "activeDurationMs",
                                    nextHideAt > 0
                                    ? (nextHideAt - value) * 1000 : 0)
                            }
                        }
                    }

                    RowLayout {
                        visible: inspectorLayout.activeItem !== null
                        Layout.fillWidth: true

                        Label {
                            text: "Hide at (s)"
                            color: "#94A3B8"
                            font.pixelSize: 10
                        }
                        SpinBox {
                            id: hideAtInput
                            from: 0
                            to: 3600
                            Layout.fillWidth: true
                            value: inspectorLayout.activeItem
                                   && inspectorLayout.activeItem.activeDurationMs > 0
                                   ? Math.min(
                                         3600,
                                         Math.ceil((inspectorLayout.activeItem.activeAfterMs
                                                    + inspectorLayout.activeItem.activeDurationMs)
                                                   / 1000))
                                   : 0
                            onValueModified: {
                                if (editModal.selectedIndex < 0)
                                    return
                                const layer = layersModel.get(editModal.selectedIndex)
                                const showAt = Math.round(layer.activeAfterMs / 1000)
                                const nextHideAt = value > 0 && value <= showAt
                                        ? Math.min(3600, showAt + 1) : value
                                editModal.setLayerProperty(
                                    editModal.selectedIndex, "activeDurationMs",
                                    nextHideAt > 0
                                    ? (nextHideAt - showAt) * 1000 : 0)
                            }
                        }
                    }

                    Label {
                        visible: inspectorLayout.activeItem !== null
                        Layout.fillWidth: true
                        text: "Times are seconds after adding the template to Preview; the same schedule carries to Live. Set Hide at to 0 to keep showing. Group elements to schedule them together."
                        color: "#94A3B8"
                        font.pixelSize: 9
                        wrapMode: Text.WordWrap
                    }

                    CheckBox {
                        visible: inspectorLayout.activeItem !== null
                        text: "Repeat animation"
                        checked: inspectorLayout.activeItem
                                 ? inspectorLayout.activeItem.animationRepeat : false
                        onClicked: {
                            if (editModal.selectedIndex >= 0)
                                editModal.setLayerProperty(
                                    editModal.selectedIndex, "animationRepeat", checked)
                        }
                    }

                    RowLayout {
                        visible: inspectorLayout.activeItem !== null
                        Layout.fillWidth: true
                        Label {
                            Layout.fillWidth: true
                            text: "Duration (ms)"
                            color: "#94A3B8"
                            font.pixelSize: 11
                        }
                        SpinBox {
                            id: animationDurationInput
                            from: 150
                            to: 2000
                            stepSize: 50
                            value: inspectorLayout.activeItem
                                   ? inspectorLayout.activeItem.animationDurationMs : 550
                            editable: true
                            onValueModified: {
                                if (editModal.selectedIndex >= 0)
                                    editModal.setLayerProperty(
                                        editModal.selectedIndex, "animationDurationMs",
                                        value)
                            }
                        }
                    }

                    Item {
                        Layout.preferredHeight: 8
                    }
                    }
                }
            }
        }
    }

    footer: RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Label {
            Layout.preferredWidth: 250
            visible: editModal.saveErrorMessage.length > 0
            text: editModal.saveErrorMessage
            color: "#FCA5A5"
            font.pixelSize: 10
            wrapMode: Text.WordWrap
        }

        Item {
            Layout.fillWidth: true
        }

        CursorButton {
            id: cancelButton
            text: "Cancel"
            implicitHeight: 30
            onClicked: editModal.reject()
            contentItem: Label {
                text: cancelButton.text
                color: "#FFFFFF"
                font.pixelSize: 10
                font.bold: true
            }
            background: Rectangle {
                radius: 6
                color: "#172437"
                border.color: "#34475F"
            }
            leftPadding: 10
            rightPadding: 10
        }

        CursorButton {
            id: saveButton
            text: "Save Template"
            implicitHeight: 30
            onClicked: {
                editModal.saveSucceeded = false
                editModal.saveErrorMessage = ""
                editModal.saveRequested(editModal.templateName,
                                        editModal.layersSnapshot(),
                                        editModal.metadataSnapshot())
                if (editModal.saveSucceeded)
                    editModal.accept()
            }
            contentItem: Label {
                text: saveButton.text
                color: "#FFFFFF"
                font.pixelSize: 10
                font.bold: true
            }
            background: Rectangle {
                radius: 6
                color: "#0B5B56"
            }
            leftPadding: 10
            rightPadding: 10
        }
    }
}
