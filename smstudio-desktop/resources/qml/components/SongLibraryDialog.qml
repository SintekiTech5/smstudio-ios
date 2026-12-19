import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

Dialog {
    id: root

    property var worship: null
    property var graphics: null
    property var sceneManager: null
    property var workspace: null
    property real hostWidth: 1100
    property real hostHeight: 700
    property string selectedSongId: ""
    property string statusMessage: ""
    property string filterMode: "All Songs"
    property var favoriteSongIds: []
    property var recentSongIds: []
    property var songStyle: ({})
    property int previewIndex: 0
    property string previewText: ""
    property string previewLayerId: ""
    property bool editing: false
    signal songSentToPreview(string songId, string title, int slideIndex,
                             int slideCount, string layerId)
    readonly property var filteredSongs: {
        const allSongs = root.worship ? root.worship.songs : []
        const query = searchField.text.trim().toLowerCase()
        return allSongs.filter(function(song) {
            const favorite = root.favoriteSongIds.indexOf(song.id) >= 0
            const recent = root.recentSongIds.indexOf(song.id) >= 0
            return (root.filterMode === "All Songs"
                    || (root.filterMode === "Favorites" && favorite)
                    || (root.filterMode === "Recent" && recent))
                    && (query.length === 0
                        || song.title.toLowerCase().indexOf(query) >= 0)
        })
    }

    title: "SONGS"
    modal: true
    standardButtons: Dialog.NoButton
    width: Math.min(1100, hostWidth - 24)
    height: Math.min(600, hostHeight - 24)
    anchors.centerIn: Overlay.overlay
    padding: 8

    function currentSongLyrics() {
        const parts = []
        for (let i = 0; i < stanzaModel.count; ++i)
            parts.push(stanzaModel.get(i).content)
        return parts.join("\n\n")
    }

    function stanzaTextAt(index) {
        if (index < 0 || index >= stanzaModel.count)
            return ""
        return stanzaModel.get(index).content
                .replace(/^(verse\s*\d*|chorus|bridge|pre-chorus|intro|outro)\s*:?\s*\n/i, "")
    }

    function updatePreviewText() {
        previewText = stanzaTextAt(previewIndex)
    }

    function rememberSong(id) {
        let nextRecent = recentSongIds.filter(function(item) { return item !== id })
        nextRecent.unshift(id)
        recentSongIds = nextRecent.slice(0, 10)
    }

    function toggleFavorite(id) {
        let nextFavorites = favoriteSongIds.slice()
        const position = nextFavorites.indexOf(id)
        if (position >= 0)
            nextFavorites.splice(position, 1)
        else
            nextFavorites.push(id)
        favoriteSongIds = nextFavorites
    }

    function loadSong(id) {
        const songs = root.worship ? root.worship.songs : []
        const song = songs.find(function(item) { return item.id === id })
        if (!song || !root.worship.selectSong(id))
            return
        selectedSongId = id
        titleInput.text = song.title
        songStyle = Object.assign({}, song.style || {})
        styleFontSize.value = songStyle.fontSize || 50
        styleTextColor.text = songStyle.textColor || "#FFFFFFFF"
        styleBackgroundColor.text = songStyle.backgroundColor || "#071426"
        stanzaModel.clear()
        const slides = song.slides || []
        for (let i = 0; i < slides.length; ++i) {
            const slide = slides[i]
            const label = slide.label && !/^Slide\s+\d+$/i.test(slide.label)
                    ? slide.label + "\n" : ""
            stanzaModel.append({ "content": label + (slide.text || "") })
        }
        previewIndex = 0
        editing = false
        rememberSong(id)
        updatePreviewText()
        statusMessage = ""
    }

    function startNewSong() {
        selectedSongId = ""
        titleInput.text = ""
        songStyle = Object.assign({}, root.worship
                                  ? root.worship.activeTemplateStyle() : {})
        styleFontSize.value = songStyle.fontSize || 50
        styleTextColor.text = songStyle.textColor || "#FFFFFFFF"
        styleBackgroundColor.text = songStyle.backgroundColor || "#071426"
        stanzaModel.clear()
        stanzaModel.append({ "content": "" })
        previewIndex = 0
        editing = true
        updatePreviewText()
        statusMessage = "Enter a title and add lyric stanzas."
        titleInput.forceActiveFocus()
    }

    function fillFromLyrics(lyrics) {
        stanzaModel.clear()
        const sections = lyrics.trim().split(/\r?\n\s*\r?\n/)
        for (let i = 0; i < sections.length; ++i) {
            if (sections[i].trim().length > 0)
                stanzaModel.append({ "content": sections[i].trim() })
        }
        if (stanzaModel.count === 0)
            stanzaModel.append({ "content": "" })
        previewIndex = 0
        updatePreviewText()
    }

    function saveSong() {
        if (!root.worship) {
            statusMessage = "Song library is unavailable."
            return false
        }
        const savedId = root.worship.saveSong(
            selectedSongId, titleInput.text, currentSongLyrics(), songStyle)
        if (!savedId) {
            statusMessage = root.worship.statusMessage
            return false
        }
        selectedSongId = savedId
        editing = false
        rememberSong(savedId)
        statusMessage = "Song saved."
        return true
    }

    function songLayerStyleUpdates(style) {
        return [
            ["fontFamily", style.fontFamily || "Montserrat"],
            ["fontSize", Number(style.fontSize) || styleFontSize.value],
            ["fontWeight", 87],
            ["fontItalic", false],
            ["underline", false],
            ["lineSpacing", Math.max(
                0.8, Math.min(0.85, Number(style.lineSpacing) || 0.85))],
            ["textColor", style.textColor || styleTextColor.text],
            ["backgroundColor", style.backgroundColor || styleBackgroundColor.text],
            ["alignment", style.alignment || "Center"]
        ]
    }

    function applySongStyleToPreviewLayer(style) {
        const preview = root.workspace
                ? root.workspace.previewNavigation || ({}) : ({})
        if (!previewLayerId.length || preview.kind !== "song"
                || preview.songId !== selectedSongId
                || preview.layerId !== previewLayerId)
            return true
        if (!root.graphics || !root.sceneManager) {
            statusMessage = "Preview graphics are unavailable."
            return false
        }
        const layer = root.graphics.layerById(previewLayerId)
        if (!layer.layerId)
            return true
        const updates = songLayerStyleUpdates(style)
        for (let i = 0; i < updates.length; ++i) {
            if (!root.graphics.setLayerProperty(
                        previewLayerId, updates[i][0], updates[i][1])) {
                statusMessage = root.graphics.errorMessage
                        || "Could not update the song style in Preview."
                return false
            }
        }
        if (!root.sceneManager.syncProgramLayer(previewLayerId)) {
            statusMessage = "Could not update the song style in Live."
            return false
        }
        if (root.workspace) {
            const live = root.workspace.liveNavigation || ({})
            root.workspace.previewMessage = live.layerId === previewLayerId
                    ? "Song style updated in Preview and Live."
                    : "Song style updated in Preview. Update Live when ready."
        }
        return true
    }

    function sendCurrentSongPreview() {
        if (!selectedSongId && !saveSong())
            return
        if (editing && !saveSong())
            return
        if (!root.graphics || !root.sceneManager) {
            statusMessage = "Preview graphics are unavailable."
            return
        }
        const song = root.worship.songs.find(function(item) {
            return item.id === root.selectedSongId
        })
        if (!song || !song.slides || previewIndex >= song.slides.length) {
            statusMessage = "The selected song stanza is unavailable."
            return
        }
        const slide = song.slides[previewIndex]
        const content = String(slide.text || "").trim()
        if (!content.length) {
            statusMessage = "The selected stanza has no lyrics."
            return
        }
        if (!root.workspace
                || !root.workspace.preparePresentationOverlay(root.previewLayerId)) {
            statusMessage = root.workspace ? root.workspace.previewMessage
                                           : "Preview workspace is unavailable."
            return
        }
        let layer = previewLayerId.length
                ? root.graphics.layerById(previewLayerId) : ({})
        if (!layer.layerId) {
            layer = root.graphics.addLayer("text")
            if (!layer || !layer.layerId) {
                statusMessage = root.graphics.errorMessage || "Could not add the song to Preview."
                return
            }
            previewLayerId = layer.layerId
        }
        const style = root.songStyle || ({})
        const updates = [
            ["layerName", "Song lyrics"],
            ["content", content],
            ["subtitle", ""],
            ["x", 0.12],
            ["y", 0.20],
            ["width", 0.76],
            ["height", 0.60]
        ].concat(songLayerStyleUpdates(style))
        for (let i = 0; i < updates.length; ++i) {
            if (!root.graphics.setLayerProperty(previewLayerId,
                                                updates[i][0], updates[i][1])) {
                statusMessage = root.graphics.errorMessage
                        || "Could not update the song in Preview."
                return
            }
        }
        if (!root.sceneManager.setPreviewCompositionMode("Camera with graphics")) {
            statusMessage = "Could not set Preview to show the song."
            return
        }
        statusMessage = "Song sent to Preview. Update Live when ready."
        root.songSentToPreview(selectedSongId, song.title, previewIndex,
                               song.slides.length, previewLayerId)
        root.close()
    }

    function moveStanza(from, direction) {
        const to = from + direction
        if (to < 0 || to >= stanzaModel.count)
            return
        stanzaModel.move(from, to, 1)
        previewIndex = to
        updatePreviewText()
    }

    function setPreviewIndex(index) {
        previewIndex = Math.max(0, Math.min(index, stanzaModel.count - 1))
        updatePreviewText()
    }

    background: Rectangle {
        radius: 11
        color: "#061426"
        border.width: 1
        border.color: "#1879E8"
    }

    header: Rectangle {
        implicitHeight: 44
        radius: 7
        color: "#081A30"
        border.color: "#147CEF"
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 6
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 5
                color: "#0D3970"
                border.color: "#1685FF"
                Text {
                    anchors.centerIn: parent
                    text: "▤"
                    color: "#53B7FF"
                    font.pixelSize: 22
                    font.weight: Font.Bold
                }
            }
            ColumnLayout {
                spacing: 0
                Label {
                    text: "SONGS"
                    color: "#F4F7FA"
                    font.pixelSize: 17
                    font.weight: Font.Bold
                }
                Label {
                    text: "Manage your worship lyrics"
                    color: "#B0C2D7"
                    font.pixelSize: 9
                }
            }
            Item { Layout.fillWidth: true }
            CursorButton {
                text: "☁  Import"
                implicitWidth: 80
                implicitHeight: 28
                onClicked: importDialog.open()
            }
            CursorButton {
                text: "⇩  Export"
                implicitWidth: 80
                implicitHeight: 28
                enabled: root.selectedSongId.length > 0
                onClicked: exportDialog.open()
            }
            CursorButton {
                text: "⚙  Settings"
                implicitWidth: 90
                implicitHeight: 28
                onClicked: styleDialog.open()
            }
            CursorButton {
                text: "✕"
                implicitWidth: 30
                implicitHeight: 28
                onClicked: root.close()
            }
        }
    }

    ListModel {
        id: stanzaModel
    }

    FileDialog {
        id: importDialog
        title: "Import song lyrics"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Text files (*.txt)", "All files (*)"]
        onAccepted: {
            const lyrics = root.worship.importLyrics(selectedFile.toString())
            if (lyrics.length === 0) {
                root.statusMessage = root.worship.statusMessage
                return
            }
            root.startNewSong()
            const name = selectedFile.toString().split(/[\\/]/).pop()
            titleInput.text = name.replace(/\.[^.]+$/, "")
            root.fillFromLyrics(lyrics)
        }
    }

    FileDialog {
        id: exportDialog
        title: "Export song lyrics"
        fileMode: FileDialog.SaveFile
        defaultSuffix: "txt"
        nameFilters: ["Text files (*.txt)"]
        onAccepted: {
            if (!root.worship.exportSong(root.selectedSongId, selectedFile.toString()))
                root.statusMessage = root.worship.statusMessage
            else
                root.statusMessage = "Song exported."
        }
    }

    Dialog {
        id: styleDialog
        title: "Song settings"
        modal: true
        standardButtons: Dialog.NoButton
        width: Math.min(380, root.hostWidth - 40)
        anchors.centerIn: Overlay.overlay
        background: Rectangle {
            radius: 8
            color: "#081A30"
            border.color: "#147CEF"
        }
        contentItem: ColumnLayout {
            spacing: 10
            Label {
                text: "Preview and Live lyric style"
                color: "#DCE7F4"
                font.pixelSize: 13
            }
            RowLayout {
                Label { text: "Font size (px)"; color: "#AFC0D2" }
                SpinBox {
                    id: styleFontSize
                    from: 20
                    to: 100
                    value: 50
                }
            }
            TextField {
                id: styleTextColor
                Layout.fillWidth: true
                placeholderText: "Text colour"
                color: "#C3CDD8"
                background: Rectangle {
                    radius: 5
                    color: "#111A27"
                    border.color: "#435267"
                }
            }
            TextField {
                id: styleBackgroundColor
                Layout.fillWidth: true
                placeholderText: "Background colour"
                color: "#C3CDD8"
                background: Rectangle {
                    radius: 5
                    color: "#111A27"
                    border.color: "#435267"
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                CursorButton {
                    text: "Done"
                    highlighted: true
                    onClicked: {
                        const updatedStyle = Object.assign({}, root.songStyle, {
                            "fontSize": styleFontSize.value,
                            "textColor": styleTextColor.text,
                            "backgroundColor": styleBackgroundColor.text,
                            "fontFamily": "Segoe UI",
                            "alignment": "Center"
                        })
                        if (root.selectedSongId.length > 0) {
                            if (!root.worship
                                    || !root.worship.saveSongStyle(
                                        root.selectedSongId, updatedStyle)) {
                                root.statusMessage = root.worship
                                        ? root.worship.statusMessage
                                        : "Song library is unavailable."
                                return
                            }
                        }
                        root.songStyle = updatedStyle
                        if (!root.applySongStyleToPreviewLayer(updatedStyle))
                            return
                        if (root.selectedSongId.length === 0)
                            root.statusMessage = "Song settings will be saved with the song."
                        styleDialog.close()
                    }
                }
            }
        }
    }

    Dialog {
        id: deleteConfirmation
        title: "Delete song"
        modal: true
        standardButtons: Dialog.NoButton
        width: Math.min(360, root.hostWidth - 40)
        anchors.centerIn: Overlay.overlay
        background: Rectangle {
            radius: 8
            color: "#081A30"
            border.color: "#147CEF"
        }
        contentItem: ColumnLayout {
            Label {
                Layout.fillWidth: true
                text: "Delete \"" + titleInput.text + "\"? This cannot be undone."
                wrapMode: Text.WordWrap
                color: "#DCE7F4"
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                CursorButton {
                    text: "Cancel"
                    onClicked: deleteConfirmation.close()
                }
                CursorButton {
                    text: "Delete"
                    onClicked: {
                        const deletedId = root.selectedSongId
                        if (root.worship.removeSong(deletedId)) {
                            root.selectedSongId = ""
                            root.startNewSong()
                            root.statusMessage = "Song deleted."
                        } else {
                            root.statusMessage = root.worship.statusMessage
                        }
                        deleteConfirmation.close()
                    }
                }
            }
        }
    }

    contentItem: ColumnLayout {
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 225
                Layout.minimumWidth: 185
                Layout.fillHeight: true
                radius: 6
                color: "#07182B"
                border.color: "#183A60"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 7
                    spacing: 6
                    TextField {
                        id: searchField
                        Layout.fillWidth: true
                        implicitHeight: 30
                        placeholderText: "⌕  Search songs by title..."
                        color: "#C3CDD8"
                        placeholderTextColor: "#73849A"
                        background: Rectangle {
                            radius: 5
                            color: "#0D1D30"
                            border.color: searchField.activeFocus ? "#1685FF" : "#27466A"
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Repeater {
                            model: ["All Songs", "Favorites", "Recent"]
                            delegate: CursorButton {
                                required property string modelData
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                implicitHeight: 26
                                font.pixelSize: 9
                                text: modelData === "All Songs" ? "▦ All Songs"
                                      : modelData === "Favorites" ? "★ Favorites"
                                                                   : "◷ Recent"
                                highlighted: root.filterMode === modelData
                                background: Rectangle {
                                    radius: 4
                                    color: root.filterMode === modelData ? "#0C54A3" : "#0B1C30"
                                    border.color: root.filterMode === modelData ? "#1685FF" : "#263E59"
                                }
                                onClicked: root.filterMode = modelData
                            }
                        }
                    }
                    ListView {
                        id: songList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 2
                        model: root.filteredSongs
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        delegate: Rectangle {
                            required property var modelData
                            width: songList.width
                            height: 28
                            radius: 4
                            color: root.selectedSongId === modelData.id ? "#0D54A3"
                                   : songMouse.containsMouse ? "#10253A" : "transparent"

                            MouseArea {
                                id: songMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.loadSong(modelData.id)
                            }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 5
                                spacing: 5
                                Text {
                                    text: "▤"
                                    color: "#DCE7F4"
                                    font.pixelSize: 13
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: modelData.title
                                    color: "#DCE7F4"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: root.favoriteSongIds.indexOf(modelData.id) >= 0 ? "★" : "☆"
                                    color: root.favoriteSongIds.indexOf(modelData.id) >= 0
                                           ? "#FFE342" : "#5D9BD8"
                                    font.pixelSize: 17
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: root.toggleFavorite(modelData.id)
                                    }
                                }
                            }
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        text: root.filteredSongs.length + " songs found"
                        color: "#8FA1B5"
                        font.pixelSize: 9
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.minimumWidth: 240
                Layout.fillHeight: true
                radius: 6
                color: "#07182B"
                border.color: "#183A60"
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        CursorButton {
                            text: "▶  Preview"
                            implicitWidth: 76
                            implicitHeight: 28
                            onClicked: {
                                root.setPreviewIndex(0)
                                previewTimer.start()
                            }
                        }
                        CursorButton {
                            text: "◀"
                            implicitWidth: 28
                            implicitHeight: 28
                            onClicked: {
                                previewTimer.stop()
                                root.setPreviewIndex(root.previewIndex - 1)
                            }
                        }
                        CursorButton {
                            text: "▶"
                            implicitWidth: 28
                            implicitHeight: 28
                            onClicked: {
                                previewTimer.stop()
                                root.setPreviewIndex(root.previewIndex + 1)
                            }
                        }
                        CursorButton {
                            text: "▣  Send to Preview"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 95
                            implicitHeight: 28
                            highlighted: true
                            enabled: stanzaModel.count > 0
                            onClicked: root.sendCurrentSongPreview()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 5
                        clip: true
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#09379E" }
                            GradientStop { position: 0.5; color: "#1749D8" }
                            GradientStop { position: 1.0; color: "#4A16C1" }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            width: parent.width * 0.28
                            height: parent.height * 0.8
                            radius: width / 2
                            color: "#4B66FF"
                            opacity: 0.18
                        }
                        Rectangle {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            width: parent.width * 0.25
                            height: parent.height * 0.72
                            radius: width / 2
                            color: "#B244FF"
                            opacity: 0.2
                        }
                        Rectangle {
                            id: previewTextBackground
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: parent.width * 0.76
                            property real availableTextHeight: Math.max(
                                0, parent.height - 58 - parent.height * 0.16 - 8)
                            property real candidateFontSize:
                                Math.max(8, Number(styleFontSize.value) || 50)
                            height: Math.min(
                                availableTextHeight,
                                Math.max(parent.height * 0.12,
                                         previewTextMeasurement.implicitHeight + 24))
                            y: 58 + Math.max(
                                0, (availableTextHeight - height) / 2)
                            color: styleBackgroundColor.text
                            clip: true

                            Text {
                                id: previewTextMeasurement
                                width: Math.max(0, previewTextBackground.width - 24)
                                text: root.previewText
                                      || "Select a song to preview lyrics"
                                visible: false
                                font.family: root.songStyle.fontFamily || "Montserrat"
                                font.pixelSize: previewTextBackground.candidateFontSize
                                font.weight: Font.Black
                                lineHeight: Math.max(
                                    0.8, Math.min(
                                        0.85,
                                        Number(root.songStyle.lineSpacing) || 0.85))
                                lineHeightMode: Text.ProportionalHeight
                                wrapMode: Text.WordWrap
                            }
                        }
                        Text {
                            anchors.top: parent.top
                            anchors.topMargin: 20
                            anchors.left: parent.left
                            anchors.right: parent.right
                            text: (titleInput.text || "Song title")
                                  + "  ·  " + (root.previewIndex + 1)
                                  + "/" + stanzaModel.count
                            color: "#FFE500"
                            font.pixelSize: Math.min(29, parent.width * 0.09)
                            font.weight: Font.Bold
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }
                        Text {
                            anchors.fill: previewTextBackground
                            anchors.margins: 12
                            text: root.previewText || "Select a song to preview lyrics"
                            color: styleTextColor.text
                            font.family: root.songStyle.fontFamily || "Montserrat"
                            font.pixelSize: previewTextBackground.candidateFontSize
                            font.weight: Font.Black
                            horizontalAlignment: root.songStyle.alignment === "Left"
                                                 ? Text.AlignLeft
                                                 : root.songStyle.alignment === "Right"
                                                   ? Text.AlignRight
                                                   : root.songStyle.alignment === "Justify"
                                                     ? Text.AlignJustify : Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            lineHeight: Math.max(
                                0.8, Math.min(
                                    0.85, Number(root.songStyle.lineSpacing) || 0.85))
                            lineHeightMode: Text.ProportionalHeight
                            wrapMode: Text.WordWrap
                            fontSizeMode: Text.Fit
                            minimumPixelSize: 8
                        }
                        Row {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: parent.height * 0.16
                            spacing: 0
                            Repeater {
                                model: 14
                                delegate: Item {
                                    required property int index
                                    width: parent.width / 14
                                    height: parent.height
                                    anchors.bottom: parent.bottom
                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 10 + (index % 3) * 2
                                        height: 18 + (index % 4) * 5
                                        radius: width / 2
                                        color: "#070A26"
                                    }
                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 0
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 22
                                        height: parent.height * 0.55
                                        radius: 8
                                        color: "#070A26"
                                    }
                                }
                            }
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        text: root.previewIndex + 1 + " / " + Math.max(1, stanzaModel.count)
                        color: "#AFC6E5"
                        font.pixelSize: 9
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 245
                Layout.minimumWidth: 195
                Layout.fillHeight: true
                radius: 6
                color: "#07182B"
                border.color: "#183A60"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 7
                    spacing: 5
                    Label {
                        text: "Title *"
                        color: "#D6E2F0"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                    TextField {
                        id: titleInput
                        Layout.fillWidth: true
                        implicitHeight: 29
                        enabled: root.editing
                        placeholderText: "Song title"
                        color: "#C3CDD8"
                        placeholderTextColor: "#73849A"
                        background: Rectangle {
                            radius: 5
                            color: "#0D1D30"
                            border.color: titleInput.activeFocus ? "#1685FF" : "#27466A"
                        }
                    }
                    Label {
                        text: "Stanzas *"
                        color: "#D6E2F0"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                    ListView {
                        id: stanzaList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 4
                        model: stanzaModel
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        delegate: Rectangle {
                            required property int index
                            required property string content
                            width: stanzaList.width
                            height: 68
                            radius: 5
                            color: "#0A1B2F"
                            border.color: "#25496D"

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 4
                                spacing: 3
                                TextArea {
                                    id: stanzaEditor
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    text: content
                                    enabled: root.editing
                                    placeholderText: "Enter stanza lyrics"
                                    wrapMode: TextEdit.Wrap
                                    selectByMouse: true
                                    color: "#C3CDD8"
                                    placeholderTextColor: "#73849A"
                                    font.pixelSize: 9
                                    background: Rectangle {
                                        color: "#0D1D30"
                                        radius: 4
                                        border.color: stanzaEditor.activeFocus
                                                       ? "#1685FF" : "#27466A"
                                    }
                                    onTextChanged: {
                                        if (text !== content)
                                            stanzaModel.setProperty(index, "content", text)
                                        if (index === root.previewIndex)
                                            root.updatePreviewText()
                                    }
                                }
                                ColumnLayout {
                                    spacing: 1
                                    CursorButton {
                                        text: "⌃"
                                        implicitWidth: 23
                                        implicitHeight: 19
                                        enabled: root.editing && index > 0
                                        onClicked: root.moveStanza(index, -1)
                                    }
                                    CursorButton {
                                        text: "⌄"
                                        implicitWidth: 23
                                        implicitHeight: 19
                                        enabled: root.editing && index + 1 < stanzaModel.count
                                        onClicked: root.moveStanza(index, 1)
                                    }
                                    CursorButton {
                                        text: "×"
                                        implicitWidth: 23
                                        implicitHeight: 19
                                        enabled: root.editing && stanzaModel.count > 1
                                        onClicked: {
                                            stanzaModel.remove(index)
                                            root.setPreviewIndex(Math.min(
                                                root.previewIndex, stanzaModel.count - 1))
                                        }
                                    }
                                }
                            }
                        }
                    }
                    CursorButton {
                        text: "＋  Add Stanza"
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: 105
                        implicitHeight: 27
                        enabled: root.editing
                        highlighted: true
                        onClicked: {
                            stanzaModel.append({ "content": "" })
                            root.setPreviewIndex(stanzaModel.count - 1)
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            CursorButton {
                text: "＋  New Song"
                implicitWidth: 128
                implicitHeight: 32
                highlighted: true
                background: Rectangle {
                    radius: 5
                    color: parent.down ? "#058A4B" : "#08A85A"
                    border.color: "#36D58A"
                }
                onClicked: root.startNewSong()
            }
            CursorButton {
                text: root.editing ? "Save Song" : "✎  Edit Song"
                implicitWidth: 128
                implicitHeight: 32
                enabled: root.editing || root.selectedSongId.length > 0
                onClicked: {
                    if (root.editing)
                        root.saveSong()
                    else
                        root.editing = true
                }
            }
            CursorButton {
                text: "▤  Delete Song"
                implicitWidth: 128
                implicitHeight: 32
                enabled: root.selectedSongId.length > 0
                onClicked: deleteConfirmation.open()
            }
            Label {
                Layout.fillWidth: true
                text: root.statusMessage
                color: "#9EABB9"
                font.pixelSize: 10
                elide: Text.ElideRight
            }
            CursorButton {
                text: "✕  Close"
                implicitWidth: 82
                implicitHeight: 32
                onClicked: root.close()
            }
        }
    }

    Timer {
        id: previewTimer
        interval: 2500
        repeat: true
        onTriggered: {
            if (root.previewIndex + 1 >= stanzaModel.count)
                stop()
            else
                root.setPreviewIndex(root.previewIndex + 1)
        }
    }

    onOpened: {
        if (stanzaModel.count === 0)
            startNewSong()
    }
    onClosed: previewTimer.stop()
}
