import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "../"

Dialog {
    id: root

    property var graphics: null
    property var sceneManager: null
    property var workspace: null
    property real hostWidth: 1100
    property real hostHeight: 700
    property string statusMessage: ""
    property string previewLayerId: ""
    property var originalLayer: ({})
    property var savedTextEntries: []
    property bool suppressTextChange: false
    property string alignment: "Center"
    property color textColor: "#FFFFFFFF"
    property color textBackgroundColor: "#00000000"
    property bool boldText: true
    property bool italicText: false
    property bool underlineText: false

    signal textSentToPreview(string layerId)

    title: "Text Editor"
    modal: true
    standardButtons: Dialog.NoButton
    width: Math.min(1040, hostWidth - 36)
    height: Math.min(650, hostHeight - 32)
    anchors.centerIn: Overlay.overlay
    padding: 8

    readonly property var savedTextNames: root.savedTextEntries.map(function(entry) {
        return entry.name.substring(6)
    })

    function refreshSavedTexts() {
        if (!root.graphics)
            return
        const all = root.graphics.savedTemplates()
        root.savedTextEntries = all.filter(function(entry) {
            return entry.name.indexOf("Text: ") === 0
        })
    }

    function setField(property, value) {
        return root.graphics
                && root.graphics.setLayerProperty(root.previewLayerId, property, value)
    }

    function createPreviewLayer() {
        if (!root.graphics)
            return false
        const layer = root.graphics.addLayer("text")
        if (!layer || !layer.layerId) {
            root.statusMessage = root.graphics.errorMessage || "Could not add text to Preview."
            return false
        }
        root.previewLayerId = layer.layerId
        root.originalLayer = ({})
        return true
    }

    function stageDraft() {
        if (root.suppressTextChange || textArea.text.trim().length === 0)
            return false
        if (root.workspace
                && !root.workspace.preparePresentationOverlay(root.previewLayerId)) {
            root.statusMessage = root.workspace.previewMessage
            return false
        }
        if (!root.previewLayerId.length && !root.createPreviewLayer())
            return false

        const updates = [
            ["layerName", textNameField.text.trim() || "Text overlay"],
            ["content", textArea.text.trim()],
            ["subtitle", ""],
            ["x", 0.1],
            ["y", 0.2],
            ["width", 0.8],
            ["height", 0.6],
            ["fontFamily", fontFamilySelector.currentText],
            ["fontSize", fontSizeInput.value],
            ["fontWeight", root.boldText ? 75 : 50],
            ["fontItalic", root.italicText],
            ["underline", root.underlineText],
            ["lineSpacing", lineSpacingSlider.value],
            ["textColor", root.textColor.toString()],
            ["backgroundColor", root.textBackgroundColor.toString()],
            ["alignment", root.alignment]
        ]
        for (let i = 0; i < updates.length; ++i) {
            if (!root.setField(updates[i][0], updates[i][1])) {
                root.statusMessage = root.graphics.errorMessage
                        || "Could not update the text preview."
                return false
            }
        }
        if (root.sceneManager
                && !root.sceneManager.setPreviewCompositionMode("Camera with graphics")) {
            root.statusMessage = "Could not set Preview to show the text overlay."
            return false
        }
        root.statusMessage = "Text is staged in Preview. It is not Live until you update Live."
        return true
    }

    function commitPreview() {
        if (textArea.text.trim().length === 0) {
            root.statusMessage = "Enter text before sending it to Preview."
            return false
        }
        if (!root.stageDraft())
            return false
        root.textSentToPreview(root.previewLayerId)
        return true
    }

    function restoreOriginal() {
        if (!root.graphics || !root.previewLayerId.length)
            return
        if (root.originalLayer.layerId) {
            const props = [
                "layerName", "content", "subtitle", "x", "y", "width", "height",
                "fontFamily", "fontSize", "fontWeight", "fontItalic", "underline",
                "lineSpacing", "textColor", "backgroundColor", "alignment"
            ]
            for (let i = 0; i < props.length; ++i) {
                if (root.originalLayer[props[i]] !== undefined)
                    root.graphics.setLayerProperty(root.previewLayerId, props[i],
                                                    root.originalLayer[props[i]])
            }
        } else if (!root.graphics.removeLayer(root.previewLayerId)) {
            root.statusMessage = root.graphics.errorMessage
                    || "Could not remove the uncommitted text from Preview."
        }
        root.previewLayerId = ""
        root.originalLayer = ({})
    }

    function resetDraft() {
        stageTimer.stop()
        let resetError = ""
        if (root.previewLayerId.length && !root.originalLayer.layerId) {
            if (!root.graphics.removeLayer(root.previewLayerId))
                resetError = root.graphics.errorMessage || "Could not reset the text preview."
            root.previewLayerId = ""
        }
        root.suppressTextChange = true
        textArea.text = ""
        textNameField.text = ""
        fontFamilySelector.currentIndex = 0
        fontSizeInput.value = 72
        root.boldText = true
        root.italicText = false
        root.underlineText = false
        root.textColor = "#FFFFFFFF"
        root.textBackgroundColor = "#00000000"
        root.alignment = "Center"
        lineSpacingSlider.value = 1.4
        savedTextSelector.currentIndex = -1
        root.suppressTextChange = false
        root.statusMessage = resetError
        if (root.previewLayerId.length)
            stageTimer.restart()
    }

    function loadSavedText(index) {
        if (index < 0 || index >= root.savedTextEntries.length)
            return
        const layer = root.savedTextEntries[index].layer
        root.suppressTextChange = true
        textNameField.text = root.savedTextEntries[index].name.substring(6)
        textArea.text = layer.content || ""
        const fonts = fontFamilySelector.model
        const fontIndex = fonts.indexOf(layer.fontFamily)
        fontFamilySelector.currentIndex = fontIndex >= 0 ? fontIndex : 0
        fontSizeInput.value = Number(layer.fontSize) || 72
        root.boldText = Number(layer.fontWeight) >= 75
        root.italicText = Boolean(layer.fontItalic)
        root.underlineText = Boolean(layer.underline)
        root.textColor = layer.textColor || "#FFFFFFFF"
        root.textBackgroundColor = layer.backgroundColor || "#00000000"
        root.alignment = layer.alignment || "Center"
        lineSpacingSlider.value = Number(layer.lineSpacing) || 1.4
        root.suppressTextChange = false
        stageTimer.restart()
    }

    function saveText() {
        const name = textNameField.text.trim()
        if (!name.length || name.length > 70) {
            root.statusMessage = "Enter a text name (up to 70 characters) before saving."
            return
        }
        if (textArea.text.trim().length === 0) {
            root.statusMessage = "Enter text before saving."
            return
        }
        if (!root.stageDraft())
            return
        const templateName = "Text: " + name
        if (!root.graphics.saveTemplate(templateName, root.previewLayerId)) {
            root.statusMessage = root.graphics.errorMessage || "Could not save this text."
            return
        }
        root.refreshSavedTexts()
        root.statusMessage = "Text saved."
    }

    function deleteSavedText() {
        const index = savedTextSelector.currentIndex
        if (index < 0 || index >= root.savedTextEntries.length) {
            root.statusMessage = "Select a saved text to delete."
            return
        }
        deleteTextConfirmation.open()
    }

    function confirmDeleteSavedText() {
        const index = savedTextSelector.currentIndex
        if (index < 0 || index >= root.savedTextEntries.length)
            return
        const selected = root.savedTextEntries[index]
        const all = root.graphics.savedTemplates()
        const remaining = all.filter(function(entry) {
            return entry.name !== selected.name
        })
        if (!root.graphics.restoreSavedTemplates(remaining)) {
            root.statusMessage = root.graphics.errorMessage || "Could not delete this text."
            return
        }
        root.refreshSavedTexts()
        savedTextSelector.currentIndex = -1
        root.statusMessage = "Saved text deleted."
    }

    onOpened: {
        root.refreshSavedTexts()
        root.originalLayer = ({})
        root.previewLayerId = ""
        root.resetDraft()
    }

    onRejected: root.restoreOriginal()

    background: Rectangle {
        radius: 11
        color: "#031124"
        border.width: 2
        border.color: "#087BFF"
        Rectangle {
            anchors.fill: parent
            anchors.margins: 4
            radius: 8
            color: "transparent"
            border.width: 1
            border.color: "#163C72"
        }
    }

    header: Rectangle {
        implicitHeight: 52
        radius: 7
        color: "#06172F"
        border.color: "#0D6EE4"
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: 7
                color: "#0B3470"
                border.width: 1
                border.color: "#1685FF"
                Text {
                    anchors.centerIn: parent
                    text: "T"
                    color: "#53B7FF"
                    font.pixelSize: 28
                    font.weight: Font.Bold
                }
            }
            ColumnLayout {
                spacing: 0
                Label {
                    text: "Text Editor"
                    color: "#F4F7FA"
                    font.pixelSize: 17
                    font.weight: Font.Bold
                }
                Label {
                    text: "Enter your text and choose formatting options"
                    color: "#AFC2D8"
                    font.pixelSize: 10
                }
            }
            Item { Layout.fillWidth: true }
            CursorButton {
                text: "X"
                implicitWidth: 32
                implicitHeight: 30
                onClicked: root.reject()
            }
        }
    }

    ListModel {
        id: alignmentModel
        ListElement { label: "Left"; glyph: "L" }
        ListElement { label: "Center"; glyph: "C" }
        ListElement { label: "Right"; glyph: "R" }
        ListElement { label: "Justify"; glyph: "J" }
    }

    Timer {
        id: stageTimer
        interval: 180
        repeat: false
        onTriggered: root.stageDraft()
    }

    Connections {
        target: root.graphics
        function onTemplatesChanged() { root.refreshSavedTexts() }
    }

    ColorDialog {
        id: textColorDialog
        title: "Text colour"
        selectedColor: root.textColor
        options: ColorDialog.ShowAlphaChannel
        onAccepted: {
            root.textColor = selectedColor
            stageTimer.restart()
        }
    }

    Dialog {
        id: deleteTextConfirmation
        title: "Delete saved text"
        modal: true
        standardButtons: Dialog.NoButton
        width: Math.min(350, root.hostWidth - 40)
        anchors.centerIn: Overlay.overlay
        background: Rectangle {
            radius: 8
            color: "#081A30"
            border.color: "#147CEF"
        }
        contentItem: ColumnLayout {
            spacing: 10
            Label {
                Layout.fillWidth: true
                text: "Delete the selected saved text? This cannot be undone."
                wrapMode: Text.WordWrap
                color: "#DCE7F4"
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                CursorButton {
                    text: "Cancel"
                    onClicked: deleteTextConfirmation.close()
                }
                CursorButton {
                    text: "Delete"
                    highlighted: true
                    onClicked: {
                        root.confirmDeleteSavedText()
                        deleteTextConfirmation.close()
                    }
                }
            }
        }
    }

    ColorDialog {
        id: textBackgroundDialog
        title: "Text background"
        selectedColor: root.textBackgroundColor
        options: ColorDialog.ShowAlphaChannel
        onAccepted: {
            root.textBackgroundColor = selectedColor
            stageTimer.restart()
        }
    }

    contentItem: ColumnLayout {
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            spacing: 5

            Rectangle {
                Layout.fillWidth: true
                Layout.minimumWidth: 110
                Layout.preferredWidth: 1.2
                Layout.fillHeight: true
                radius: 6
                color: "#07182D"
                border.color: "#183A60"
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 5
                    spacing: 3
                    Label { text: "Font Family"; color: "#D6E4F3"; font.pixelSize: 9 }
                    CursorComboBox {
                        id: fontFamilySelector
                        Layout.fillWidth: true
                        implicitHeight: 27
                        model: ["Montserrat", "Arial", "Segoe UI", "Roboto", "Open Sans"]
                        onActivated: stageTimer.restart()
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 88
                Layout.fillHeight: true
                radius: 6
                color: "#07182D"
                border.color: "#183A60"
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 5
                    spacing: 3
                    Label { text: "Font Size"; color: "#D6E4F3"; font.pixelSize: 9 }
                    SpinBox {
                        id: fontSizeInput
                        Layout.fillWidth: true
                        from: 12
                        to: 150
                        value: 72
                        editable: true
                        onValueChanged: stageTimer.restart()
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 112
                Layout.fillHeight: true
                radius: 6
                color: "#07182D"
                border.color: "#183A60"
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 5
                    spacing: 3
                    Label { text: "Font Style"; color: "#D6E4F3"; font.pixelSize: 9 }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Repeater {
                            model: ["B", "I", "U"]
                            delegate: CursorButton {
                                required property int index
                                text: modelData
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                implicitHeight: 26
                                checkable: true
                                checked: index === 0 ? root.boldText
                                         : index === 1 ? root.italicText
                                                       : root.underlineText
                                font.bold: index === 0
                                font.italic: index === 1
                                onClicked: {
                                    if (index === 0)
                                        root.boldText = checked
                                    else if (index === 1)
                                        root.italicText = checked
                                    else
                                        root.underlineText = checked
                                    stageTimer.restart()
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 118
                Layout.fillHeight: true
                radius: 6
                color: "#07182D"
                border.color: "#183A60"
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 5
                    spacing: 3
                    Label { text: "Text Colour"; color: "#D6E4F3"; font.pixelSize: 9 }
                    CursorButton {
                        Layout.fillWidth: true
                        implicitHeight: 27
                        text: "Choose"
                        onClicked: textColorDialog.open()
                        background: Rectangle {
                            radius: 4
                            color: "#0D1D30"
                            border.color: "#315170"
                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 6
                                width: 20
                                height: 17
                                radius: 2
                                color: root.textColor
                                border.color: "#B7C6D8"
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 122
                Layout.fillHeight: true
                radius: 6
                color: "#07182D"
                border.color: "#183A60"
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 5
                    spacing: 3
                    Label { text: "Background"; color: "#D6E4F3"; font.pixelSize: 9 }
                    CursorButton {
                        Layout.fillWidth: true
                        implicitHeight: 27
                        text: "Choose"
                        onClicked: textBackgroundDialog.open()
                        background: Rectangle {
                            radius: 4
                            color: "#0D1D30"
                            border.color: "#315170"
                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 6
                                width: 20
                                height: 17
                                radius: 2
                                color: root.textBackgroundColor
                                border.color: "#B7C6D8"
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.minimumWidth: 130
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                radius: 6
                color: "#07182D"
                border.color: "#183A60"
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 5
                    spacing: 3
                    Label { text: "Alignment"; color: "#D6E4F3"; font.pixelSize: 9 }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Repeater {
                            model: alignmentModel
                            delegate: CursorButton {
                                required property string label
                                required property string glyph
                                text: glyph
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                implicitHeight: 27
                                checkable: true
                                checked: root.alignment === label
                                onClicked: {
                                    root.alignment = label
                                    stageTimer.restart()
                                }
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 300
                radius: 6
                color: "#07172B"
                border.color: "#15375F"
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 7
                    spacing: 5

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 27
                        radius: 4
                        color: "#0759C4"
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Text Content"
                            color: "white"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: textArea.text.length + " / 1000"
                            color: "#C7D9EF"
                            font.pixelSize: 9
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        TextField {
                            id: textNameField
                            Layout.preferredWidth: 118
                            implicitHeight: 28
                            placeholderText: "Text name"
                            color: "#D4DFEA"
                            placeholderTextColor: "#7A8BA0"
                            background: Rectangle {
                                radius: 4
                                color: "#0D1D30"
                                border.color: textNameField.activeFocus ? "#1685FF" : "#27466A"
                            }
                        }
                        CursorComboBox {
                            id: savedTextSelector
                            Layout.fillWidth: true
                            Layout.minimumWidth: 80
                            implicitHeight: 28
                            model: root.savedTextNames
                            onActivated: root.loadSavedText(currentIndex)
                        }
                        CursorButton {
                            text: "Load"
                            implicitWidth: 42
                            implicitHeight: 28
                            enabled: savedTextSelector.currentIndex >= 0
                            onClicked: root.loadSavedText(savedTextSelector.currentIndex)
                        }
                        CursorButton {
                            text: "Save"
                            implicitWidth: 42
                            implicitHeight: 28
                            onClicked: root.saveText()
                        }
                        CursorButton {
                            text: "Del"
                            implicitWidth: 36
                            implicitHeight: 28
                            enabled: savedTextSelector.currentIndex >= 0
                            onClicked: root.deleteSavedText()
                        }
                    }

                    TextArea {
                        id: textArea
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        placeholderText: "Enter your text..."
                        wrapMode: TextEdit.WordWrap
                        color: "#E8F0FA"
                        selectedTextColor: "white"
                        selectionColor: "#176DE0"
                        font.family: fontFamilySelector.currentText
                        font.pixelSize: 16
                        background: Rectangle {
                            radius: 5
                            color: "#06142A"
                            border.width: 1
                            border.color: textArea.activeFocus ? "#159BFF" : "#0B79D7"
                        }
                        onTextChanged: {
                            if (text.length > 1000) {
                                text = text.substring(0, 1000)
                                cursorPosition = Math.min(cursorPosition, 1000)
                            }
                            if (!root.suppressTextChange)
                                stageTimer.restart()
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5
                        Label {
                            text: "Text Alignment (Preview)"
                            color: "#D6E4F3"
                            font.pixelSize: 9
                            Layout.fillWidth: true
                        }
                        Label {
                            text: "Line Spacing"
                            color: "#D6E4F3"
                            font.pixelSize: 9
                        }
                        Slider {
                            id: lineSpacingSlider
                            Layout.preferredWidth: 105
                            from: 0.8
                            to: 2.0
                            value: 1.4
                            stepSize: 0.1
                            onMoved: stageTimer.restart()
                        }
                        Label {
                            text: lineSpacingSlider.value.toFixed(1)
                            color: "#E8F0FA"
                            font.pixelSize: 10
                            Layout.preferredWidth: 24
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Repeater {
                            model: alignmentModel
                            delegate: CursorButton {
                                required property string label
                                required property string glyph
                                text: glyph
                                Layout.preferredWidth: 34
                                implicitHeight: 26
                                checkable: true
                                checked: root.alignment === label
                                onClicked: {
                                    root.alignment = label
                                    stageTimer.restart()
                                }
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 300
                radius: 6
                color: "#07172B"
                border.color: "#15375F"
                clip: true
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 7
                    spacing: 5

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 27
                        radius: 4
                        color: "#0759C4"
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Preview"
                            color: "white"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 5
                        color: "#020810"
                        border.color: "#0D7FEA"
                        clip: true
                        CompositionView {
                            anchors.fill: parent
                            composition: appController.programComposition
                            graphics: root.graphics
                            sceneManager: root.sceneManager
                            backgroundPlayback: appController.backgroundPlayback
                            bus: "preview"
                            fillMode: "Fit"
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            spacing: 8

            CursorButton {
                text: "Reset"
                implicitWidth: 82
                implicitHeight: 31
                onClicked: root.resetDraft()
            }
            Label {
                Layout.fillWidth: true
                text: root.statusMessage
                color: root.statusMessage.indexOf("Could not") >= 0
                       || root.statusMessage.indexOf("Enter") === 0
                       ? "#F0A0A8" : "#64D5FF"
                font.pixelSize: 9
                elide: Text.ElideRight
            }
            CursorButton {
                text: "OK"
                highlighted: true
                implicitWidth: 82
                implicitHeight: 31
                onClicked: {
                    if (root.commitPreview())
                        root.close()
                }
            }
            CursorButton {
                text: "Cancel"
                implicitWidth: 82
                implicitHeight: 31
                onClicked: root.reject()
            }
        }
    }
}
