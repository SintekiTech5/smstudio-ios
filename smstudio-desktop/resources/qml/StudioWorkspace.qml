import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "components"

Item {
    id: root

    property var bible: appController.bible
    property var composition: appController.programComposition
    property var graphics: appController.graphics
    property var worship: appController.worship
    property var mediaLibrary: appController.mediaLibrary
    property var backgroundPlayback: appController.backgroundPlayback
    property string statusMessage: ""
    property string textLayerId: ""
    property string templateLayerId: ""
    property string lyricLayerId: ""
    property string bibleLayerId: ""
    property string songId: ""
    property string previewTranslationId: ""
    property int previewBookOrder: 0
    property int previewChapter: 0
    property int previewVerse: 0
    property int previewVerseCount: 0
    property int previewChapterCount: 0
    property bool previewBibleActive: false
    property bool lyricPreviewActive: false

    function setStatus(message) {
        statusMessage = message
        statusTimer.restart()
    }

    function formattedScriptureText() {
        const text = bible.preparedText.trim()
        const reference = bible.preparedReference.trim()
        return reference.length > 0 ? text + "\n" + reference : text
    }

    function removeDuplicateBibleLayers(keepId) {
        for (let i = graphics.layerCount - 1; i >= 0; --i) {
            const layer = graphics.layerAt(i)
            if (layer.layerType !== "bibleVerse" || layer.layerId === keepId)
                continue
            if (!graphics.removeLayer(layer.layerId)
                    && !graphics.setLayerVisibility(layer.layerId, false)) {
                setStatus(graphics.errorMessage || "Could not replace the previous scripture.")
                return false
            }
        }
        return true
    }

    function updatePreviewBibleLayer() {
        if (!graphics.setLayerProperty(bibleLayerId, "content", formattedScriptureText())
                || !graphics.setLayerProperty(bibleLayerId, "subtitle", "")
                || !graphics.setLayerProperty(
                       bibleLayerId, "fontSize", scriptureDialog.selectedFontSize)
                || !graphics.setLayerProperty(
                       bibleLayerId, "textColor", scriptureDialog.selectedTextColor)
                || !graphics.setLayerProperty(
                       bibleLayerId, "backgroundColor",
                       scriptureDialog.effectiveBackgroundColor.toString())) {
            setStatus(graphics.errorMessage || "Could not update the scripture in Preview.")
            return false
        }
        return removeDuplicateBibleLayers(bibleLayerId)
    }

    function syncBibleAppearance() {
        if (!previewBibleActive || bibleLayerId.length === 0)
            return
        if (!graphics.setLayerProperty(
                    bibleLayerId, "fontSize", scriptureDialog.selectedFontSize)
                || !graphics.setLayerProperty(
                    bibleLayerId, "textColor", scriptureDialog.selectedTextColor)
                || !graphics.setLayerProperty(
                    bibleLayerId, "backgroundColor",
                    scriptureDialog.effectiveBackgroundColor.toString())
                || !appController.scenes.syncProgramLayer(bibleLayerId)) {
            setStatus(graphics.errorMessage || "Could not sync scripture styling.")
        }
    }

    Connections {
        target: scriptureDialog
        function onSelectedFontSizeChanged() { root.syncBibleAppearance() }
        function onSelectedTextColorChanged() { root.syncBibleAppearance() }
        function onSelectedBackgroundColorChanged() { root.syncBibleAppearance() }
        function onSelectedBackgroundOpacityChanged() { root.syncBibleAppearance() }
    }

    function setScriptureInPreview() {
        if (bible.preparedText.length === 0)
            return false
        let layer = bibleLayerId.length > 0 ? graphics.layerById(bibleLayerId) : ({})
        if (!layer.layerId)
            layer = graphics.applyTemplate("Bible verse")
        if (!layer.layerId) {
            setStatus(graphics.errorMessage || "Could not add scripture to Preview.")
            return false
        }
        bibleLayerId = layer.layerId
        appController.scenes.clearPreviewScripture()
        if (!updatePreviewBibleLayer()
                || !graphics.setLayerProperty(bibleLayerId, "alignment", "Center")) {
            setStatus(graphics.errorMessage || "Could not update the scripture in Preview.")
            return false
        }
        previewTranslationId = bible.selectedTranslationId
        previewBookOrder = bible.selectedBookOrder
        previewChapter = bible.selectedChapter
        previewVerse = bible.selectedStartVerse
        previewVerseCount = bible.verseCount
        const book = bible.books.find(function(item) {
            return item.bookOrder === previewBookOrder
        })
        previewChapterCount = book ? Number(book.chapterCount) : 0
        previewBibleActive = true
        appController.scenes.setPreviewCompositionMode("Camera with graphics")
        setStatus("Scripture added to Preview. Update Live when ready.")
        return true
    }

    function movePreviewVerse(direction) {
        if (!previewBibleActive || (direction !== -1 && direction !== 1))
            return
        if (!bible.openPassage(previewTranslationId, previewBookOrder,
                               previewChapter, previewVerse, previewVerse)) {
            return
        }
        if (direction > 0) {
            if (previewVerse < bible.verseCount) {
                previewVerse += 1
            } else if (previewChapter < previewChapterCount) {
                previewChapter += 1
                previewVerse = 1
            } else {
                return
            }
        } else if (previewVerse > 1) {
            previewVerse -= 1
        } else if (previewChapter > 1) {
            previewChapter -= 1
            if (!bible.openPassage(previewTranslationId, previewBookOrder,
                                   previewChapter, 1, 1)) {
                return
            }
            previewVerse = bible.verseCount
        } else {
            return
        }
        if (bible.openPassage(previewTranslationId, previewBookOrder,
                              previewChapter, previewVerse, previewVerse)) {
            previewVerseCount = bible.verseCount
            updatePreviewBibleLayer()
        }
    }

    function addTextToPreview() {
        const content = textInput.text.trim()
        if (content.length === 0)
            return
        let layer = textLayerId.length > 0 ? graphics.layerById(textLayerId) : ({})
        if (!layer.layerId)
            layer = graphics.addLayer("text")
        if (!layer.layerId)
            return
        textLayerId = layer.layerId
        graphics.setLayerProperty(textLayerId, "content", content)
        appController.scenes.setPreviewCompositionMode("Camera with graphics")
        textDialog.close()
        setStatus("Text added to Preview. Update Live when ready.")
    }

    function addGraphicToPreview(url) {
        const layer = graphics.addImageLayer(url)
        if (!layer.layerId)
            return
        appController.scenes.setPreviewCompositionMode("Camera with graphics")
        setStatus("Graphic added to Preview. Update Live when ready.")
    }

    function addSelectedTemplate() {
        if (templateSelector.currentText.length === 0)
            return
        const layer = graphics.applyTemplate(templateSelector.currentText)
        if (!layer.layerId)
            return
        templateLayerId = layer.layerId
        if (templateText.text.trim().length > 0)
            graphics.setLayerProperty(templateLayerId, "content", templateText.text)
        appController.scenes.setPreviewCompositionMode("Camera with graphics")
        setStatus("Template added to Preview. Update Live when ready.")
    }

    function saveCustomizedTemplate() {
        if (templateLayerId.length === 0 || templateName.text.trim().length === 0)
            return
        if (graphics.saveTemplate(templateName.text, templateLayerId)) {
            setStatus("Customized template saved.")
            templateName.clear()
        }
    }

    function loadSong(id) {
        const song = worship.songs.find(function(item) {
            return item.id === id
        })
        if (!song || !worship.selectSong(id))
            return
        songId = id
        songTitle.text = song.title
        songLyrics.text = (song.slides || []).map(function(slide) {
            return (slide.label && !/^Slide\s+\d+$/i.test(slide.label)
                    ? slide.label + "\n" : "") + slide.text
        }).join("\n\n")
    }

    function saveSong() {
        const savedId = worship.saveSong(songId, songTitle.text, songLyrics.text, ({}))
        if (savedId.length === 0)
            return
        songId = savedId
        setStatus("Song saved.")
    }

    function addLyricsSlideToPreview() {
        if (songId.length === 0) {
            setStatus("Save or select a song first.")
            return
        }
        if (!worship.selectSong(songId) || worship.lyricSlideText.length === 0)
            return
        let layer = lyricLayerId.length > 0 ? graphics.layerById(lyricLayerId) : ({})
        if (!layer.layerId)
            layer = graphics.addLayer("text")
        if (!layer.layerId)
            return
        lyricLayerId = layer.layerId
        lyricPreviewActive = true
        graphics.setLayerProperty(lyricLayerId, "content", worship.lyricSlideText)
        graphics.setLayerProperty(lyricLayerId, "x", 0.12)
        graphics.setLayerProperty(lyricLayerId, "y", 0.28)
        graphics.setLayerProperty(lyricLayerId, "width", 0.76)
        graphics.setLayerProperty(lyricLayerId, "height", 0.44)
        graphics.setLayerProperty(lyricLayerId, "fontSize", 44)
        graphics.setLayerProperty(lyricLayerId, "alignment", "Center")
        graphics.setLayerProperty(lyricLayerId, "backgroundColor", "#00000000")
        appController.scenes.setPreviewCompositionMode("Camera with graphics")
        setStatus("Lyric slide added to Preview. Update Live when ready.")
    }

    function updateLive() {
        composition.clearScripture()
        composition.clearPresentationCard()
        if (appController.scenes.take("Dissolve", 350)) {
            previewBibleActive = false
            setStatus("Preview sent to Live.")
        }
    }

    Connections {
        target: worship
        function onLyricsChanged() {
            if (root.lyricPreviewActive && root.lyricLayerId.length > 0)
                graphics.setLayerProperty(root.lyricLayerId, "content",
                                          worship.lyricSlideText)
        }
    }

    FileDialog {
        id: graphicFileDialog
        title: "Add an image or logo to Preview"
        nameFilters: ["Images and videos (*.png *.jpg *.jpeg *.webp *.bmp *.mp4 *.mov *.mkv *.avi)"]
        onAccepted: root.addGraphicToPreview(selectedFile.toString())
    }

    FileDialog {
        id: lyricsFileDialog
        title: "Import song lyrics"
        nameFilters: ["Text files (*.txt)", "All files (*)"]
        onAccepted: {
            songLyrics.text = worship.importLyrics(selectedFile.toString())
            songId = ""
        }
    }

    Timer {
        id: statusTimer
        interval: 5000
        repeat: false
        onTriggered: root.statusMessage = ""
    }

    ScriptureDialog {
        id: scriptureDialog
        bible: root.bible
        hostWidth: root.width
        hostHeight: root.height
        onPassageSelected: root.setScriptureInPreview()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Label {
                text: "Studio"
                color: "#f0f3f6"
                font.pixelSize: 22
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            Label {
                text: appController.receiver.receivingVideo
                      ? appController.receiver.resolution + "  " + appController.receiver.frameRate.toFixed(1) + " fps"
                      : appController.receiver.status.toUpperCase()
                color: appController.receiver.receivingVideo ? "#55d6be" : "#e9aa62"
                font.pixelSize: 10
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 230
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 5
                Label {
                    text: "PREVIEW"
                    color: "#e9aa62"
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "#07090c"
                    radius: 7
                    border.color: "#49371f"
                    clip: true
                    CompositionView {
                        anchors.fill: parent
                        composition: root.composition
                        graphics: root.graphics
                        sceneManager: appController.scenes
                        backgroundPlayback: root.backgroundPlayback
                        bus: "preview"
                        fillMode: "Fit"
                    }
                    CursorButton {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        text: "UPDATE LIVE"
                        highlighted: true
                        enabled: !appController.transitions.active
                        onClicked: root.updateLive()
                    }
                    Label {
                        anchors.centerIn: parent
                        visible: !appController.receiver.receivingVideo
                                 && !root.backgroundPlayback.previewMediaId
                        text: "Waiting for camera or background"
                        color: "#88929e"
                        font.pixelSize: 11
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 5
                Label {
                    text: "LIVE PROGRAM"
                    color: "#ee9292"
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "#07090c"
                    radius: 7
                    border.color: "#49272b"
                    clip: true
                    CompositionView {
                        anchors.fill: parent
                        composition: root.composition
                        graphics: root.graphics
                        sceneManager: appController.scenes
                        backgroundPlayback: root.backgroundPlayback
                        bus: "program"
                        fillMode: "Fit"
                    }
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            Layout.preferredHeight: childrenRect.height
            spacing: 6

            CursorButton {
                text: "Scripture"
                onClicked: scriptureDialog.open()
            }
            CursorButton {
                text: "Lyrics"
                onClicked: lyricsDialog.open()
            }
            CursorButton {
                text: "Text"
                onClicked: {
                    const layer = root.textLayerId.length > 0
                                  ? graphics.layerById(root.textLayerId) : ({})
                    textInput.text = layer.content || ""
                    textDialog.open()
                }
            }
            CursorButton {
                text: "Graphic"
                onClicked: graphicFileDialog.open()
            }
            CursorButton {
                text: "Background"
                onClicked: backgroundDialog.open()
            }
            CursorButton {
                text: "Ticker"
                onClicked: tickerDialog.open()
            }
            CursorButton {
                text: "Templates"
                onClicked: templateDialog.open()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.previewBibleActive
            Label {
            text: "PREVIEW SCRIPTURE  ·  " + bible.preparedReference
                color: "#aeb8c3"
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            CursorButton {
                text: "Previous verse"
            enabled: root.previewVerse > 1 || root.previewChapter > 1
            onClicked: root.movePreviewVerse(-1)
            }
            CursorButton {
                text: "Next verse"
            enabled: root.previewVerse < root.previewVerseCount
                     || root.previewChapter < root.previewChapterCount
            onClicked: root.movePreviewVerse(1)
            }
        }

        Label {
            Layout.fillWidth: true
            visible: root.statusMessage.length > 0
            text: root.statusMessage
            color: "#55d6be"
            font.pixelSize: 10
            elide: Text.ElideRight
        }
    }

    Dialog {
        id: lyricsDialog
        title: "Song lyrics"
        modal: true
        standardButtons: Dialog.NoButton
        width: Math.min(650, root.width - 24)
        height: Math.min(620, root.height - 24)
        anchors.centerIn: Overlay.overlay
        contentItem: ColumnLayout {
            spacing: 8
            CursorComboBox {
                Layout.fillWidth: true
                model: worship.songs
                textRole: "title"
                valueRole: "id"
                onActivated: root.loadSong(currentValue)
            }
            TextField {
                id: songTitle
                Layout.fillWidth: true
                placeholderText: "Song title"
            }
            TextArea {
                id: songLyrics
                Layout.fillWidth: true
                Layout.fillHeight: true
                placeholderText: "Enter lyrics. Separate slides with a blank line."
                wrapMode: TextEdit.Wrap
                selectByMouse: true
            }
            RowLayout {
                Layout.fillWidth: true
                CursorButton {
                    text: "Import"
                    onClicked: lyricsFileDialog.open()
                }
                CursorButton {
                    text: "Previous slide"
                    enabled: worship.lyricSlideIndex > 0
                    onClicked: worship.moveLyricSlide(-1)
                }
                CursorButton {
                    text: "Next slide"
                    enabled: worship.lyricSlideIndex + 1 < worship.lyricSlideCount
                    onClicked: worship.moveLyricSlide(1)
                }
                Item { Layout.fillWidth: true }
                CursorButton {
                    text: "Save song"
                    enabled: songTitle.text.trim().length > 0
                             && songLyrics.text.trim().length > 0
                    onClicked: root.saveSong()
                }
                CursorButton {
                    text: "Add slide to Preview"
                    highlighted: true
                    enabled: root.songId.length > 0
                    onClicked: root.addLyricsSlideToPreview()
                }
            }
        }
    }

    Dialog {
        id: textDialog
        title: "Preview text"
        modal: true
        standardButtons: Dialog.NoButton
        width: Math.min(520, root.width - 24)
        anchors.centerIn: Overlay.overlay
        contentItem: ColumnLayout {
            TextArea {
                id: textInput
                Layout.fillWidth: true
                Layout.preferredHeight: 150
                placeholderText: "Text to show over the camera"
                wrapMode: TextEdit.Wrap
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                CursorButton {
                    text: "Add to Preview"
                    highlighted: true
                    onClicked: root.addTextToPreview()
                }
            }
        }
    }

    AlertTickerDialog {
        id: tickerDialog
        worship: root.worship
        sceneManager: appController.scenes
        hostWidth: root.width
        hostHeight: root.height
    }

    Dialog {
        id: templateDialog
        title: "Animated program templates"
        modal: true
        standardButtons: Dialog.NoButton
        width: Math.min(560, root.width - 24)
        anchors.centerIn: Overlay.overlay
        contentItem: ColumnLayout {
            Label {
                Layout.fillWidth: true
                text: "Choose a built-in template, change its text, then add it to Preview."
                color: "#9aa7b3"
                wrapMode: Text.WordWrap
            }
            CursorComboBox {
                id: templateSelector
                Layout.fillWidth: true
                model: graphics.templateNames
            }
            TextField {
                id: templateText
                Layout.fillWidth: true
                placeholderText: "Customize template text"
            }
            TextField {
                id: templateName
                Layout.fillWidth: true
                placeholderText: "Save this as a reusable template"
            }
            RowLayout {
                Layout.fillWidth: true
                CursorButton {
                    text: "Add to Preview"
                    highlighted: true
                    onClicked: root.addSelectedTemplate()
                }
                CursorButton {
                    text: "Save customized"
                    enabled: root.templateLayerId.length > 0
                             && templateName.text.trim().length > 0
                    onClicked: root.saveCustomizedTemplate()
                }
            }
        }
    }

    BackgroundChooserDialog {
        id: backgroundDialog
        mediaLibrary: root.mediaLibrary
        backgroundPlayback: root.backgroundPlayback
        graphics: root.graphics
        sceneManager: appController.scenes
        hostWidth: root.width
        hostHeight: root.height
        onBackgroundApplied: root.setStatus(
                                 "Background added to Preview. Update Live when ready.")
    }
}
