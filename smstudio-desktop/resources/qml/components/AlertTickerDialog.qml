import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

Dialog {
    id: root

    property var worship: null
    property var sceneManager: null
    property real hostWidth: 1100
    property real hostHeight: 700
    property string colorTarget: ""
    property string statusMessage: ""
    property string selectedTickerPresetId: ""
    property bool suppressSettingsUpdates: false
    property bool customFontWeightSet: false
    readonly property var availableFontFamilies: {
        const families = Qt.fontFamilies()
        return families.indexOf("Arial") >= 0
                ? families : ["Arial"].concat(families)
    }

    function tickerOptions() {
        const emergency = emergencyTicker.checked
        return {
            "text": tickerMessage.text.trim(),
            "direction": tickerDirection.currentText,
            "speed": tickerSpeed.value,
            "fontFamily": tickerFontFamily.currentText,
            "fontSize": tickerSize.value,
            "fontWeight": root.customFontWeightSet || !emergency
                           ? tickerFontWeight.currentText : "Bold",
            "textColor": tickerTextColor.text,
            "textOpacity": tickerTextOpacity.value,
            "textAlignment": tickerTextAlignment.currentText,
            "textTransform": tickerTextTransform.currentText,
            "textDecoration": tickerTextDecoration.currentText,
            "lineHeight": tickerLineHeight.value,
            "letterSpacing": tickerLetterSpacing.value,
            "verticalAlignment": tickerVerticalAlignment.currentText,
            "textWrapping": tickerTextWrapping.checked,
            "textOverflow": tickerTextOverflow.currentText,
            "textDirection": tickerTextDirection.currentText,
            "backgroundColor": emergency ? "#FFD9363E" : tickerBackgroundColor.text,
            "transparent": !emergency && tickerTransparent.checked,
            "emergency": emergency,
            "x": tickerX.value,
            "width": tickerWidth.value,
            "y": tickerY.value,
            "entranceAnimation": tickerEntrance.currentText,
            "exitAnimation": tickerExit.currentText,
            "animationDurationMs": 350
        }
    }

    function settingsChanged() {
        if (root.suppressSettingsUpdates)
            return
        root.scheduleDraftSave()
    }

    function restoreLastTicker() {
        root.selectedTickerPresetId = ""
        tickerPresetName.text = ""
        tickerPresetSelector.currentIndex = -1
        const draft = root.worship ? root.worship.lastTickerDraft : ({})
        if (!draft || !draft.text)
            return
        applyTickerOptions(draft)
    }

    function applyTickerOptions(options) {
        root.suppressSettingsUpdates = true
        tickerMessage.text = options.text || ""
        tickerDirection.currentIndex = Math.max(0,
            tickerDirection.find(options.direction || "Left"))
        tickerSpeed.value = options.speed || 100
        emergencyTicker.checked = options.emergency === true
        root.customFontWeightSet = options.fontWeight !== undefined
        const fontWeight = options.fontWeight
                || (emergencyTicker.checked ? "Bold" : "Semibold")
        const family = options.fontFamily || "Arial"
        const familyIndex = tickerFontFamily.find(family)
        if (familyIndex >= 0) {
            tickerFontFamily.currentIndex = familyIndex
        } else {
            tickerFontFamily.model = [family].concat(root.availableFontFamilies)
            tickerFontFamily.currentIndex = 0
        }
        tickerSize.value = options.fontSize === undefined ? 50 : options.fontSize
        tickerFontWeight.currentIndex = Math.max(0,
            tickerFontWeight.find(fontWeight))
        tickerTextColor.text = options.textColor || "#FFFFFFFF"
        tickerTextOpacity.value = options.textOpacity === undefined
                ? 100 : options.textOpacity
        tickerTextAlignment.currentIndex = Math.max(0,
            tickerTextAlignment.find(options.textAlignment || "Left"))
        tickerTextTransform.currentIndex = Math.max(0,
            tickerTextTransform.find(options.textTransform || "None"))
        tickerTextDecoration.currentIndex = Math.max(0,
            tickerTextDecoration.find(options.textDecoration || "None"))
        tickerLineHeight.value = options.lineHeight === undefined
                ? 1 : options.lineHeight
        tickerLetterSpacing.value = options.letterSpacing === undefined
                ? 0 : options.letterSpacing
        tickerVerticalAlignment.currentIndex = Math.max(0,
            tickerVerticalAlignment.find(options.verticalAlignment || "Center"))
        tickerTextWrapping.checked = options.textWrapping === true
        tickerTextOverflow.currentIndex = Math.max(0,
            tickerTextOverflow.find(options.textOverflow || "Clip"))
        tickerTextDirection.currentIndex = Math.max(0,
            tickerTextDirection.find(options.textDirection || "Left-to-Right"))
        tickerBackgroundColor.text = options.backgroundColor || "#B3000000"
        tickerTransparent.checked = options.transparent === true
        tickerX.value = options.x || 0
        tickerWidth.value = options.width || 1
        tickerY.value = options.y === undefined ? 0.88 : options.y
        tickerEntrance.currentIndex = Math.max(0,
            tickerEntrance.find(options.entranceAnimation || "Fade"))
        tickerExit.currentIndex = Math.max(0,
            tickerExit.find(options.exitAnimation || "Fade"))
        root.suppressSettingsUpdates = false
        root.settingsChanged()
    }

    function loadTickerPreset(index) {
        const presets = root.worship ? root.worship.tickerPresets : []
        if (index < 0 || index >= presets.length)
            return
        const preset = presets[index]
        root.selectedTickerPresetId = preset.id
        tickerPresetName.text = preset.name
        applyTickerOptions(preset.options || ({}))
    }

    function saveTickerPreset() {
        if (!root.worship) {
            statusMessage = "Alert library is unavailable."
            return
        }
        const presetId = root.worship.saveTickerPreset(
            root.selectedTickerPresetId, tickerPresetName.text, tickerOptions())
        if (!presetId) {
            statusMessage = root.worship.statusMessage
            return
        }
        root.selectedTickerPresetId = presetId
        for (let i = 0; i < root.worship.tickerPresets.length; ++i) {
            if (root.worship.tickerPresets[i].id === presetId) {
                tickerPresetSelector.currentIndex = i
                break
            }
        }
        statusMessage = "Alert saved for reuse."
    }

    function saveDraft() {
        if (root.worship && tickerMessage.text.trim().length > 0
                && !root.worship.saveTickerDraft(tickerOptions())) {
            statusMessage = root.worship.statusMessage
        }
    }

    function scheduleDraftSave() {
        if (tickerMessage.text.trim().length > 0)
            draftSaveTimer.restart()
    }

    function sendToPreview() {
        if (!root.sceneManager) {
            statusMessage = "Preview scene is unavailable."
            return
        }
        const options = tickerOptions()
        if (!root.sceneManager.setPreviewTickerOverlay(options)) {
            statusMessage = root.worship ? root.worship.statusMessage
                                         : "Ticker could not be sent to Preview."
            return
        }
        if (root.worship && !root.worship.saveTickerDraft(options)) {
            statusMessage = root.worship.statusMessage
            return
        }
        statusMessage = "Ticker sent to Preview. Use UPDATE LIVE when ready."
        root.close()
    }

    title: "ALERT TICKER"
    modal: true
    standardButtons: Dialog.NoButton
    width: Math.min(960, hostWidth - 24)
    height: Math.min(600, hostHeight - 24)
    anchors.centerIn: Overlay.overlay
    padding: 12
    onOpened: restoreLastTicker()
    onAboutToHide: saveDraft()

    Timer {
        id: draftSaveTimer
        interval: 450
        repeat: false
        onTriggered: root.saveDraft()
    }

    readonly property bool previewTickerPaused: {
        if (!root.sceneManager)
            return false
        const ticker = root.sceneManager.previewScene.tickerOverlay || ({})
        return ticker.paused === true
    }

    background: Rectangle {
        radius: 11
        color: "#071426"
        border.width: 1
        border.color: "#2363A5"
    }

    header: Rectangle {
        implicitHeight: 48
        color: "#09172B"
        border.color: "#147CEF"
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 10
            Label {
                text: "🔊"
                font.pixelSize: 23
            }
            Label {
                text: root.title
                color: "#F2F6FB"
                font.pixelSize: 18
                font.weight: Font.Bold
                Layout.fillWidth: true
            }
            CursorButton {
                text: "✕"
                implicitWidth: 34
                implicitHeight: 32
                onClicked: root.close()
            }
        }
    }

    ColorDialog {
        id: colorDialog
        title: "Choose ticker colour"
        onAccepted: {
            if (root.colorTarget === "text")
                tickerTextColor.text = selectedColor.toString()
            else
                tickerBackgroundColor.text = selectedColor.toString()
        }
    }

    contentItem: ScrollView {
        id: tickerSettingsScroll
        clip: true
        contentWidth: availableWidth
        ScrollBar.vertical.policy: ScrollBar.AsNeeded

        ColumnLayout {
        width: tickerSettingsScroll.availableWidth
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            AlertTickerComboBox {
                id: tickerPresetSelector
                Layout.fillWidth: true
                Layout.preferredWidth: 250
                implicitHeight: 34
                textRole: "name"
                model: root.worship ? root.worship.tickerPresets : []
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onActivated: function(index) { root.loadTickerPreset(index) }
            }
            TextField {
                id: tickerPresetName
                Layout.fillWidth: true
                Layout.preferredWidth: 220
                implicitHeight: 34
                placeholderText: "Alert name for reuse"
                color: "#B8C2CE"
                background: Rectangle {
                    radius: 5
                    color: "#111A27"
                    border.color: "#435267"
                }
            }
            CursorButton {
                text: "Save Alert"
                implicitWidth: 100
                implicitHeight: 34
                enabled: root.worship && tickerMessage.text.trim().length > 0
                onClicked: root.saveTickerPreset()
            }
            CursorButton {
                text: "New Alert"
                implicitWidth: 95
                implicitHeight: 34
                onClicked: {
                    root.selectedTickerPresetId = ""
                    tickerPresetName.text = ""
                    tickerPresetSelector.currentIndex = -1
                    root.statusMessage = ""
                }
            }
        }

        TextField {
            id: tickerMessage
            Layout.fillWidth: true
            implicitHeight: 36
            placeholderText: "Custom alert or announcement text..."
            font.pixelSize: 14
            color: "#B8C2CE"
            maximumLength: 500
            onTextChanged: root.settingsChanged()
            background: Rectangle {
                radius: 6
                color: "#111A27"
                border.color: tickerMessage.activeFocus ? "#1685FF" : "#435267"
            }
            placeholderTextColor: "#7D8998"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            Label { text: "Direction:"; color: "#D5DEE8"; font.pixelSize: 11 }
            AlertTickerComboBox {
                id: tickerDirection
                Layout.preferredWidth: 108
                implicitHeight: 38
                model: ["Left", "Right"]
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onCurrentTextChanged: root.settingsChanged()
            }
            Label { text: "Speed:"; color: "#D5DEE8"; font.pixelSize: 11 }
            SpinBox {
                id: tickerSpeed
                from: 20
                to: 1200
                value: 100
                stepSize: 10
                implicitHeight: 38
                onValueChanged: root.settingsChanged()
            }
            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            TextField {
                id: tickerBackgroundColor
                text: "#B3000000"
                Layout.fillWidth: true
                implicitHeight: 34
                placeholderText: "Background colour"
                color: "#B8C2CE"
                onTextChanged: root.settingsChanged()
                background: Rectangle {
                    radius: 5
                    color: "#111A27"
                    border.color: "#435267"
                }
            }
            CursorButton {
                text: "▧  Background..."
                implicitWidth: 154
                implicitHeight: 34
                onClicked: {
                    root.colorTarget = "background"
                    colorDialog.selectedColor = tickerBackgroundColor.text
                    colorDialog.open()
                }
            }
        }

        Label {
            text: "VISIBLE TEXT / TYPOGRAPHY"
            color: "#55A9FF"
            font.pixelSize: 11
            font.weight: Font.Bold
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            Label { text: "Font family"; color: "#D5DEE8"; font.pixelSize: 10 }
            AlertTickerComboBox {
                id: tickerFontFamily
                Layout.fillWidth: true
                Layout.preferredWidth: 225
                implicitHeight: 34
                model: root.availableFontFamilies
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onCurrentTextChanged: root.settingsChanged()
            }
            Label { text: "Size"; color: "#D5DEE8"; font.pixelSize: 10 }
            SpinBox {
                id: tickerSize
                from: 14
                to: 96
                value: 50
                implicitHeight: 34
                onValueChanged: root.settingsChanged()
            }
            Label { text: "Weight"; color: "#D5DEE8"; font.pixelSize: 10 }
            AlertTickerComboBox {
                id: tickerFontWeight
                Layout.preferredWidth: 115
                implicitHeight: 34
                model: ["Light", "Regular", "Medium", "Semibold", "Bold"]
                currentIndex: 3
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onActivated: {
                    root.customFontWeightSet = true
                    root.settingsChanged()
                }
            }
            Label { text: "Align"; color: "#D5DEE8"; font.pixelSize: 10 }
            AlertTickerComboBox {
                id: tickerTextAlignment
                Layout.preferredWidth: 100
                implicitHeight: 34
                model: ["Left", "Center", "Right"]
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onCurrentTextChanged: root.settingsChanged()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            TextField {
                id: tickerTextColor
                text: "#FFFFFFFF"
                Layout.fillWidth: true
                Layout.preferredWidth: 170
                implicitHeight: 34
                placeholderText: "Text colour"
                color: "#B8C2CE"
                onTextChanged: root.settingsChanged()
                background: Rectangle {
                    radius: 5
                    color: "#111A27"
                    border.color: "#435267"
                }
            }
            CursorButton {
                text: "A  Text colour"
                implicitWidth: 126
                implicitHeight: 34
                onClicked: {
                    root.colorTarget = "text"
                    colorDialog.selectedColor = tickerTextColor.text
                    colorDialog.open()
                }
            }
            Label { text: "Opacity"; color: "#D5DEE8"; font.pixelSize: 10 }
            Slider {
                id: tickerTextOpacity
                Layout.fillWidth: true
                from: 0
                to: 100
                stepSize: 1
                value: 100
                onValueChanged: root.settingsChanged()
            }
            Label {
                text: Math.round(tickerTextOpacity.value) + "%"
                color: "#D5DEE8"
                font.pixelSize: 10
                Layout.preferredWidth: 35
            }
            AlertTickerComboBox {
                id: tickerTextTransform
                Layout.preferredWidth: 125
                implicitHeight: 34
                model: ["None", "Uppercase", "Lowercase", "Capitalize"]
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onCurrentTextChanged: root.settingsChanged()
            }
            AlertTickerComboBox {
                id: tickerTextDecoration
                Layout.preferredWidth: 130
                implicitHeight: 34
                model: ["None", "Underline", "Strikethrough"]
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onCurrentTextChanged: root.settingsChanged()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            Label { text: "Line height"; color: "#D5DEE8"; font.pixelSize: 10 }
            Slider {
                id: tickerLineHeight
                Layout.fillWidth: true
                from: 0.5
                to: 3
                stepSize: 0.1
                value: 1
                onValueChanged: root.settingsChanged()
            }
            Label {
                text: tickerLineHeight.value.toFixed(1)
                color: "#D5DEE8"
                font.pixelSize: 10
                Layout.preferredWidth: 28
            }
            Label { text: "Letter spacing"; color: "#D5DEE8"; font.pixelSize: 10 }
            SpinBox {
                id: tickerLetterSpacing
                from: -20
                to: 40
                value: 0
                implicitHeight: 34
                onValueChanged: root.settingsChanged()
            }
        }

        Label {
            text: "TEXT DISPLAY"
            color: "#55A9FF"
            font.pixelSize: 11
            font.weight: Font.Bold
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            Label { text: "Vertical"; color: "#D5DEE8"; font.pixelSize: 10 }
            AlertTickerComboBox {
                id: tickerVerticalAlignment
                Layout.preferredWidth: 105
                implicitHeight: 34
                model: ["Top", "Center", "Bottom"]
                currentIndex: 1
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onCurrentTextChanged: root.settingsChanged()
            }
            CursorCheckBox {
                id: tickerTextWrapping
                text: "Wrapping"
                onCheckedChanged: root.settingsChanged()
            }
            Label { text: "Overflow"; color: "#D5DEE8"; font.pixelSize: 10 }
            AlertTickerComboBox {
                id: tickerTextOverflow
                Layout.preferredWidth: 105
                implicitHeight: 34
                model: ["Clip", "Wrap", "Ellipsis"]
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onCurrentTextChanged: root.settingsChanged()
            }
            Label { text: "Direction"; color: "#D5DEE8"; font.pixelSize: 10 }
            AlertTickerComboBox {
                id: tickerTextDirection
                Layout.preferredWidth: 140
                implicitHeight: 34
                model: ["Left-to-Right", "Right-to-Left"]
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onCurrentTextChanged: root.settingsChanged()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Label { text: "↔"; color: "#D5DEE8"; font.pixelSize: 18 }
            Label { text: "Horizontal position"; color: "#D5DEE8"; font.pixelSize: 10 }
            Slider {
                id: tickerX
                Layout.fillWidth: true
                from: 0
                to: 0.9
                value: 0
                onValueChanged: root.settingsChanged()
            }
            Label { text: "Width"; color: "#D5DEE8"; font.pixelSize: 10 }
            Slider {
                id: tickerWidth
                Layout.fillWidth: true
                from: 0.1
                to: Math.max(0.1, 1 - tickerX.value)
                value: Math.max(0.1, 1 - tickerX.value)
                onValueChanged: root.settingsChanged()
            }
            Label { text: "↕"; color: "#D5DEE8"; font.pixelSize: 18 }
            Label { text: "Vertical position"; color: "#D5DEE8"; font.pixelSize: 10 }
            Slider {
                id: tickerY
                Layout.fillWidth: true
                from: 0.05
                to: 0.915
                value: 0.88
                onValueChanged: root.settingsChanged()
            }
            CursorCheckBox {
                id: tickerTransparent
                text: "Transparent"
                onCheckedChanged: root.settingsChanged()
            }
            CursorCheckBox {
                id: emergencyTicker
                text: "Emergency"
                onCheckedChanged: {
                    if (!root.suppressSettingsUpdates
                            && !root.customFontWeightSet) {
                        tickerFontWeight.currentIndex =
                                tickerFontWeight.find(checked ? "Bold" : "Semibold")
                    }
                    root.settingsChanged()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            AlertTickerComboBox {
                id: tickerEntrance
                Layout.fillWidth: true
                implicitHeight: 36
                model: ["Fade", "Slide", "None"]
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onCurrentTextChanged: root.settingsChanged()
            }
            AlertTickerComboBox {
                id: tickerExit
                Layout.fillWidth: true
                implicitHeight: 36
                model: ["Fade", "Slide", "None"]
                palette.text: "#000000"
                palette.buttonText: "#000000"
                onCurrentTextChanged: root.settingsChanged()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            CursorButton {
                text: "Send to Preview"
                highlighted: true
                implicitHeight: 38
                implicitWidth: 150
                Layout.preferredWidth: 150
                Layout.minimumWidth: 150
                enabled: root.worship && tickerMessage.text.trim().length > 0
                background: Rectangle {
                    radius: 5
                    color: parent.down ? "#0B5FB8" : "#147CEF"
                    border.color: "#55A9FF"
                }
                palette.buttonText: "#FFFFFF"
                onClicked: root.sendToPreview()
            }
            CursorButton {
                text: root.previewTickerPaused ? "Resume" : "Pause"
                implicitHeight: 38
                implicitWidth: 150
                Layout.preferredWidth: 150
                Layout.minimumWidth: 150
                highlighted: true
                enabled: !!root.sceneManager
                         && root.sceneManager.previewScene.tickerOverlay.text
                            !== undefined
                background: Rectangle {
                    radius: 5
                    color: parent.down ? "#0B5FB8" : "#147CEF"
                    border.color: "#55A9FF"
                }
                palette.buttonText: "#FFFFFF"
                onClicked: {
                    const ticker = Object.assign(
                        {}, root.sceneManager.previewScene.tickerOverlay)
                    ticker.paused = !root.previewTickerPaused
                    root.sceneManager.setPreviewTickerOverlay(ticker)
                }
            }
            CursorButton {
                text: "Clear"
                implicitHeight: 38
                implicitWidth: 150
                Layout.preferredWidth: 150
                Layout.minimumWidth: 150
                highlighted: true
                enabled: !!root.sceneManager
                background: Rectangle {
                    radius: 5
                    color: parent.down ? "#0B5FB8" : "#147CEF"
                    border.color: "#55A9FF"
                }
                palette.buttonText: "#FFFFFF"
                onClicked: root.sceneManager.clearPreviewTickerOverlay()
            }
            Label {
                Layout.fillWidth: true
                visible: root.statusMessage.length > 0
                text: root.statusMessage
                color: "#9EABB9"
                font.pixelSize: 10
                elide: Text.ElideRight
            }
            Item { Layout.fillWidth: true }
            CursorButton {
                text: "Close"
                implicitWidth: 150
                implicitHeight: 38
                Layout.minimumWidth: 150
                Layout.preferredWidth: 150
                background: Rectangle {
                    radius: 5
                    color: parent.down ? "#0B5FB8" : "#147CEF"
                    border.color: "#55A9FF"
                }
                palette.buttonText: "#FFFFFF"
                onClicked: root.close()
            }
        }
        }
    }
}
