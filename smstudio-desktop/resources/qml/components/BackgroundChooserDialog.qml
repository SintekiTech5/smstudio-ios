import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

Dialog {
    id: root

    property var mediaLibrary: null
    property var backgroundPlayback: null
    property var graphics: null
    property var sceneManager: null
    property real hostWidth: 900
    property real hostHeight: 650
    property int catalogRevision: 0
    property int localCatalogRevision: 0
    property int currentTab: 0
    property string selectedMediaId: ""
    property string selectedVideoId: ""
    property string selectedColor: "#081321"
    property var selectedGradient: ({})
    property var customGradients: []
    property string customGradientTarget: ""
    property string pendingDeleteMediaId: ""
    property string pendingDeleteMediaName: ""
    property string errorMessage: ""
    readonly property var colorOptions: [
        { name: "Midnight", startColor: "#081321", endColor: "" },
        { name: "Deep blue", startColor: "#092B58", endColor: "" },
        { name: "Ocean", startColor: "#075A78", endColor: "" },
        { name: "Slate", startColor: "#293746", endColor: "" },
        { name: "Charcoal", startColor: "#171C24", endColor: "" },
        { name: "Gold", startColor: "#73531D", endColor: "" },
        { name: "Sunrise", startColor: "#FF512F", endColor: "#F09819",
            orientation: "Horizontal" },
        { name: "Ocean glow", startColor: "#00C6FF", endColor: "#0072FF",
            orientation: "Vertical" },
        { name: "Violet", startColor: "#7F00FF", endColor: "#E100FF",
            orientation: "Horizontal" },
        { name: "Forest", startColor: "#134E5E", endColor: "#71B280",
            orientation: "Vertical" }
    ]
    readonly property var selectedMedia: {
        const items = mediaItems("")
        const selectedId = currentTab === 1 ? selectedVideoId : selectedMediaId
        return items.find(function(item) {
            return item.mediaId === selectedId
        }) || ({})
    }

    signal backgroundApplied()

    title: "Choose Background"
    modal: true
    standardButtons: Dialog.NoButton
    width: Math.min(720, Math.max(500, hostWidth - 24))
    height: Math.min(480, Math.max(420, hostHeight - 24))
    anchors.centerIn: Overlay.overlay
    padding: 10

    background: Rectangle {
        radius: 11
        color: "#061426"
        border.width: 1
        border.color: "#2871B6"
    }

    header: Rectangle {
        implicitHeight: 54
        color: "#07172B"
        border.color: "#15599A"
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 10
            Label {
                text: "▣"
                color: "#E8F4FF"
                font.pixelSize: 24
            }
            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 30
                color: "#48617C"
            }
            ColumnLayout {
                spacing: 1
                Label {
                    text: root.title
                    color: "#F0F5FB"
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                }
                Label {
                    text: "Select an image or video background for Preview. It will not go live until you click UPDATE LIVE."
                    color: "#BDCAD7"
                    font.pixelSize: 9
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
            Item { Layout.fillWidth: true }
            CursorButton {
                text: "✕"
                implicitWidth: 32
                implicitHeight: 30
                onClicked: root.close()
            }
        }
    }

    function mediaItems(kind) {
        catalogRevision
        localCatalogRevision
        if (!mediaLibrary)
            return []
        return mediaLibrary.items().filter(function(item) {
            if (kind.length === 0)
                return item.mediaType === "image" || item.mediaType === "video"
            return item.mediaType === kind
        })
    }

    function selectColorOption(option) {
        selectedColor = option.startColor
        selectedGradient = option.endColor.length > 0
                ? {
                    enabled: true,
                    startColor: option.startColor,
                    endColor: option.endColor,
                    orientation: option.orientation || "Vertical",
                    name: option.name
                } : ({})
        errorMessage = ""
    }

    function chooseMedia(kind, mediaId) {
        const item = mediaItems(kind).find(function(candidate) {
            return candidate.mediaId === mediaId
        })
        if (!item || !backgroundPlayback || !sceneManager) {
            errorMessage = "Select an available background first."
            return
        }
        if (!backgroundPlayback.loadPreview(mediaId)) {
            errorMessage = backgroundPlayback.errorMessage
                    || "Could not load the selected background."
            return
        }
        if (item.mediaType === "video")
            backgroundPlayback.playPreview()
        if (!sceneManager.setPreviewCompositionMode("Full-screen background")) {
            errorMessage = "Could not set the selected background in Preview."
            return
        }
        if (mediaLibrary)
            mediaLibrary.markRecentlyUsed(mediaId)
        errorMessage = ""
        close()
        backgroundApplied()
    }

    function chooseColor(color) {
        if (!graphics || !sceneManager) {
            errorMessage = "Background controls are unavailable."
            return
        }
        if (!sceneManager.setPreviewBackgroundColor(color)) {
            errorMessage = graphics.errorMessage
                    || "Could not set the selected background colour."
            return
        }
        if (backgroundPlayback)
            backgroundPlayback.clearPreview()
        if (!sceneManager.setPreviewCompositionMode("Full-screen background")) {
            errorMessage = "Could not set the selected background in Preview."
            return
        }
        errorMessage = ""
        close()
        backgroundApplied()
    }

    function chooseGradient(gradient) {
        if (!graphics || !sceneManager) {
            errorMessage = "Background controls are unavailable."
            return
        }
        if (!sceneManager.setPreviewBackgroundGradient(
                    gradient.startColor, gradient.endColor, gradient.orientation)) {
            errorMessage = graphics.errorMessage
                    || "Could not set the selected background gradient."
            return
        }
        if (backgroundPlayback)
            backgroundPlayback.clearPreview()
        if (!sceneManager.setPreviewCompositionMode("Full-screen background")) {
            errorMessage = "Could not set the selected background in Preview."
            return
        }
        errorMessage = ""
        close()
        backgroundApplied()
    }

    function useBackgroundType(tab) {
        if (tab === 2) {
            if (selectedGradient.enabled)
                chooseGradient(selectedGradient)
            else
                chooseColor(selectedColor)
            return
        }
        if (tab === 0)
            chooseMedia("image", selectedMediaId)
        else if (tab === 1)
            chooseMedia("video", selectedVideoId)
    }

    function addCustomGradient() {
        const gradient = {
            name: "Custom gradient " + (customGradients.length + 1),
            startColor: gradientStartColor.text.trim(),
            endColor: gradientEndColor.text.trim(),
            orientation: gradientOrientation.currentText,
            enabled: true
        }
        const validHex = /^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/
        if (!validHex.test(gradient.startColor) || !validHex.test(gradient.endColor)) {
            errorMessage = "Enter valid colours for both gradient stops."
            return
        }
        customGradients = customGradients.concat([gradient])
        selectedColor = gradient.startColor
        selectedGradient = gradient
        errorMessage = ""
        customGradientDialog.close()
    }

    function requestDeleteMedia(mediaId, displayName) {
        pendingDeleteMediaId = mediaId
        pendingDeleteMediaName = displayName
        deleteMediaDialog.open()
    }

    function deletePendingMedia() {
        if (!mediaLibrary || pendingDeleteMediaId.length === 0) {
            errorMessage = "The selected background image is no longer available."
            return
        }
        const mediaId = pendingDeleteMediaId
        if (!mediaLibrary.removeItem(mediaId)) {
            errorMessage = mediaLibrary.statusMessage
                    || "Could not delete the selected background image."
            pendingDeleteMediaId = ""
            pendingDeleteMediaName = ""
            return
        }
        if (selectedMediaId === mediaId)
            selectedMediaId = ""
        pendingDeleteMediaId = ""
        pendingDeleteMediaName = ""
        errorMessage = ""
    }

    onOpened: {
        currentTab = 0
        const previewId = backgroundPlayback ? backgroundPlayback.previewMediaId : ""
        const previewType = backgroundPlayback ? backgroundPlayback.previewMediaType : ""
        selectedMediaId = previewType === "image" ? previewId : ""
        selectedVideoId = previewType === "video" ? previewId : ""
        selectedColor = graphics ? graphics.backgroundColor : "#081321"
        selectedGradient = graphics ? graphics.backgroundGradient : ({})
        errorMessage = ""
        const images = mediaItems("image")
        if (selectedMediaId.length === 0 && images.length > 0)
            selectedMediaId = images[0].mediaId
    }

    ColorDialog {
        id: customColorDialog
        title: "Choose colour"
        onAccepted: {
            if (root.customGradientTarget === "start")
                gradientStartColor.text = selectedColor.toString()
            else if (root.customGradientTarget === "end")
                gradientEndColor.text = selectedColor.toString()
            else {
                root.selectedColor = selectedColor.toString()
                root.selectedGradient = ({})
            }
        }
    }

    Dialog {
        id: deleteMediaDialog
        title: "Delete background image?"
        modal: true
        standardButtons: Dialog.NoButton
        width: Math.min(390, root.hostWidth - 32)
        anchors.centerIn: Overlay.overlay
        background: Rectangle {
            radius: 9
            color: "#071426"
            border.color: "#9E3B4A"
        }
        contentItem: ColumnLayout {
            spacing: 10
            Label {
                Layout.fillWidth: true
                text: "Delete \"" + root.pendingDeleteMediaName
                      + "\" from the Media Library? This also removes its stored file."
                color: "#DCE7F2"
                wrapMode: Text.WordWrap
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                CursorButton {
                    text: "Cancel"
                    onClicked: deleteMediaDialog.close()
                }
                CursorButton {
                    text: "Delete"
                    highlighted: true
                    onClicked: {
                        deleteMediaDialog.close()
                        root.deletePendingMedia()
                    }
                }
            }
        }
    }

    Dialog {
        id: customGradientDialog
        title: "Create a gradient"
        modal: true
        standardButtons: Dialog.NoButton
        width: Math.min(420, root.hostWidth - 32)
        anchors.centerIn: Overlay.overlay
        background: Rectangle {
            radius: 9
            color: "#071426"
            border.color: "#2871B6"
        }
        contentItem: ColumnLayout {
            spacing: 10
            Label {
                text: "Choose two gradient colours and an orientation."
                color: "#DCE7F2"
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            RowLayout {
                Layout.fillWidth: true
                TextField {
                    id: gradientStartColor
                    text: "#081321"
                    Layout.fillWidth: true
                    placeholderText: "Start colour"
                }
                CursorButton {
                    text: "Pick"
                    onClicked: {
                        root.customGradientTarget = "start"
                        customColorDialog.selectedColor = gradientStartColor.text
                        customColorDialog.open()
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                TextField {
                    id: gradientEndColor
                    text: "#1685FF"
                    Layout.fillWidth: true
                    placeholderText: "End colour"
                }
                CursorButton {
                    text: "Pick"
                    onClicked: {
                        root.customGradientTarget = "end"
                        customColorDialog.selectedColor = gradientEndColor.text
                        customColorDialog.open()
                    }
                }
            }
            CursorComboBox {
                id: gradientOrientation
                Layout.fillWidth: true
                model: ["Vertical", "Horizontal"]
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                CursorButton {
                    text: "Cancel"
                    onClicked: customGradientDialog.close()
                }
                CursorButton {
                    text: "Add gradient"
                    highlighted: true
                    onClicked: root.addCustomGradient()
                }
            }
        }
    }

    FileDialog {
        id: importDialog
        title: "Import background media"
        fileMode: FileDialog.OpenFiles
        nameFilters: [
            "Images and videos (*.png *.jpg *.jpeg *.webp *.bmp *.mp4 *.mov *.mkv *.avi)",
            "All files (*)"
        ]
        onAccepted: {
            const urls = selectedFiles.map(function(file) { return file.toString() })
            if (!root.mediaLibrary.importFiles(urls, "Backgrounds"))
                root.errorMessage = root.mediaLibrary.statusMessage
        }
    }

    Connections {
        target: root.mediaLibrary
        function onCatalogChanged() { root.localCatalogRevision++ }
    }

    contentItem: ColumnLayout {
        spacing: 8

        TabBar {
            id: backgroundTabs
            Layout.fillWidth: true
            spacing: 8
            currentIndex: root.currentTab
            onCurrentIndexChanged: {
                root.currentTab = currentIndex
                if (currentIndex === 0 && root.selectedMediaId.length === 0) {
                    const images = root.mediaItems("image")
                    if (images.length > 0)
                        root.selectedMediaId = images[0].mediaId
                } else if (currentIndex === 1 && root.selectedVideoId.length === 0) {
                    const videos = root.mediaItems("video")
                    if (videos.length > 0)
                        root.selectedVideoId = videos[0].mediaId
                }
            }
            CursorTabButton { text: "▣  Images" }
            CursorTabButton { text: "▶  Videos" }
            CursorTabButton { text: "◉  Solid Colours" }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            StackLayout {
                id: backgroundPages
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: root.currentTab

                GridView {
                    id: imageGrid
                    clip: true
                    cellWidth: Math.max(108, (width - 16) / 3)
                    cellHeight: 96
                    flickableDirection: Flickable.VerticalFlick
                    model: root.mediaItems("image")
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        interactive: true
                    }

                    delegate: Rectangle {
                        required property string mediaId
                        required property string displayName
                        required property string thumbnailUrl
                        width: imageGrid.cellWidth - 8
                        height: imageGrid.cellHeight - 8
                        radius: 6
                        color: "#0D1D33"
                        border.width: root.selectedMediaId === mediaId ? 2 : 1
                        border.color: root.selectedMediaId === mediaId ? "#1685FF" : "#274361"
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: parent.thumbnailUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                        }
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 23
                            color: "#C8081424"
                            Label {
                                anchors.fill: parent
                                anchors.margins: 4
                                text: parent.parent.displayName
                                color: "#F3F6FB"
                                font.pixelSize: 9
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.selectedMediaId = parent.mediaId
                                root.errorMessage = ""
                            }
                        }
                        CursorButton {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 4
                            z: 2
                            text: "🗑"
                            implicitWidth: 28
                            implicitHeight: 26
                            background: Rectangle {
                                radius: 4
                                color: parent.down ? "#902938" : "#521B25"
                                border.color: "#E65B6D"
                            }
                            onClicked: root.requestDeleteMedia(mediaId, displayName)
                        }
                    }

                    Label {
                        anchors.centerIn: parent
                        visible: imageGrid.count === 0
                        text: "No images in the Media Library."
                        color: "#AAB7C5"
                        font.pixelSize: 11
                    }
                }

                GridView {
                    id: videoGrid
                    clip: true
                    cellWidth: Math.max(108, (width - 16) / 3)
                    cellHeight: 96
                    flickableDirection: Flickable.VerticalFlick
                    model: root.mediaItems("video")
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        interactive: true
                    }

                    delegate: Rectangle {
                        required property string mediaId
                        required property string displayName
                        required property string thumbnailUrl
                        width: videoGrid.cellWidth - 8
                        height: videoGrid.cellHeight - 8
                        radius: 6
                        color: "#0D1D33"
                        border.width: root.selectedVideoId === mediaId ? 2 : 1
                        border.color: root.selectedVideoId === mediaId ? "#1685FF" : "#274361"
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: parent.thumbnailUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                        }
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 23
                            color: "#C8081424"
                            Label {
                                anchors.fill: parent
                                anchors.margins: 4
                                text: "▶  " + parent.parent.displayName
                                color: "#F3F6FB"
                                font.pixelSize: 9
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.selectedVideoId = parent.mediaId
                                root.errorMessage = ""
                            }
                        }
                    }

                    Label {
                        anchors.centerIn: parent
                        visible: videoGrid.count === 0
                        text: "No videos in the Media Library."
                        color: "#AAB7C5"
                        font.pixelSize: 11
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8
                    GridView {
                        id: colorGrid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        cellWidth: Math.max(112, (width - 16) / 3)
                        cellHeight: 88
                        flickableDirection: Flickable.VerticalFlick
                        model: root.colorOptions.concat(root.customGradients)
                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            interactive: true
                        }

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isGradient: modelData.endColor.length > 0
                            readonly property bool isSelected: isGradient
                                    ? root.selectedGradient.enabled
                                      && root.selectedGradient.startColor === modelData.startColor
                                      && root.selectedGradient.endColor === modelData.endColor
                                    : !root.selectedGradient.enabled
                                      && root.selectedColor === modelData.startColor
                            width: colorGrid.cellWidth - 8
                            height: colorGrid.cellHeight - 8
                            radius: 6
                            color: isGradient ? "transparent" : modelData.startColor
                            gradient: isGradient ? swatchGradient : null
                            border.width: isSelected ? 2 : 1
                            border.color: isSelected ? "#1685FF" : "#50647B"

                            Gradient {
                                id: swatchGradient
                                orientation: modelData.orientation === "Horizontal"
                                             ? Gradient.Horizontal : Gradient.Vertical
                                GradientStop { position: 0; color: modelData.startColor }
                                GradientStop { position: 1; color: modelData.endColor }
                            }

                            Label {
                                anchors.centerIn: parent
                                text: parent.modelData.name
                                color: "#F5F7FA"
                                font.pixelSize: 10
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selectColorOption(parent.modelData)
                                }
                            }
                        }
                    }
                    CursorButton {
                        text: "Choose custom RGB colour..."
                        implicitHeight: 32
                        onClicked: {
                            root.customGradientTarget = ""
                            customColorDialog.selectedColor = root.selectedColor
                            customColorDialog.open()
                        }
                    }
                    CursorButton {
                        text: "＋ Create custom gradient..."
                        implicitHeight: 32
                        onClicked: {
                            gradientStartColor.text = root.selectedColor
                            gradientEndColor.text = "#1685FF"
                            customGradientDialog.open()
                        }
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: Math.min(220, root.width * 0.27)
                Layout.minimumWidth: 160
                Layout.fillHeight: true
                radius: 8
                color: "#0A1A30"
                border.color: "#294866"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        Label { text: "◉"; color: "#E7F1FC"; font.pixelSize: 13 }
                        Label {
                            text: "Preview"
                            color: "#E7F1FC"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 90
                        radius: 7
                        color: root.currentTab === 2 ? root.selectedColor : "#101D30"
                        gradient: root.currentTab === 2 && root.selectedGradient.enabled
                                  ? previewGradient : null
                        border.color: "#36516F"
                        clip: true

                        Gradient {
                            id: previewGradient
                            orientation: root.selectedGradient.orientation === "Horizontal"
                                         ? Gradient.Horizontal : Gradient.Vertical
                            GradientStop {
                                position: 0
                                color: root.selectedGradient.startColor || root.selectedColor
                            }
                            GradientStop {
                                position: 1
                                color: root.selectedGradient.endColor || root.selectedColor
                            }
                        }

                        Image {
                            anchors.fill: parent
                            source: root.selectedMedia.thumbnailUrl || ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            visible: root.currentTab !== 2 && source.toString().length > 0
                        }
                        Label {
                            anchors.centerIn: parent
                            visible: root.currentTab === 2
                                     || root.selectedMedia.displayName === undefined
                            text: root.currentTab === 2
                                  ? (root.selectedGradient.enabled
                                     ? root.selectedGradient.name || "Custom gradient"
                                     : root.selectedColor) : "Select a background"
                            color: "#ECF3FB"
                            font.pixelSize: 10
                            wrapMode: Text.WordWrap
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        text: root.currentTab === 2
                              ? (root.selectedGradient.enabled
                                 ? root.selectedGradient.name || "Custom gradient"
                                 : root.selectedColor)
                              : (root.selectedMedia.displayName || "Select an image or video")
                        color: "#B7C4D1"
                        font.pixelSize: 9
                        elide: Text.ElideRight
                    }

                    CursorButton {
                        text: "Send to Preview"
                        Layout.fillWidth: true
                        implicitHeight: 34
                        highlighted: true
                        enabled: root.currentTab === 2
                                 ? root.selectedColor.length > 0
                                 : root.selectedMedia.mediaId !== undefined
                        onClicked: root.useBackgroundType(root.currentTab)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Label {
                Layout.fillWidth: true
                text: root.errorMessage.length > 0
                      ? root.errorMessage
                      : "ⓘ  You can also add your own images or videos from the Media Library."
                color: root.errorMessage.length > 0 ? "#EF8993" : "#8EA3B9"
                font.pixelSize: 9
                elide: Text.ElideRight
            }
            CursorButton {
                text: "＋ Import media"
                implicitHeight: 30
                onClicked: importDialog.open()
            }
            CursorButton {
                text: "✕  Close"
                implicitWidth: 86
                implicitHeight: 30
                onClicked: root.close()
            }
        }
    }
}
