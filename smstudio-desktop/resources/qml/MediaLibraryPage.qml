import QtQuick
import QtQuick.Controls
import "components"
import QtQuick.Dialogs
import QtQuick.Layouts
import SMStudio.Video 1.0

Item {
    id: root

    property bool backgroundMode: false
    property string selectedMediaId: ""
    property int playlistRevision: 0
    property var mediaLibrary: appController.mediaLibrary
    property var backgroundPlayback: appController.backgroundPlayback
    property var graphics: appController.graphics

    function selectMedia(mediaId) {
        selectedMediaId = mediaId
    }

    Connections {
        target: mediaLibrary
        function onPlaylistItemsChanged() {
            root.playlistRevision++
        }
    }


    function mediaItem(mediaId) {
        return mediaLibrary.itemById(mediaId)
    }
    function displayPreview(mediaId) {
        selectedMediaId = mediaId
        backgroundPlayback.loadPreview(mediaId)
    }

    function takeToProgram(mediaId) {
        if (backgroundPlayback.loadProgram(mediaId))
            graphics.compositionMode = "Full-screen background"
    }

    function clearProgram() {
        backgroundPlayback.clearProgram()
        graphics.compositionMode = "Camera with graphics"
    }

    function formatTime(milliseconds) {
        const total = Math.max(0, Math.floor(milliseconds / 1000))
        return Math.floor(total / 60) + ":"
               + String(total % 60).padStart(2, "0")
    }

    Component.onCompleted: {
        mediaLibrary.visualOnly = backgroundMode
        if (backgroundMode)
            mediaLibrary.categoryFilter = "All"
    }
    onBackgroundModeChanged: {
        mediaLibrary.visualOnly = backgroundMode
        mediaLibrary.categoryFilter = "All"
    }
    Component.onDestruction: {
        if (backgroundMode)
            mediaLibrary.visualOnly = false
    }

    FileDialog {
        id: importDialog
        title: "Import media files"
        fileMode: FileDialog.OpenFiles
        nameFilters: [
            "Supported media (*.png *.jpg *.jpeg *.webp *.bmp *.mp4 *.mov *.mkv *.avi *.webm *.mp3 *.wav *.aac *.flac *.ogg)",
            "All files (*)"
        ]
        onAccepted: mediaLibrary.importFiles(
                        selectedFiles.map(function(file) { return file.toString() }),
                        categorySelector.currentText === "All"
                            ? (root.backgroundMode ? "Backgrounds" : "Imported media")
                            : categorySelector.currentText)
    }

    Dialog {
        id: createPlaylistDialog
        title: "Create playlist"
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        width: 340
        contentItem: TextField {
            id: playlistNameInput
            placeholderText: "Playlist name"
            selectByMouse: true
        }
        onAccepted: {
            if (mediaLibrary.createPlaylist(playlistNameInput.text)) {
                backgroundPlayback.autoAdvancePlaylist =
                        playlistNameInput.text.trim()
                playlistNameInput.clear()
            }
        }
    }

    Dialog {
        id: renameDialog
        title: "Rename media"
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        width: 340
        property string mediaId: ""
        contentItem: TextField {
            id: renameInput
            placeholderText: "Display name"
            selectByMouse: true
        }
        onOpened: renameInput.text = root.mediaItem(mediaId).displayName || ""
        onAccepted: mediaLibrary.renameItem(mediaId, renameInput.text)
    }

    Dialog {
        id: removeDialog
        title: "Remove media"
        modal: true
        standardButtons: Dialog.Yes | Dialog.No
        width: 390
        property string mediaId: ""
        contentItem: Label {
            text: "Remove this item and its imported copy from the library?"
            color: "#d9e0e7"
            wrapMode: Text.WordWrap
            padding: 18
        }
        onAccepted: {
            if (backgroundPlayback.programName === root.mediaItem(mediaId).displayName)
                root.clearProgram()
            mediaLibrary.removeItem(mediaId)
        }
    }

    DropArea {
        anchors.fill: parent
        z: 10
        keys: ["text/uri-list"]
        onDropped: function(drop) {
            const urls = drop.urls.map(function(url) { return url.toString() })
            if (urls.length > 0) {
                mediaLibrary.importFiles(urls, root.backgroundMode
                                         ? "Backgrounds" : "Imported media")
                drop.acceptProposedAction()
            }
        }
        Rectangle {
            anchors.fill: parent
            visible: parent.containsDrag
            color: "#3355d6be"
            border.color: "#55d6be"
            border.width: 2
            radius: 10
            Text {
                anchors.centerIn: parent
                text: "DROP MEDIA FILES TO IMPORT"
                color: "#f0f3f6"
                font.pixelSize: 16
                font.weight: Font.DemiBold
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: root.backgroundMode ? "Backgrounds & motion" : "Media library"
                color: "#f0f3f6"
                font.pixelSize: 20
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            TextField {
                id: searchField
                Layout.preferredWidth: 220
                placeholderText: "Search by filename"
                onTextChanged: mediaLibrary.searchText = text
            }
            CursorButton {
                text: "Import media"
                onClicked: importDialog.open()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            CursorComboBox {
                id: categorySelector
                Layout.preferredWidth: 190
                model: ["All"].concat(root.backgroundMode
                                      ? mediaLibrary.categories.filter(
                                            function(name) { return name !== "Audio" })
                                      : mediaLibrary.categories)
                currentIndex: Math.max(0, model.indexOf(mediaLibrary.categoryFilter))
                onActivated: mediaLibrary.categoryFilter = currentText
            }
            CursorComboBox {
                id: folderSelector
                Layout.preferredWidth: 160
                model: ["All folders"].concat(mediaLibrary.folderNames)
                onActivated: {
                    if (currentIndex === 0)
                        mediaLibrary.folderFilter = ""
                    else
                        mediaLibrary.folderFilter = currentText
                }
            }
            CursorCheckBox {
                text: "Favourites"
                checked: mediaLibrary.favoritesOnly
                onToggled: mediaLibrary.favoritesOnly = checked
            }
            CursorCheckBox {
                text: "Recently used"
                checked: mediaLibrary.recentOnly
                onToggled: mediaLibrary.recentOnly = checked
            }
            Item { Layout.fillWidth: true }
            Label {
                text: mediaLibrary.count + " ITEMS"
                color: "#84909e"
                font.pixelSize: 10
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 390
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "#10151b"
                    border.color: "#222b35"
                    radius: 8
                    clip: true

                    GridView {
                        id: mediaGrid
                        anchors.fill: parent
                        anchors.margins: 8
                        cellWidth: 220
                        cellHeight: 208
                        model: mediaLibrary
                        clip: true

                        delegate: Rectangle {
                            required property int index
                            Layout.fillWidth: true
                            width: 208
                            height: 198
                            radius: 7
                            color: model.mediaId === root.selectedMediaId
                                   ? "#1c3435" : "#151b23"
                            border.color: model.mediaId === root.selectedMediaId
                                          ? "#35766e" : "#27313b"

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 7
                                spacing: 4
                                Image {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 104
                                    source: model.thumbnailUrl
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    cache: true
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Label {
                                        Layout.fillWidth: true
                                        text: model.displayName
                                        color: "#e5eaf0"
                                        elide: Text.ElideRight
                                        font.pixelSize: 10
                                    }
                                    CursorToolButton {
                                        text: model.favorite ? "★" : "☆"
                                        onClicked: mediaLibrary.setFavorite(
                                                       model.mediaId, !model.favorite)
                                    }
                                }
                                Label {
                                    text: model.category + "  •  "
                                          + model.mediaType.toUpperCase()
                                          + (model.folder.length ? "  •  " + model.folder : "")
                                    color: "#788592"
                                    font.pixelSize: 8
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 3
                                    CursorButton {
                                        text: "Preview"
                                        Layout.fillWidth: true
                                        onClicked: root.displayPreview(model.mediaId)
                                    }
                                    CursorButton {
                                        text: root.backgroundMode ? "Take" : "Use as background"
                                        visible: model.mediaType !== "audio"
                                        Layout.fillWidth: true
                                        onClicked: {
                                            root.selectedMediaId = model.mediaId
                                            if (backgroundPlayback.previewName
                                                    !== model.displayName)
                                                backgroundPlayback.loadPreview(model.mediaId)
                                            Qt.callLater(function() {
                                                root.takeToProgram(model.mediaId)
                                            })
                                        }
                                    }
                                    CursorToolButton {
                                        text: "⋮"
                                        onClicked: itemMenu.popup()
                                        Menu {
                                            id: itemMenu
                                            CursorMenuItem {
                                                text: "Rename"
                                                onTriggered: {
                                                    renameDialog.mediaId = model.mediaId
                                                    renameDialog.open()
                                                }
                                            }
                                            CursorMenuItem {
                                                text: "Remove"
                                                onTriggered: {
                                                    removeDialog.mediaId = model.mediaId
                                                    removeDialog.open()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                z: -1
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectMedia(model.mediaId)
                            }
                        }

                        Label {
                            anchors.centerIn: parent
                            visible: mediaLibrary.count === 0
                            text: mediaLibrary.importing
                                  ? "Importing media in the background…"
                                  : "Drop files here or choose Import media."
                            color: "#768391"
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                }
                Label {
                    text: mediaLibrary.importing
                          ? "Importing media and generating thumbnails…"
                          : mediaLibrary.statusMessage
                    color: mediaLibrary.importing ? "#55d6be" : "#84909e"
                    font.pixelSize: 9
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.selectedMediaId.length > 0
                    CursorComboBox {
                        id: organizeCategory
                        Layout.preferredWidth: 155
                        model: mediaLibrary.categories
                        currentIndex: {
                            const item = root.mediaItem(root.selectedMediaId)
                            return Math.max(0, model.indexOf(item.category))
                        }
                    }
                    TextField {
                        id: organizeFolder
                        Layout.fillWidth: true
                        placeholderText: "Folder (optional)"
                        text: root.mediaItem(root.selectedMediaId).folder || ""
                    }
                    CursorButton {
                        text: "Organize"
                        onClicked: mediaLibrary.setCategory(
                                       root.selectedMediaId,
                                       organizeCategory.currentText,
                                       organizeFolder.text)
                    }
                }
                Label {
                    visible: mediaLibrary.statusMessage.length > 0
                             && mediaLibrary.statusMessage.indexOf("could not") >= 0
                    text: mediaLibrary.statusMessage
                    color: "#ef8c8c"
                    font.pixelSize: 9
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }

            ScrollView {
                Layout.preferredWidth: 330
                Layout.minimumWidth: 280
                Layout.fillHeight: true
                clip: true

                ColumnLayout {
                    width: parent.width
                    spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 222
                    color: "#07090c"
                    border.color: "#26303a"
                    radius: 8
                    clip: true

                    VideoFrameItem {
                        id: previewSurface
                        anchors.fill: parent
                        fillMode: VideoFrameItem.Fit
                        Component.onCompleted: {
                            if (backgroundPlayback.previewName.length > 0)
                                setFrame(backgroundPlayback.previewFrame)
                        }
                        Connections {
                            target: backgroundPlayback
                            function onPreviewFrameChanged() {
                                if (backgroundPlayback.previewName.length > 0)
                                    previewSurface.setFrame(backgroundPlayback.previewFrame)
                            }
                        }
                    }
                    Label {
                        anchors.centerIn: parent
                        visible: !previewSurface.sourceSize.width
                        text: "PREVIEW"
                        color: "#667482"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }

                Label {
                    text: backgroundPlayback.previewName || "No media prepared"
                    color: "#e5eaf0"
                    font.pixelSize: 12
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                RowLayout {
                    Layout.fillWidth: true
                    CursorButton {
                        text: "Play"
                        enabled: backgroundPlayback.previewMediaType !== ""
                                 && backgroundPlayback.previewMediaType !== "image"
                        onClicked: backgroundPlayback.playPreview()
                    }
                    CursorButton {
                        text: "Pause"
                        enabled: backgroundPlayback.previewState === "Playing"
                        onClicked: backgroundPlayback.pausePreview()
                    }
                    CursorButton {
                        text: "Stop"
                        enabled: backgroundPlayback.previewMediaType !== ""
                                 && backgroundPlayback.previewMediaType !== "image"
                        onClicked: backgroundPlayback.stopPreview()
                    }
                    CursorCheckBox {
                        text: "Loop"
                        checked: backgroundPlayback.previewLoop
                        enabled: backgroundPlayback.previewMediaType === "video"
                                 || backgroundPlayback.previewMediaType === "audio"
                        onToggled: backgroundPlayback.previewLoop = checked
                    }
                }
                Slider {
                    Layout.fillWidth: true
                    from: 0
                    to: Math.max(1, backgroundPlayback.previewDurationMs)
                    value: backgroundPlayback.previewPositionMs
                    enabled: backgroundPlayback.previewCanSeek
                    onMoved: backgroundPlayback.seekPreview(value)
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        text: root.formatTime(backgroundPlayback.previewPositionMs)
                              + " / " + root.formatTime(backgroundPlayback.previewDurationMs)
                        color: "#788592"
                        font.pixelSize: 9
                        Layout.fillWidth: true
                    }
                    CursorCheckBox {
                        text: "Mute"
                        checked: backgroundPlayback.previewMuted
                        onToggled: backgroundPlayback.previewMuted = checked
                    }
                    Slider {
                        Layout.preferredWidth: 88
                        from: 0
                        to: 1
                        value: backgroundPlayback.previewVolume
                        onMoved: backgroundPlayback.previewVolume = value
                    }
                }

                CursorButton {
                    text: "TAKE PREVIEW TO PROGRAM"
                    Layout.fillWidth: true
                    enabled: backgroundPlayback.previewName.length > 0
                             && backgroundPlayback.previewMediaType !== "audio"
                    onClicked: {
                        if (backgroundPlayback.takePreviewToProgram())
                            graphics.compositionMode = "Full-screen background"
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 155
                    Layout.minimumHeight: 155
                    color: "#11171e"
                    border.color: "#27313b"
                    radius: 8
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 5
                        Label {
                            text: "PROGRAM BACKGROUND"
                            color: "#55d6be"
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }
                        Label {
                            text: backgroundPlayback.programName || "No background on air"
                            color: "#e5eaf0"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            CursorButton {
                                text: backgroundPlayback.programState === "Playing"
                                      ? "Pause" : "Play"
                                enabled: backgroundPlayback.programMediaType === "video"
                                onClicked: backgroundPlayback.programState === "Playing"
                                           ? backgroundPlayback.pauseProgram()
                                           : backgroundPlayback.playProgram()
                            }
                            CursorButton {
                                text: "Stop"
                                enabled: backgroundPlayback.programMediaType === "video"
                                onClicked: backgroundPlayback.stopProgram()
                            }
                            CursorCheckBox {
                                text: "Loop"
                                checked: backgroundPlayback.programLoop
                                enabled: backgroundPlayback.programMediaType === "video"
                                onToggled: backgroundPlayback.programLoop = checked
                            }
                            CursorButton {
                                text: "Clear"
                                enabled: backgroundPlayback.programName.length > 0
                                onClicked: root.clearProgram()
                            }
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: 0
                            to: Math.max(1, backgroundPlayback.programDurationMs)
                            value: backgroundPlayback.programPositionMs
                            enabled: backgroundPlayback.programCanSeek
                            onMoved: backgroundPlayback.seekProgram(value)
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Label {
                                text: backgroundPlayback.programState
                                color: "#7f8a98"
                                font.pixelSize: 9
                                Layout.fillWidth: true
                            }
                            CursorCheckBox {
                                text: "Mute"
                                checked: backgroundPlayback.programMuted
                                enabled: backgroundPlayback.programMediaType === "video"
                                onToggled: backgroundPlayback.programMuted = checked
                            }
                            Slider {
                                Layout.preferredWidth: 80
                                from: 0
                                to: 1
                                value: backgroundPlayback.programVolume
                                enabled: backgroundPlayback.programMediaType === "video"
                                onMoved: backgroundPlayback.programVolume = value
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    CursorCheckBox {
                        text: "Auto-advance"
                        checked: backgroundPlayback.autoAdvance
                        enabled: mediaLibrary.playlistNames.length > 0
                        onToggled: backgroundPlayback.autoAdvance = checked
                    }
                    CursorComboBox {
                        Layout.fillWidth: true
                        model: mediaLibrary.playlistNames
                        currentIndex: model.indexOf(backgroundPlayback.autoAdvancePlaylist)
                        onActivated: backgroundPlayback.autoAdvancePlaylist = currentText
                    }
                    CursorToolButton {
                        text: "+"
                        ToolTip.visible: hovered
                        ToolTip.text: "Create playlist"
                        onClicked: createPlaylistDialog.open()
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    CursorButton {
                        text: "Add selected to playlist"
                        enabled: root.selectedMediaId.length > 0
                                 && backgroundPlayback.autoAdvancePlaylist.length > 0
                        Layout.fillWidth: true
                        onClicked: mediaLibrary.addToPlaylist(
                                       backgroundPlayback.autoAdvancePlaylist,
                                       root.selectedMediaId)
                    }
                    CursorButton {
                        text: "Manage"
                        enabled: backgroundPlayback.autoAdvancePlaylist.length > 0
                        onClicked: playlistMenu.popup()
                        Menu {
                            id: playlistMenu
                            CursorMenuItem {
                                text: "Rename playlist"
                                onTriggered: playlistRenameDialog.open()
                            }
                            CursorMenuItem {
                                text: "Remove playlist"
                                onTriggered: playlistRemoveDialog.open()
                            }
                        }
                    }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 75
                    clip: true
                    spacing: 2
                    model: {
                        root.playlistRevision
                        return mediaLibrary.playlistItems(
                                    backgroundPlayback.autoAdvancePlaylist)
                    }
                    delegate: RowLayout {
                        id: playlistEntry
                        required property string mediaId
                        required property string displayName
                        width: parent ? parent.width : 0
                        Label {
                            text: playlistEntry.displayName
                            color: "#87929e"
                            font.pixelSize: 9
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        CursorToolButton {
                            text: "×"
                            onClicked: mediaLibrary.removeFromPlaylist(
                                           backgroundPlayback.autoAdvancePlaylist,
                                           playlistEntry.mediaId)
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        text: "Transition"
                        color: "#87929e"
                        font.pixelSize: 9
                    }
                    Slider {
                        Layout.fillWidth: true
                        from: 0
                        to: 2000
                        stepSize: 100
                        value: backgroundPlayback.transitionDurationMs
                        onMoved: backgroundPlayback.transitionDurationMs = value
                    }
                    Label {
                        text: backgroundPlayback.transitionDurationMs + " ms"
                        color: "#87929e"
                        font.pixelSize: 9
                    }
                }
                Label {
                    text: backgroundPlayback.errorMessage
                    visible: text.length > 0
                    color: "#ef8c8c"
                    font.pixelSize: 9
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                }
            }
        }
    }

    Dialog {
        id: playlistRenameDialog
        title: "Rename playlist"
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        width: 340
        contentItem: TextField {
            id: playlistRenameInput
            placeholderText: "New playlist name"
        }
        onOpened: playlistRenameInput.text = backgroundPlayback.autoAdvancePlaylist
        onAccepted: {
            if (mediaLibrary.renamePlaylist(
                        backgroundPlayback.autoAdvancePlaylist,
                        playlistRenameInput.text))
                backgroundPlayback.autoAdvancePlaylist = playlistRenameInput.text.trim()
        }
    }

    Dialog {
        id: playlistRemoveDialog
        title: "Remove playlist"
        modal: true
        standardButtons: Dialog.Yes | Dialog.No
        width: 360
        contentItem: Label {
            text: "Remove playlist '" + backgroundPlayback.autoAdvancePlaylist + "'?"
            color: "#d9e0e7"
            padding: 18
        }
        onAccepted: {
            if (mediaLibrary.removePlaylist(backgroundPlayback.autoAdvancePlaylist))
                backgroundPlayback.autoAdvancePlaylist = ""
        }
    }
}
