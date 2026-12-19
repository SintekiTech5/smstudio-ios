import QtQuick
import QtQuick.Controls
import "components"
import QtQuick.Layouts

Item {
    id: root

    property var bible: appController.bible
    property var graphics: appController.graphics
    property var backgroundPlayback: appController.backgroundPlayback
    property var mediaLibrary: appController.mediaLibrary
    property var worship: appController.worship
    property var settings: null
    property string selectedSceneId: ""
    property string scriptureLayerId: ""
    property string previewMessage: ""
    property string activeStudioTab: "background"
    property var previewNavigation: ({})
    property var liveNavigation: ({})
    property string selectedTransition: "Cut"
    readonly property var transitionEffects: [
        "Cut", "Fade", "Fade to black", "Fade from black",
        "Dissolve", "Slide", "Wipe"
    ]

    onSelectedTransitionChanged: {
        if (root.settings
                && root.settings.value("studio/defaultTransition", "Cut")
                   !== root.selectedTransition
                && !root.settings.setValue("studio/defaultTransition",
                                           root.selectedTransition)) {
            root.previewMessage = "Could not save the selected transition."
        }
    }

    Component.onCompleted: {
        if (root.settings) {
            const configured = String(root.settings.value(
                                           "studio/defaultTransition", "Cut"))
            if (root.transitionEffects.indexOf(configured) >= 0)
                root.selectedTransition = configured
        }
    }

    Connections {
        target: root.settings
        function onSettingChanged(key, value) {
            if (key === "studio/defaultTransition"
                    && root.transitionEffects.indexOf(String(value)) >= 0)
                root.selectedTransition = String(value)
        }
    }

    function findBibleLayer() {
        for (let i = 0; i < graphics.layerCount; ++i) {
            const layer = graphics.layerAt(i)
            if (layer.layerType === "bibleVerse" && !layer.locked)
                return layer
        }
        return ({})
    }

    function removeDuplicateBibleLayers(keepId) {
        for (let i = graphics.layerCount - 1; i >= 0; --i) {
            const layer = graphics.layerAt(i)
            if (layer.layerType !== "bibleVerse" || layer.layerId === keepId)
                continue
            if (!graphics.removeLayer(layer.layerId)
                    && !graphics.setLayerVisibility(layer.layerId, false)) {
                previewMessage = graphics.errorMessage || "Could not replace the previous scripture."
                return false
            }
        }
        return true
    }

    function formattedScriptureText() {
        const text = bible.preparedText.trim()
        const reference = bible.preparedReference.trim()
        return reference.length > 0 ? text + "\n" + reference : text
    }

    function removeLayersOfType(layerType, keepId) {
        for (let i = graphics.layerCount - 1; i >= 0; --i) {
            const layer = graphics.layerAt(i)
            if (layer.layerType !== layerType || layer.layerId === keepId)
                continue
            if (!graphics.removeLayer(layer.layerId)
                    && !graphics.setLayerVisibility(layer.layerId, false)) {
                previewMessage = graphics.errorMessage || "Could not clear the selected overlay."
                return false
            }
        }
        return true
    }

    function preparePresentationOverlay(keepLayerId) {
        for (let i = graphics.layerCount - 1; i >= 0; --i) {
            const layer = graphics.layerAt(i)
            if ((layer.layerType !== "text" && layer.layerType !== "bibleVerse")
                    || layer.layerId === keepLayerId) {
                continue
            }
            if (!graphics.removeLayer(layer.layerId)
                    && !graphics.setLayerVisibility(layer.layerId, false)) {
                previewMessage = graphics.errorMessage
                        || "Could not replace the current text overlay."
                return false
            }
        }
        return true
    }

    function clearPreviewScreen() {
        if (!appController.scenes.clearPreviewScreen()) {
            previewMessage = graphics.errorMessage
                    || backgroundPlayback.errorMessage
                    || "Could not clear Preview."
            return
        }
        scriptureLayerId = ""
        root.previewNavigation = ({})
        previewMessage = "Preview cleared. Live program and ticker are unchanged."
    }

    function clearPreviewTicker() {
        if (!removeLayersOfType("ticker"))
            return
        appController.scenes.clearPreviewTickerOverlay()
        previewMessage = "Preview ticker cleared. Program stays on air until UPDATE LIVE."
    }

    function showBlankLive() {
        if (!worship.quickAction("black")) {
            previewMessage = "Could not send a blank screen to Live."
            return
        }
        root.liveNavigation = ({})
        previewMessage = "Live output is blank."
    }

    function clearPreviewTemplate() {
        if (!appController.scenes.clearPreviewTemplate()) {
            previewMessage = graphics.errorMessage
                    || "Could not clear the Preview template."
            return
        }
        previewMessage = "Preview template cleared. Saved templates are unchanged."
    }

    function updateLive() {
        if (!appController.scenes.take(root.selectedTransition, durationInput.value)) {
            previewMessage = "Could not update Live from Preview."
            return
        }
        const navigation = root.previewNavigation || ({})
        root.liveNavigation = navigation.kind === "song"
                || navigation.kind === "scripture"
                ? Object.assign({}, navigation) : ({})
        previewMessage = "Preview sent to Live."
    }

    function moveLiveSong(direction) {
        const navigation = root.liveNavigation
        if (navigation.kind !== "song" || (direction !== -1 && direction !== 1))
            return
        const nextIndex = navigation.slideIndex + direction
        if (nextIndex < 0 || nextIndex >= navigation.slideCount)
            return
        const song = root.worship.songs.find(function(item) {
            return item.id === navigation.songId
        })
        if (!song || !song.slides || !song.slides[nextIndex]) {
            previewMessage = "The next song stanza is unavailable."
            return
        }
        const content = String(song.slides[nextIndex].text || "").trim()
        if (!content.length) {
            previewMessage = "The selected stanza has no lyrics."
            return
        }
        if (!root.graphics.setLayerProperty(navigation.layerId, "content", content)
                || !appController.scenes.syncProgramLayer(navigation.layerId)) {
            previewMessage = root.graphics.errorMessage
                    || "Could not update the Live song stanza."
            return
        }
        root.liveNavigation = Object.assign({}, navigation, { "slideIndex": nextIndex })
        if (root.previewNavigation.layerId === navigation.layerId)
            root.previewNavigation = Object.assign({}, root.previewNavigation,
                                                   { "slideIndex": nextIndex })
    }

    function moveLiveScripture(direction) {
        const navigation = root.liveNavigation
        if (navigation.kind !== "scripture" || (direction !== -1 && direction !== 1))
            return
        let chapter = navigation.chapter
        let verse = navigation.verse
        if (!bible.openPassage(navigation.translationId, navigation.bookOrder,
                               chapter, verse, verse)) {
            previewMessage = bible.statusMessage || "Could not open the Live scripture passage."
            return
        }
        const currentVerseCount = bible.verseCount
        if (direction > 0) {
            if (verse < currentVerseCount) {
                verse += 1
            } else if (chapter < navigation.chapterCount) {
                chapter += 1
                verse = 1
            } else {
                return
            }
        } else if (verse > 1) {
            verse -= 1
        } else if (chapter > 1) {
            chapter -= 1
            if (!bible.openPassage(navigation.translationId, navigation.bookOrder,
                                   chapter, 1, 1)) {
                previewMessage = bible.statusMessage || "Could not open the previous chapter."
                return
            }
            verse = bible.verseCount
        } else {
            return
        }
        if (!bible.openPassage(navigation.translationId, navigation.bookOrder,
                               chapter, verse, verse)) {
            previewMessage = bible.statusMessage || "Could not open the Live scripture verse."
            return
        }
        if (!root.graphics.setLayerProperty(
                    navigation.layerId, "content", root.formattedScriptureText())
                || !appController.scenes.syncProgramLayer(navigation.layerId)) {
            previewMessage = root.graphics.errorMessage
                    || "Could not update the Live scripture verse."
            return
        }
        const updatedNavigation = Object.assign({}, navigation, {
            "chapter": chapter,
            "verse": verse,
            "verseCount": bible.verseCount,
            "reference": bible.preparedReference
        })
        root.liveNavigation = updatedNavigation
        if (root.previewNavigation.layerId === navigation.layerId)
            root.previewNavigation = Object.assign({}, updatedNavigation)
    }

    function transitionAccent(style) {
        if (style === "Cut")
            return "#35dbea"
        if (style === "Fade")
            return "#ff8ba5"
        if (style === "Fade to black")
            return "#8793a3"
        if (style === "Fade from black")
            return "#ff7853"
        if (style === "Dissolve")
            return "#c174f2"
        if (style === "Slide")
            return "#7589ff"
        return "#ff9947"
    }

    function addScriptureToPreview() {
        if (bible.preparedText.length === 0) {
            previewMessage = "Select a Bible passage first."
            return
        }
        let layer = scriptureLayerId.length > 0
                ? graphics.layerById(scriptureLayerId) : ({})
        if (!layer.layerId || layer.locked)
            layer = findBibleLayer()
        if (!layer.layerId)
            layer = graphics.applyTemplate("Bible verse")
        if (!layer.layerId) {
            previewMessage = graphics.errorMessage || "Could not add scripture to Preview."
            return
        }
        scriptureLayerId = layer.layerId
        if (!preparePresentationOverlay(scriptureLayerId))
            return
        if (!graphics.setLayerProperty(scriptureLayerId, "content", formattedScriptureText())
                || !graphics.setLayerProperty(scriptureLayerId, "subtitle", "")
                || !graphics.setLayerProperty(scriptureLayerId, "y", 0.62)
                || !graphics.setLayerProperty(scriptureLayerId, "height", 0.30)
                || !graphics.setLayerProperty(
                       scriptureLayerId, "fontSize", scriptureDialog.selectedFontSize)
                || !graphics.setLayerProperty(scriptureLayerId, "alignment", "Center")
                || !graphics.setLayerProperty(
                       scriptureLayerId, "textColor", scriptureDialog.selectedTextColor)
                || !graphics.setLayerProperty(
                       scriptureLayerId, "backgroundColor",
                       scriptureDialog.effectiveBackgroundColor.toString())) {
            previewMessage = graphics.errorMessage || "Could not update the scripture in Preview."
            return
        }
        if (!removeDuplicateBibleLayers(scriptureLayerId))
            return
        appController.scenes.clearPreviewScripture()
        appController.scenes.setPreviewCompositionMode("Camera with graphics")
        const selectedBook = bible.books.find(function(item) {
            return item.bookOrder === bible.selectedBookOrder
        })
        root.previewNavigation = {
            "kind": "scripture",
            "layerId": scriptureLayerId,
            "translationId": bible.selectedTranslationId,
            "bookOrder": bible.selectedBookOrder,
            "chapter": bible.selectedChapter,
            "verse": bible.selectedStartVerse,
            "verseCount": bible.verseCount,
            "chapterCount": selectedBook ? Number(selectedBook.chapterCount) : 0,
            "reference": bible.preparedReference
        }
        previewMessage = "Scripture added to Preview. Update Live when ready."
    }

    function syncBibleAppearance() {
        if (scriptureLayerId.length === 0)
            return
        if (!graphics.setLayerProperty(
                    scriptureLayerId, "fontSize", scriptureDialog.selectedFontSize)
                || !graphics.setLayerProperty(
                    scriptureLayerId, "textColor", scriptureDialog.selectedTextColor)
                || !graphics.setLayerProperty(
                    scriptureLayerId, "backgroundColor",
                    scriptureDialog.effectiveBackgroundColor.toString())
                || !appController.scenes.syncProgramLayer(scriptureLayerId)) {
            previewMessage = graphics.errorMessage || "Could not sync scripture styling."
        }
    }

    Connections {
        target: scriptureDialog
        function onSelectedFontSizeChanged() { root.syncBibleAppearance() }
        function onSelectedTextColorChanged() { root.syncBibleAppearance() }
        function onSelectedBackgroundColorChanged() { root.syncBibleAppearance() }
        function onSelectedBackgroundOpacityChanged() { root.syncBibleAppearance() }
    }

    ScriptureDialog {
        id: scriptureDialog
        bible: root.bible
        hostWidth: root.width
        hostHeight: root.height
        onPassageSelected: {
            root.activeStudioTab = "scripture"
            root.addScriptureToPreview()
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
        onBackgroundApplied: {
            root.activeStudioTab = "background"
            root.previewMessage = "Background added to Preview. Update Live when ready."
        }
    }

    AlertTickerDialog {
        id: tickerDialog
        worship: root.worship
        sceneManager: appController.scenes
        hostWidth: root.width
        hostHeight: root.height
    }

    SongLibraryDialog {
        id: songDialog
        worship: root.worship
        graphics: root.graphics
        sceneManager: appController.scenes
        workspace: root
        hostWidth: root.width
        hostHeight: root.height
        onSongSentToPreview: function(songId, title, slideIndex, slideCount, layerId) {
            root.activeStudioTab = "song"
            root.previewNavigation = {
                "kind": "song",
                "songId": songId,
                "title": title,
                "slideIndex": slideIndex,
                "slideCount": slideCount,
                "layerId": layerId
            }
            root.previewMessage = "Song added to Preview. Update Live when ready."
        }
    }

    TextOverlayDialog {
        id: textDialog
        graphics: root.graphics
        sceneManager: appController.scenes
        workspace: root
        hostWidth: root.width
        hostHeight: root.height
        onTextSentToPreview: function(layerId) {
            root.activeStudioTab = "text"
            root.previewNavigation = {
                "kind": "text",
                "layerId": layerId
            }
            root.previewMessage = "Text added to Preview. Update Live when ready."
        }
    }

    ScrollView {
        id: workspaceScroll
        anchors.fill: parent
        clip: true
        ScrollBar.vertical.policy: ScrollBar.AsNeeded

        ColumnLayout {
            id: workspaceContent
            width: workspaceScroll.availableWidth
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "BROADCAST"
                    color: "#dce8f3"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.2
                    Layout.fillWidth: true
                }
                Text {
                    text: appController.receiver.receivingVideo ? appController.receiver.resolution + "  •  " + appController.receiver.frameRate.toFixed(1) + " fps" : appController.receiver.status.toUpperCase()
                    color: appController.receiver.receivingVideo ? "#52dba9" : "#e9aa62"
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 410
                Layout.minimumHeight: 300
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 6
                    Text {
                        text: "PREVIEW  ·  " + appController.scenes.previewName.toUpperCase()
                        color: "#43d9e8"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: "#090e16"
                        radius: 6
                        border.width: 1
                        border.color: "#2cbfce"
                        clip: true
                        CompositionView {
                            anchors.fill: parent
                            composition: appController.programComposition
                            graphics: appController.graphics
                            sceneManager: appController.scenes
                            backgroundPlayback: appController.backgroundPlayback
                            bus: "preview"
                            fillMode: "Fill"
                        }
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.margins: 8
                            z: 5
                            visible: root.previewNavigation.kind === "song"
                            width: songBadgeText.implicitWidth + 16
                            height: 22
                            radius: 4
                            color: "#B8071B32"
                            border.color: "#368CFF"
                            Text {
                                id: songBadgeText
                                anchors.centerIn: parent
                                text: root.previewNavigation.kind === "song"
                                      ? root.previewNavigation.title + "  ·  "
                                        + (root.previewNavigation.slideIndex + 1)
                                        + "/" + root.previewNavigation.slideCount
                                      : ""
                                color: "#D8E9FF"
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                            }
                        }
                        Column {
                            anchors.centerIn: parent
                            spacing: 8
                            visible: !appController.receiver.receivingVideo
                                     && root.activeStudioTab !== "background"
                            Text {
                                text: "NO PROGRAM SIGNAL"
                                color: "#d2d8de"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Text {
                                text: "Waiting for Android Master video"
                                color: "#75818d"
                                font.pixelSize: 9
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                        }
                        CursorButton {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 12
                            z: 5
                            text: "UPDATE LIVE"
                            highlighted: true
                            implicitWidth: 100
                            implicitHeight: 34
                            enabled: !appController.transitions.active
                            onClicked: root.updateLive()
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 6
                    Text {
                        text: "LIVE PROGRAM  ·  " + appController.scenes.programName.toUpperCase()
                        color: "#ff5b70"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: "#090e16"
                        radius: 6
                        border.width: 1
                        border.color: "#ed4c65"
                        clip: true
                        CompositionView {
                            anchors.fill: parent
                            composition: appController.programComposition
                            graphics: appController.graphics
                            sceneManager: appController.scenes
                            backgroundPlayback: appController.backgroundPlayback
                            bus: "program"
                            fillMode: "Fill"
                        }
                        Rectangle {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 8
                            width: 58
                            height: 20
                            radius: 4
                            color: "#501722"
                            border.color: "#ed4c65"
                            Text {
                                anchors.centerIn: parent
                                text: "ON AIR"
                                color: "#ff687b"
                                font.pixelSize: 9
                                font.weight: Font.Bold
                            }
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 9
                            text: "FROZEN"
                            visible: appController.scenes.programFrozen
                            color: "#e9aa62"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                        }
                        Row {
                            id: liveNavigationControls
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.rightMargin: 8
                            anchors.bottomMargin: 8
                            width: 166
                            height: 30
                            visible: root.liveNavigation.kind === "song"
                                     || root.liveNavigation.kind === "scripture"
                            spacing: 6
                            z: 20
                            CursorButton {
                                text: "PREVIOUS"
                                width: 84
                                height: 30
                                highlighted: true
                                enabled: root.liveNavigation.kind === "song"
                                         ? root.liveNavigation.slideIndex > 0
                                         : root.liveNavigation.verse > 1
                                           || root.liveNavigation.chapter > 1
                                onClicked: root.liveNavigation.kind === "song"
                                           ? root.moveLiveSong(-1)
                                           : root.moveLiveScripture(-1)
                            }
                            CursorButton {
                                text: "NEXT"
                                width: 76
                                height: 30
                                highlighted: true
                                enabled: root.liveNavigation.kind === "song"
                                         ? root.liveNavigation.slideIndex + 1
                                           < root.liveNavigation.slideCount
                                         : root.liveNavigation.verse
                                           < root.liveNavigation.verseCount
                                           || root.liveNavigation.chapter
                                              < root.liveNavigation.chapterCount
                                onClicked: root.liveNavigation.kind === "song"
                                           ? root.moveLiveSong(1)
                                           : root.moveLiveScripture(1)
                            }
                        }
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                Layout.preferredHeight: childrenRect.height
                spacing: 14

                Text {
                    text: "TRANSITION"
                    color: "#87929e"
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    height: 28
                    verticalAlignment: Text.AlignVCenter
                }
                Repeater {
                    model: root.transitionEffects
                    delegate: CursorButton {
                        required property string modelData
                        text: modelData
                        checkable: true
                        checked: root.selectedTransition === modelData
                        implicitHeight: 24
                        implicitWidth: 82
                        font.pixelSize: 9
                        palette.buttonText: root.transitionAccent(modelData)
                        enabled: !appController.transitions.active
                        background: Rectangle {
                            radius: 4
                            color: parent.checked
                                   ? Qt.darker(parent.transitionAccent, 3)
                                   : "#131b27"
                            border.width: parent.checked ? 1.5 : 1
                            border.color: parent.transitionAccent
                        }
                        readonly property color transitionAccent: root.transitionAccent(modelData)
                        onClicked: root.selectedTransition = modelData
                    }
                }
                CursorButton {
                    text: "FREEZE"
                    checkable: true
                    checked: appController.scenes.programFrozen
                    implicitHeight: 24
                    implicitWidth: 82
                    font.pixelSize: 9
                    palette.buttonText: "#e9ae43"
                    background: Rectangle {
                        radius: 4
                        color: parent.checked ? "#382a0c" : "#1a1b1b"
                        border.color: "#d99b25"
                    }
                    onClicked: appController.scenes.setProgramFrozen(checked)
                }
                CursorButton {
                    text: "EMERGENCY"
                    implicitHeight: 24
                    implicitWidth: 100
                    font.pixelSize: 9
                    palette.buttonText: "#ff5d70"
                    background: Rectangle {
                        radius: 4
                        color: "#28151c"
                        border.color: "#d94458"
                    }
                    onClicked: appController.emergencyAction("alert")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 7
                Text {
                    text: "DURATION"
                    color: "#87929e"
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                }
                SpinBox {
                    id: durationInput
                    from: 0
                    to: 10000
                    stepSize: 100
                    value: 500
                    editable: true
                    Layout.preferredWidth: 100
                    textFromValue: function (value) {
                        return value + " ms";
                    }
                    valueFromText: function (text) {
                        return Number(text.replace(" ms", ""));
                    }
                }
                CursorButton {
                    text: "CLEAR SCREEN"
                    implicitWidth: 112
                    implicitHeight: 28
                    font.pixelSize: 9
                    onClicked: root.clearPreviewScreen()
                }
                CursorButton {
                    text: "CLEAR TICKER"
                    implicitWidth: 104
                    implicitHeight: 28
                    font.pixelSize: 9
                    onClicked: root.clearPreviewTicker()
                }
                CursorButton {
                    text: "SHOW BLANK"
                    implicitWidth: 98
                    implicitHeight: 28
                    font.pixelSize: 9
                    onClicked: root.showBlankLive()
                }
                CursorButton {
                    text: "CLEAR TEMPLATE"
                    implicitWidth: 122
                    implicitHeight: 28
                    font.pixelSize: 9
                    onClicked: root.clearPreviewTemplate()
                }
                Item {
                    Layout.fillWidth: true
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 5
                CursorButton {
                    text: "Camera"
                    highlighted: root.activeStudioTab === "camera"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitHeight: 38
                    onClicked: {
                        root.activeStudioTab = "camera"
                        root.previewNavigation = ({})
                        appController.scenes.setPreviewCompositionMode("Camera with graphics")
                    }
                }
                CursorButton {
                    text: "Background"
                    highlighted: root.activeStudioTab === "background"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitHeight: 38
                    onClicked: {
                        root.activeStudioTab = "background"
                        backgroundDialog.open()
                    }
                }
                CursorButton {
                    text: "Scripture"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitHeight: 38
                    onClicked: {
                        root.activeStudioTab = "scripture"
                        scriptureDialog.open()
                    }
                }
                CursorButton {
                    text: "Ticker"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitHeight: 38
                    onClicked: {
                        root.activeStudioTab = "ticker"
                        tickerDialog.open()
                    }
                }
                CursorButton {
                    text: "Song"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitHeight: 38
                    onClicked: {
                        root.activeStudioTab = "song"
                        songDialog.open()
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: root.previewMessage.length > 0
                text: root.previewMessage
                color: "#55d6be"
                font.pixelSize: 10
                elide: Text.ElideRight
            }

            ListView {
                id: sceneList
                Layout.fillWidth: true
                Layout.preferredHeight: 94
                orientation: ListView.Horizontal
                spacing: 8
                clip: true
                model: appController.scenes.scenes
                delegate: Rectangle {
                    width: 150
                    height: 88
                    radius: 6
                    color: root.selectedSceneId === modelData.id ? "#253b3c" : "#151b22"
                    border.color: root.selectedSceneId === modelData.id ? "#55d6be" : "#2b343e"
                    Image {
                        anchors.fill: parent
                        anchors.margins: 2
                        source: modelData.thumbnail || ""
                        fillMode: Image.PreserveAspectCrop
                        opacity: 0.72
                    }
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 26
                        color: "#cc0b1015"
                        Text {
                            anchors.centerIn: parent
                            text: modelData.name
                            color: "#f0f3f6"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                            width: parent.width - 10
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.selectedSceneId = modelData.id;
                        appController.scenes.loadScene(modelData.id);
                    }
                }
            }
        }
    }
}
