import QtQuick
import QtQuick.Controls
import "components"
import QtQuick.Dialogs
import QtQuick.Layouts

Item {
    id: root

    property string initialTab: "Announcements"
    property var worship: appController.worship
    property string selectedAnnouncementId: ""
    property string selectedSongId: ""
    property string selectedPlaylistId: ""
    property string lyricPreviewLayerId: ""
    property bool lyricPreviewActive: false
    property string previewMessage: ""
    property string colorTarget: ""
    property bool fullScreenCard: false
    property bool backgroundMode: false
    property string selectedBackgroundId: ""
    property int backgroundRevision: 0

    function currentTickerOptions() {
        const emergency = emergencyTicker.checked
        return {
            "text": tickerMessage.text.trim(),
            "direction": tickerDirection.currentText,
            "speed": tickerSpeed.value,
            "fontFamily": tickerFontFamily.currentText,
            "fontSize": tickerSize.value,
            "textColor": tickerTextColor.text,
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

    function restoreTickerDraft() {
        const draft = worship.lastTickerDraft
        if (!draft || !draft.text)
            return
        tickerMessage.text = draft.text || ""
        tickerDirection.currentIndex = Math.max(0,
            tickerDirection.find(draft.direction || "Left"))
        tickerSpeed.value = draft.speed || 100
        tickerFontFamily.currentIndex = Math.max(0,
            tickerFontFamily.find(draft.fontFamily || "Arial"))
        tickerSize.value = draft.fontSize || 50
        tickerTextColor.text = draft.textColor || "#FFFFFFFF"
        tickerBackgroundColor.text = draft.backgroundColor || "#B3000000"
        tickerTransparent.checked = draft.transparent === true
        emergencyTicker.checked = draft.emergency === true
        tickerX.value = draft.x || 0
        tickerWidth.value = draft.width || 1
        tickerY.value = draft.y === undefined ? 0.88 : draft.y
        tickerEntrance.currentIndex = Math.max(0,
            tickerEntrance.find(draft.entranceAnimation || "Fade"))
        tickerExit.currentIndex = Math.max(0,
            tickerExit.find(draft.exitAnimation || "Fade"))
    }

    function saveTickerDraft() {
        if (tickerMessage.text.trim().length > 0)
            worship.saveTickerDraft(currentTickerOptions())
    }

    function sendTickerToPreview() {
        const options = currentTickerOptions()
        if (!appController.scenes.setPreviewTickerOverlay(options)) {
            previewMessage = worship.statusMessage
            return
        }
        if (!worship.saveTickerDraft(options)) {
            previewMessage = worship.statusMessage
            return
        }
        previewMessage = "Ticker sent to Preview. Use UPDATE LIVE when ready."
    }

    Component.onCompleted: {
        fullScreenCard = worship.activeTemplateStyle().fullScreen === true
    }

    function currentStyle() {
        let style = worship.activeTemplateStyle()
        style.fullScreen = fullScreenCard
        style.backgroundMode = backgroundMode
        if (selectedBackgroundId.length > 0)
            style.backgroundColor = "#B3000000"
        return style
    }

    function ensureProgramBackground() {
        return selectedBackgroundId.length === 0
                || appController.backgroundPlayback.loadProgram(selectedBackgroundId)
    }

    function takeAnnouncement() {
        if (!ensureProgramBackground())
            return
        worship.showAnnouncement(selectedAnnouncementId)
    }

    function takeLyrics() {
        if (selectedSongId.length === 0 || !worship.selectSong(selectedSongId)
                || worship.lyricSlideText.length === 0) {
            return
        }
        let layer = lyricPreviewLayerId.length > 0
                ? appController.graphics.layerById(lyricPreviewLayerId) : ({})
        if (!layer.layerId)
            layer = appController.graphics.addLayer("text")
        if (!layer.layerId)
            return
        lyricPreviewLayerId = layer.layerId
        lyricPreviewActive = true
        appController.graphics.setLayerProperty(lyricPreviewLayerId, "content",
                                                worship.lyricSlideText)
        appController.graphics.setLayerProperty(lyricPreviewLayerId, "x", 0.12)
        appController.graphics.setLayerProperty(lyricPreviewLayerId, "y", 0.28)
        appController.graphics.setLayerProperty(lyricPreviewLayerId, "width", 0.76)
        appController.graphics.setLayerProperty(lyricPreviewLayerId, "height", 0.44)
        appController.graphics.setLayerProperty(lyricPreviewLayerId, "fontSize", 44)
        appController.graphics.setLayerProperty(lyricPreviewLayerId, "alignment", "Center")
        appController.graphics.setLayerProperty(lyricPreviewLayerId, "backgroundColor", "#00000000")
        appController.scenes.setPreviewCompositionMode("Camera with graphics")
        previewMessage = "Lyric slide added to Preview. Update Live when ready."
    }

    Connections {
        target: worship
        function onLyricsChanged() {
            if (root.lyricPreviewActive && root.lyricPreviewLayerId.length > 0)
                appController.graphics.setLayerProperty(root.lyricPreviewLayerId, "content",
                                                         worship.lyricSlideText)
        }
    }

    function loadAnnouncement(id) {
        const item = worship.announcements.find(function(value) {
            return value.id === id
        })
        if (!item)
            return
        selectedAnnouncementId = item.id
        announcementTitle.text = item.title
        announcementBody.text = item.body
        scheduleField.text = item.scheduled_at || ""
        fullScreenCard = item.style && item.style.fullScreen === true
        backgroundMode = item.style && item.style.backgroundMode === true
    }

    function loadSong(id) {
        const item = worship.songs.find(function(value) {
            return value.id === id
        })
        if (!item)
            return
        if (!worship.selectSong(id))
            return
        selectedSongId = item.id
        songTitle.text = item.title
        fullScreenCard = item.style && item.style.fullScreen === true
        backgroundMode = item.style && item.style.backgroundMode === true
        songLyrics.text = item.slides.map(function(slide) {
            return (slide.label.match(/^(Verse|Chorus|Bridge|Pre-chorus|Intro|Outro)/i)
                    ? slide.label + "\n" : "") + slide.text
        }).join("\n\n")
    }

    function selectPlaylist(id) {
        selectedPlaylistId = id
    }

    FileDialog {
        id: lyricsDialog
        title: "Import plain-text song lyrics"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Text files (*.txt)", "All files (*)"]
        onAccepted: {
            const imported = worship.importLyrics(selectedFile.toString())
            if (imported.length > 0) {
                songLyrics.text = imported
                selectedSongId = ""
            }
        }
    }

    ColorDialog {
        id: colorDialog
        title: "Choose presentation colour"
        onAccepted: {
            if (root.colorTarget === "tickerText")
                tickerTextColor.text = selectedColor.toString()
            else if (root.colorTarget === "tickerBackground")
                tickerBackgroundColor.text = selectedColor.toString()
            else if (root.colorTarget === "timerText")
                timerTextColor.text = selectedColor.toString()
            else
                timerBackgroundColor.text = selectedColor.toString()
        }
    }

    Dialog {
        id: tickerDialog
        title: "ALERT TICKER"
        modal: true
        standardButtons: Dialog.NoButton
        width: Math.min(1100, root.width - 24)
        height: Math.min(460, root.height - 24)
        anchors.centerIn: Overlay.overlay
        padding: 12
        onOpened: root.restoreTickerDraft()
        onAboutToHide: root.saveTickerDraft()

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
                    text: tickerDialog.title
                    color: "#F2F6FB"
                    font.pixelSize: 18
                    font.weight: Font.Bold
                    Layout.fillWidth: true
                }
                CursorButton {
                    text: "✕"
                    implicitWidth: 34
                    implicitHeight: 32
                    onClicked: tickerDialog.close()
                }
            }
        }

        contentItem: ColumnLayout {
            spacing: 9

            TextField {
                id: tickerMessage
                Layout.fillWidth: true
                implicitHeight: 36
                placeholderText: "Custom alert or announcement text..."
                font.pixelSize: 14
                color: "#B8C2CE"
                maximumLength: 500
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
                CursorComboBox {
                    id: tickerFontFamily
                    Layout.fillWidth: true
                    Layout.minimumWidth: 135
                    Layout.preferredWidth: 190
                    implicitHeight: 38
                    model: ["Arial", "Segoe UI", "Georgia", "Verdana"]
                }
                Label { text: "Direction:"; color: "#D5DEE8"; font.pixelSize: 11 }
                CursorComboBox {
                    id: tickerDirection
                    Layout.preferredWidth: 108
                    implicitHeight: 38
                    model: ["Left", "Right"]
                }
                Label { text: "Speed:"; color: "#D5DEE8"; font.pixelSize: 11 }
                SpinBox {
                    id: tickerSpeed
                    from: 20
                    to: 1200
                    value: 100
                    stepSize: 10
                    implicitHeight: 38
                }
                Label { text: "Font size:"; color: "#D5DEE8"; font.pixelSize: 11 }
                SpinBox {
                    id: tickerSize
                    from: 14
                    to: 96
                    value: 50
                    implicitHeight: 38
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                TextField {
                    id: tickerTextColor
                    text: "#FFFFFFFF"
                    Layout.preferredWidth: 190
                    Layout.fillWidth: true
                    implicitHeight: 34
                    placeholderText: "Text colour"
                    color: "#B8C2CE"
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
                        root.colorTarget = "tickerText"
                        colorDialog.selectedColor = tickerTextColor.text
                        colorDialog.open()
                    }
                }
                TextField {
                    id: tickerBackgroundColor
                    text: "#B3000000"
                    Layout.fillWidth: true
                    implicitHeight: 34
                    placeholderText: "Background colour"
                    color: "#B8C2CE"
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
                        root.colorTarget = "tickerBackground"
                        colorDialog.selectedColor = tickerBackgroundColor.text
                        colorDialog.open()
                    }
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
                }
                Label { text: "Width"; color: "#D5DEE8"; font.pixelSize: 10 }
                Slider {
                    id: tickerWidth
                    Layout.fillWidth: true
                    from: 0.1
                    to: Math.max(0.1, 1 - tickerX.value)
                    value: Math.max(0.1, 1 - tickerX.value)
                }
                Label { text: "↕"; color: "#D5DEE8"; font.pixelSize: 18 }
                Label { text: "Vertical position"; color: "#D5DEE8"; font.pixelSize: 10 }
                Slider {
                    id: tickerY
                    Layout.fillWidth: true
                    from: 0.05
                    to: 0.915
                    value: 0.88
                }
                CursorCheckBox {
                    id: tickerTransparent
                    text: "Transparent"
                }
                CursorCheckBox {
                    id: emergencyTicker
                    text: "Emergency"
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                CursorComboBox {
                    id: tickerEntrance
                    Layout.fillWidth: true
                    implicitHeight: 36
                    model: ["Fade", "Slide", "None"]
                }
                CursorComboBox {
                    id: tickerExit
                    Layout.fillWidth: true
                    implicitHeight: 36
                    model: ["Fade", "Slide", "None"]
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
                    enabled: tickerMessage.text.trim().length > 0
                    background: Rectangle {
                        radius: 5
                        color: parent.down ? "#0B5FB8" : "#147CEF"
                        border.color: "#55A9FF"
                    }
                    palette.buttonText: "#FFFFFF"
                    onClicked: root.sendTickerToPreview()
                }
                CursorButton {
                    text: appController.scenes.previewScene.tickerOverlay.paused === true
                          ? "Resume" : "Pause"
                    implicitHeight: 38
                    implicitWidth: 150
                    Layout.preferredWidth: 150
                    Layout.minimumWidth: 150
                    highlighted: true
                    enabled: appController.scenes.previewScene.tickerOverlay.text !== undefined
                    background: Rectangle {
                        radius: 5
                        color: parent.down ? "#0B5FB8" : "#147CEF"
                        border.color: "#55A9FF"
                    }
                    palette.buttonText: "#FFFFFF"
                    onClicked: {
                        const ticker = Object.assign(
                            {}, appController.scenes.previewScene.tickerOverlay)
                        ticker.paused = ticker.paused !== true
                        appController.scenes.setPreviewTickerOverlay(ticker)
                    }
                }
                CursorButton {
                    text: "Clear"
                    implicitHeight: 38
                    implicitWidth: 150
                    Layout.preferredWidth: 150
                    Layout.minimumWidth: 150
                    highlighted: true
                    background: Rectangle {
                        radius: 5
                        color: parent.down ? "#0B5FB8" : "#147CEF"
                        border.color: "#55A9FF"
                    }
                    palette.buttonText: "#FFFFFF"
                    onClicked: appController.scenes.clearPreviewTickerOverlay()
                }
                Item { Layout.fillWidth: true }
                CursorButton {
                    text: "Close"
                    implicitWidth: 150
                    Layout.preferredWidth: 150
                    Layout.minimumWidth: 150
                    implicitHeight: 38
                    background: Rectangle {
                        radius: 5
                        color: parent.down ? "#0B5FB8" : "#147CEF"
                        border.color: "#55A9FF"
                    }
                    palette.buttonText: "#FFFFFF"
                    onClicked: tickerDialog.close()
                }
            }
        }
    }

    Connections {
        target: appController.mediaLibrary
        function onCountChanged() { root.backgroundRevision++ }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Label {
                text: tabs.currentIndex === 3 ? "Songs"
                      : tabs.currentIndex === 1 ? "Tickers"
                      : tabs.currentIndex === 5 ? "Templates"
                      : "Announcements & worship"
                color: "#f0f3f6"
                font.pixelSize: 20
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            Label {
                text: worship.statusMessage
                color: "#55d6be"
                font.pixelSize: 10
                elide: Text.ElideRight
                Layout.maximumWidth: 330
            }
        }

        TabBar {
            id: tabs
            Layout.fillWidth: true
            Component.onCompleted: {
                if (root.initialTab === "Templates")
                    currentIndex = 5
                else if (root.initialTab === "Lyrics")
                    currentIndex = 3
                else if (root.initialTab === "Ticker")
                    currentIndex = 1
            }
            CursorTabButton { text: "Announcements" }
            CursorTabButton { text: "Ticker" }
            CursorTabButton { text: "Timers" }
            CursorTabButton { text: "Lyrics" }
            CursorTabButton { text: "Playlists" }
            CursorTabButton { text: "Templates" }
        }

        RowLayout {
            Layout.fillWidth: true
            Label { text: "Presentation background"; color: "#8995a2" }
            CursorComboBox {
                id: outputBackgroundSelector
                Layout.fillWidth: true
                model: {
                    root.backgroundRevision
                    return appController.bible.visualBackgrounds()
                }
                textRole: "displayName"
                valueRole: "mediaId"
                currentIndex: {
                    for (let i = 0; i < model.length; ++i) {
                        if (model[i].mediaId === root.selectedBackgroundId)
                            return i
                    }
                    return -1
                }
                onActivated: {
                    root.selectedBackgroundId = currentValue
                    if (currentValue.length > 0) {
                        appController.backgroundPlayback.loadPreview(currentValue)
                        appController.backgroundPlayback.playPreview()
                    }
                }
            }
            CursorCheckBox {
                text: "Use background instead of camera"
                checked: root.backgroundMode
                onToggled: root.backgroundMode = checked
            }
            CursorButton {
                text: "Clear"
                onClicked: {
                    root.selectedBackgroundId = ""
                    appController.backgroundPlayback.stopPreview()
                }
            }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: tabs.currentIndex

            ScrollView {
                clip: true
                ColumnLayout {
                    width: parent.width
                    spacing: 8
                    Label { text: "ANNOUNCEMENT LIBRARY"; color: "#55d6be"; font.pixelSize: 10 }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            id: announcementSelector
                            Layout.fillWidth: true
                            model: worship.announcements
                            textRole: "title"
                            valueRole: "id"
                            onActivated: root.loadAnnouncement(currentValue)
                        }
                        CursorButton {
                            text: "New"
                            onClicked: {
                                root.selectedAnnouncementId = ""
                                announcementTitle.clear()
                                announcementBody.clear()
                                scheduleField.clear()
                                root.fullScreenCard = false
                            }
                        }
                    }
                    TextField {
                        id: announcementTitle
                        Layout.fillWidth: true
                        placeholderText: "Announcement title"
                    }
                    TextArea {
                        id: announcementBody
                        Layout.fillWidth: true
                        Layout.preferredHeight: 125
                        placeholderText: "Announcement text"
                        wrapMode: TextEdit.Wrap
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            id: announcementTemplateSelector
                            Layout.fillWidth: true
                            model: worship.announcementTemplates
                            textRole: "name"
                            onActivated: {
                                const value = worship.announcementTemplate(currentText)
                                if (value.name) {
                                    root.selectedAnnouncementId = ""
                                    announcementTitle.text = value.title
                                    announcementBody.text = value.body
                                    root.fullScreenCard = value.style.fullScreen === true
                                }
                            }
                        }
                        TextField {
                            id: announcementTemplateName
                            Layout.preferredWidth: 175
                            placeholderText: "Save as template"
                        }
                        CursorButton {
                            text: "Save template"
                            enabled: announcementTemplateName.text.trim().length > 0
                            onClicked: worship.saveAnnouncementTemplate(
                                           announcementTemplateName.text,
                                           announcementTitle.text,
                                           announcementBody.text,
                                           root.currentStyle())
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            Layout.fillWidth: true
                            model: worship.eventTemplates
                            textRole: "name"
                            currentIndex: {
                                for (let i = 0; i < model.length; ++i) {
                                    if (model[i].name === worship.activeEventTemplate)
                                        return i
                                }
                                return 0
                            }
                            onActivated: {
                                worship.applyEventTemplate(currentText)
                                root.fullScreenCard =
                                        worship.activeTemplateStyle().fullScreen === true
                            }
                        }
                        CursorCheckBox {
                            text: "Full screen"
                            checked: root.fullScreenCard
                            onToggled: root.fullScreenCard = checked
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorButton {
                            text: "Save announcement"
                            onClicked: {
                                const savedId = worship.saveAnnouncement(
                                            root.selectedAnnouncementId,
                                            announcementTitle.text,
                                            announcementBody.text,
                                            root.currentStyle())
                                if (savedId.length > 0)
                                    root.selectedAnnouncementId = savedId
                            }
                        }
                        CursorButton {
                            text: "TAKE"
                            enabled: root.selectedAnnouncementId.length > 0
                            onClicked: root.takeAnnouncement()
                        }
                        CursorButton {
                            text: "Delete"
                            enabled: root.selectedAnnouncementId.length > 0
                            onClicked: {
                                if (worship.removeAnnouncement(root.selectedAnnouncementId)) {
                                    root.selectedAnnouncementId = ""
                                    announcementTitle.clear()
                                    announcementBody.clear()
                                }
                            }
                        }
                    }
                    Label { text: "Schedule (ISO date/time, e.g. 2026-12-05T12:30:00+01:00)"; color: "#8995a2"; font.pixelSize: 10 }
                    RowLayout {
                        Layout.fillWidth: true
                        TextField {
                            id: scheduleField
                            Layout.fillWidth: true
                            placeholderText: "YYYY-MM-DDTHH:mm:ss+01:00"
                        }
                        CursorButton {
                            text: "Schedule"
                            enabled: root.selectedAnnouncementId.length > 0
                            onClicked: worship.setAnnouncementSchedule(
                                           root.selectedAnnouncementId, scheduleField.text)
                        }
                        CursorButton {
                            text: "Clear schedule"
                            enabled: root.selectedAnnouncementId.length > 0
                            onClicked: {
                                worship.setAnnouncementSchedule(
                                            root.selectedAnnouncementId, "")
                                scheduleField.clear()
                            }
                        }
                    }
                    Label {
                        text: "Scheduling uses the computer's local date/time; due announcements enter the Program queue."
                        color: "#8995a2"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14
                Item { Layout.fillHeight: true }
                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8
                    Label {
                        text: "ALERT TICKER"
                        color: "#55D6BE"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Label {
                        text: "Compose, style and publish a live alert or announcement."
                        color: "#AAB7C5"
                        font.pixelSize: 12
                    }
                    CursorButton {
                        text: "Configure alert ticker"
                        highlighted: true
                        implicitWidth: 220
                        implicitHeight: 42
                        onClicked: tickerDialog.open()
                    }
                }
                Item { Layout.fillHeight: true }
            }

            ScrollView {
                clip: true
                ColumnLayout {
                    width: parent.width
                    spacing: 10
                    Label { text: "SERVICE & EVENT CLOCK"; color: "#55d6be"; font.pixelSize: 10 }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            id: timerMode
                            Layout.fillWidth: true
                            model: ["Service countdown", "Event countdown", "Custom countdown",
                                    "Stopwatch", "Count-up"]
                        }
                        Label { text: "Duration (seconds)"; color: "#8995a2" }
                        SpinBox { id: timerDuration; from: 1; to: 604800; value: 300 }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label { text: "Text colour"; color: "#8995a2" }
                        TextField { id: timerTextColor; text: "#FFFFFFFF"; Layout.fillWidth: true }
                        CursorButton {
                            text: "Choose"
                            onClicked: {
                                root.colorTarget = "timerText"
                                colorDialog.selectedColor = timerTextColor.text
                                colorDialog.open()
                            }
                        }
                        Label { text: "Panel colour"; color: "#8995a2" }
                        TextField { id: timerBackgroundColor; text: "#B3000000"; Layout.fillWidth: true }
                        CursorButton {
                            text: "Choose"
                            onClicked: {
                                root.colorTarget = "timerBackground"
                                colorDialog.selectedColor = timerBackgroundColor.text
                                colorDialog.open()
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label { text: "Position X"; color: "#8995a2" }
                        Slider { id: timerX; Layout.fillWidth: true; from: 0; to: 0.7; value: 0.35 }
                        Label { text: "Position Y"; color: "#8995a2" }
                        Slider { id: timerY; Layout.fillWidth: true; from: 0; to: 0.7; value: 0.38 }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label { text: "Font size"; color: "#8995a2" }
                        SpinBox { id: timerFontSize; from: 20; to: 144; value: 72 }
                        CursorComboBox {
                            id: timerFontFamily
                            Layout.fillWidth: true
                            model: ["Arial", "Segoe UI", "Georgia", "Verdana"]
                        }
                        CursorComboBox {
                            id: timerAlertAnimation
                            Layout.preferredWidth: 130
                            model: ["Blink", "None"]
                        }
                        Label {
                            text: worship.timerDisplay
                            color: "#f0f3f6"
                            font.pixelSize: 24
                            font.weight: Font.Bold
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorButton {
                            text: "Start timer"
                            onClicked: {
                                const mode = timerMode.currentText === "Stopwatch"
                                      ? "stopwatch"
                                      : timerMode.currentText === "Count-up"
                                        ? "count-up" : "countdown"
                                worship.startTimer(mode, timerDuration.value, {
                                    "textColor": timerTextColor.text,
                                    "backgroundColor": timerBackgroundColor.text,
                                    "fontSize": timerFontSize.value,
                                    "fontFamily": timerFontFamily.currentText,
                                    "alertAnimation": timerAlertAnimation.currentText,
                                    "x": timerX.value,
                                    "y": timerY.value
                                })
                            }
                        }
                        CursorButton {
                            text: worship.timerPaused ? "Resume" : "Pause"
                            enabled: worship.timerRunning || worship.timerPaused
                            onClicked: worship.timerPaused
                                     ? worship.resumeTimer() : worship.pauseTimer()
                        }
                        CursorButton { text: "Stop"; onClicked: worship.stopTimer() }
                        CursorButton { text: "Show countdown"; onClicked: worship.quickAction("countdown") }
                    }
                }
            }

            ScrollView {
                clip: true
                ColumnLayout {
                    width: parent.width
                    spacing: 10
                    Label { text: "SONG & LYRIC LIBRARY"; color: "#55d6be"; font.pixelSize: 10 }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            id: songSelector
                            Layout.fillWidth: true
                            model: worship.songs
                            textRole: "title"
                            valueRole: "id"
                            onActivated: root.loadSong(currentValue)
                        }
                        CursorButton {
                            text: "New"
                            onClicked: {
                                root.selectedSongId = ""
                                songTitle.clear()
                                songLyrics.clear()
                            }
                        }
                        CursorButton { text: "Import lyrics"; onClicked: lyricsDialog.open() }
                    }
                    TextField {
                        id: songTitle
                        Layout.fillWidth: true
                        placeholderText: "Song title"
                    }
                    TextArea {
                        id: songLyrics
                        Layout.fillWidth: true
                        Layout.preferredHeight: 180
                        placeholderText: "Separate slides with blank lines. Start a section with Verse 1, Chorus, Bridge, etc."
                        wrapMode: TextEdit.Wrap
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            Layout.fillWidth: true
                            model: worship.eventTemplates
                            textRole: "name"
                            onActivated: {
                                worship.applyEventTemplate(currentText)
                                root.fullScreenCard =
                                        worship.activeTemplateStyle().fullScreen === true
                            }
                        }
                        CursorCheckBox {
                            text: "Full-screen card"
                            checked: root.fullScreenCard
                            onToggled: root.fullScreenCard = checked
                        }
                        CursorButton {
                            text: "Save song"
                            onClicked: {
                                const savedId = worship.saveSong(
                                            root.selectedSongId,
                                            songTitle.text,
                                            songLyrics.text,
                                            root.currentStyle())
                                if (savedId.length > 0)
                                    root.selectedSongId = savedId
                            }
                        }
                        CursorButton {
                            text: "Delete"
                            enabled: root.selectedSongId.length > 0
                            onClicked: {
                                worship.removeSong(root.selectedSongId)
                                root.selectedSongId = ""
                                songTitle.clear()
                                songLyrics.clear()
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 160
                        color: "#101820"
                        radius: 8
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 16
                            Label {
                                text: worship.selectedSongTitle + "  ·  "
                                      + worship.lyricSlideLabel + "  ·  "
                                      + (worship.lyricSlideIndex + 1) + "/"
                                      + worship.lyricSlideCount
                                color: "#55d6be"
                                Layout.fillWidth: true
                            }
                            Label {
                                text: worship.lyricSlideText || "Select or save a song to preview lyrics."
                                color: "#f0f3f6"
                                font.pixelSize: 18
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorButton { text: "Previous slide"; onClicked: worship.moveLyricSlide(-1) }
                        CursorButton { text: "Next slide"; onClicked: worship.moveLyricSlide(1) }
                        CursorButton { text: "ADD TO PREVIEW"; onClicked: root.takeLyrics() }
                    }
                    Label {
                        Layout.fillWidth: true
                        visible: root.previewMessage.length > 0
                        text: root.previewMessage
                        color: "#55d6be"
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                }
            }

            ScrollView {
                clip: true
                ColumnLayout {
                    width: parent.width
                    spacing: 10
                    Label { text: "ANNOUNCEMENT & SONG PLAYLISTS"; color: "#55d6be"; font.pixelSize: 10 }
                    RowLayout {
                        Layout.fillWidth: true
                        TextField {
                            id: playlistName
                            Layout.fillWidth: true
                            placeholderText: "Playlist name"
                        }
                        CursorComboBox {
                            id: playlistKind
                            model: ["announcements", "songs"]
                        }
                        CursorButton {
                            text: "Create"
                            enabled: playlistName.text.trim().length > 0
                            onClicked: {
                                worship.createPlaylist(playlistName.text, playlistKind.currentText)
                                playlistName.clear()
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            id: playlistSelector
                            Layout.fillWidth: true
                            model: worship.playlists
                            textRole: "name"
                            valueRole: "id"
                            onActivated: root.selectPlaylist(currentValue)
                        }
                        SpinBox { id: playlistDuration; from: 3; to: 600; value: 12 }
                        CursorButton {
                            text: "Add selected item"
                            enabled: root.selectedPlaylistId.length > 0
                            onClicked: {
                                const playlist = worship.playlists.find(function(value) {
                                    return value.id === root.selectedPlaylistId
                                })
                                const chosenId = playlist && playlist.kind === "songs"
                                      ? root.selectedSongId : root.selectedAnnouncementId
                                worship.addToPlaylist(root.selectedPlaylistId, chosenId)
                            }
                        }
                    }
                    Label {
                        text: "Playlist items"
                        color: "#8995a2"
                        font.pixelSize: 10
                    }
                    Repeater {
                        model: root.selectedPlaylistId.length > 0
                               ? worship.playlistItems(root.selectedPlaylistId) : []
                        delegate: Label {
                            required property string title
                            text: (index + 1) + ". " + title
                            color: "#dce3e9"
                            Layout.fillWidth: true
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorButton {
                            text: "Play sequentially"
                            enabled: root.selectedPlaylistId.length > 0
                            onClicked: worship.playPlaylist(root.selectedPlaylistId,
                                                            playlistDuration.value)
                        }
                        CursorButton { text: "Stop"; onClicked: worship.stopPlaylist() }
                        CursorButton {
                            text: "Delete playlist"
                            enabled: root.selectedPlaylistId.length > 0
                            onClicked: {
                                worship.removePlaylist(root.selectedPlaylistId)
                                root.selectedPlaylistId = ""
                            }
                        }
                    }
                }
            }

            ScrollView {
                clip: true
                ColumnLayout {
                    width: parent.width
                    spacing: 10
                    Label { text: "EVENT TEMPLATES"; color: "#55d6be"; font.pixelSize: 10 }
                    Label {
                        text: "Select a reusable layout for services, worship, conferences, sermons, prayer, announcements, and giving."
                        color: "#8995a2"
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Repeater {
                        model: worship.eventTemplates
                        delegate: CursorButton {
                            required property string name
                            required property string backgroundColor
                            required property int fontSize
                            text: name + (name === worship.activeEventTemplate ? "  • ACTIVE" : "")
                            Layout.fillWidth: true
                            onClicked: {
                                worship.applyEventTemplate(name)
                                root.fullScreenCard =
                                        worship.activeTemplateStyle().fullScreen === true
                            }
                        }
                    }
                    Label {
                        text: "Announcement templates are saved in the Announcements tab; event templates provide reusable typography and colour presets."
                        color: "#8995a2"
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }
}
