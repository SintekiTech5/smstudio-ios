import QtQuick
import QtQuick.Controls
import "components"
import QtQuick.Dialogs
import QtQuick.Layouts
import SMStudio.Video 1.0

Item {
    id: root

    property var bible: appController.bible
    property var composition: appController.programComposition
    property var graphics: appController.graphics
    property var backgroundPlayback: appController.backgroundPlayback
    property var mediaLibrary: appController.mediaLibrary
    property bool referenceSearch: false
    property bool searching: false
    property int savedPassagesRevision: 0
    property bool showReference: true
    property bool fullScreen: true
    property int backgroundRevision: 0
    property int scriptureFontWeight: 63
    property int scriptureFontSize: 30
    property int referenceFontSize: 22
    property int animationDurationMs: 350
    property real lineSpacing: 1.2
    property real shadowBlur: 12
    property string fontFamily: "Georgia"
    property string textColor: "#FFFFFFFF"
    property string referenceColor: "#FF55D6BE"
    property string panelColor: "#B3000000"
    property string animation: "Fade"
    property string alignment: "Center"
    property string selectedBackgroundId: ""
    property string selectedCollection: ""
    property string colorTarget: ""

    function runSearch() {
        searching = true;
        if (referenceSearch)
            bible.searchReference(searchField.text);
        else
            bible.searchText(searchField.text);
    }

    function openSavedPassage(passage) {
        if (!passage)
            return;
        searching = false;
        bible.openPassage(passage.translationId, passage.bookOrder, passage.chapter, passage.verse, passage.endVerse || passage.verse);
    }

    function formattedScriptureText() {
        const text = bible.preparedText.trim()
        const reference = bible.preparedReference.trim()
        return text + (showReference && reference.length > 0
                       ? "\n" + reference : "")
    }

    function takeToProgram() {
        if (bible.preparedText.length === 0)
            return;
        if (fullScreen && selectedBackgroundId.length > 0 && !backgroundPlayback.loadProgram(selectedBackgroundId)) {
            return;
        }
        if (!appController.scenes.clearProgramScripture())
            return;
        composition.clearPresentationCard();
        composition.setScripture({
            "text": formattedScriptureText(),
            "reference": bible.preparedReference,
            "showReference": false,
            "overlay": !fullScreen,
            "fontFamily": fontFamily,
            "fontSize": scriptureFontSize,
            "fontWeight": scriptureFontWeight,
            "textColor": textColor,
            "referenceColor": referenceColor,
            "referenceFontSize": referenceFontSize,
            "alignment": alignment,
            "lineSpacing": lineSpacing,
            "panelColor": panelColor,
            "shadowBlur": shadowBlur,
            "animationDurationMs": animationDurationMs,
            "animation": animation
        });
        graphics.setCompositionMode(fullScreen ? "Scripture presentation" : "Camera with graphics");
        bible.markRecentlyUsed();
    }

    function clearProgramScripture() {
        if (!appController.scenes.clearProgramScripture())
            return;
        graphics.setCompositionMode("Camera with graphics");
    }

    Connections {
        target: mediaLibrary
        function onCountChanged() {
            root.backgroundRevision++;
        }
    }

    Connections {
        target: bible
        function onSelectionChanged() {
            root.searching = false;
        }
        function onSavedPassagesChanged() {
            root.savedPassagesRevision++;
        }
    }

    FileDialog {
        id: datasetDialog
        title: "Add Bible JSON version(s)"
        fileMode: FileDialog.OpenFiles
        nameFilters: ["Bible JSON dataset (*.json)"]
        onAccepted: {
            const files = selectedFiles.map(function (file) {
                return file.toString();
            });
            bible.importLocalTranslations(files, datasetPermission.checked);
        }
    }

    ColorDialog {
        id: colorDialog
        title: "Choose scripture colour"
        onAccepted: {
            if (root.colorTarget === "text")
                root.textColor = selectedColor.toString();
            else if (root.colorTarget === "reference")
                root.referenceColor = selectedColor.toString();
            else
                root.panelColor = selectedColor.toString();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Label {
                text: "Bible presentation"
                color: "#f0f3f6"
                font.pixelSize: 20
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            CursorCheckBox {
                id: datasetPermission
                text: "I have permission to use these files locally"
                checked: false
                ToolTip.visible: hovered
                ToolTip.text: "Local import only. Licensing is not independently verified or redistributed."
            }
            CursorButton {
                text: "Load local BIBLE (" + bible.localDefaultFiles.length + ")"
                enabled: datasetPermission.checked && !bible.importing && bible.localDefaultFiles.length > 0
                onClicked: bible.importLocalTranslations(bible.localDefaultFiles, datasetPermission.checked)
            }
            CursorButton {
                text: "Add JSON version(s)"
                enabled: datasetPermission.checked && !bible.importing
                onClicked: datasetDialog.open()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            CursorComboBox {
                Layout.preferredWidth: 190
                model: bible.translations
                textRole: "name"
                valueRole: "id"
                currentIndex: {
                    for (let i = 0; i < model.length; ++i) {
                        if (model[i].id === bible.selectedTranslationId)
                            return i;
                    }
                    return -1;
                }
                onActivated: bible.selectTranslation(currentValue)
            }
            Label {
                Layout.fillWidth: true
                text: bible.translations.length > 0 ? (bible.selectedTranslationName + " · " + (bible.translations[currentIndex] ? bible.translations[currentIndex].license : "")) : "No translations imported. Confirm local-use permission to load the BIBLE folder."
                color: "#87929e"
                font.pixelSize: 10
                elide: Text.ElideRight
            }
            Label {
                text: bible.importing ? "IMPORTING…" : bible.statusMessage
                color: bible.importing ? "#55d6be" : "#87929e"
                font.pixelSize: 9
                elide: Text.ElideRight
                Layout.maximumWidth: 300
            }
        }

        RowLayout {
            Layout.fillWidth: true
            CursorComboBox {
                id: testamentSelector
                Layout.preferredWidth: 170
                model: ["All", "Old Testament", "New Testament"]
                currentIndex: model.indexOf(bible.testamentFilter)
                onActivated: bible.testamentFilter = currentText
            }
            CursorComboBox {
                id: bookSelector
                Layout.fillWidth: true
                model: bible.books
                textRole: "name"
                valueRole: "bookOrder"
                currentIndex: {
                    for (let i = 0; i < model.length; ++i) {
                        if (model[i].bookOrder === bible.selectedBookOrder)
                            return i;
                    }
                    return -1;
                }
                onActivated: bible.selectBook(currentValue)
            }
            CursorComboBox {
                id: chapterSelector
                Layout.preferredWidth: 120
                model: bible.chapters
                currentIndex: Math.max(0, bible.selectedChapter - 1)
                onActivated: bible.selectChapter(currentValue)
            }
            CursorButton {
                text: "Previous chapter"
                enabled: bible.selectedChapter > 1 || bible.selectedBookOrder > 1
                onClicked: bible.movePassage(-1)
            }
            CursorButton {
                text: "Next chapter"
                enabled: bible.selectedBookOrder > 0
                onClicked: bible.movePassage(1)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            CursorComboBox {
                id: searchType
                Layout.preferredWidth: 155
                model: ["Bible text", "Reference"]
                onActivated: root.referenceSearch = currentIndex === 1
            }
            TextField {
                id: searchField
                Layout.fillWidth: true
                placeholderText: root.referenceSearch ? "e.g. John 3:16-18" : "Search verse text"
                onAccepted: root.runSearch()
            }
            CursorButton {
                text: "Search"
                onClicked: root.runSearch()
            }
            CursorButton {
                text: "Browse chapter"
                enabled: root.searching
                onClicked: {
                    searchField.clear();
                    root.searching = false;
                    bible.searchText("");
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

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

                    ListView {
                        id: verseList
                        anchors.fill: parent
                        anchors.margins: 8
                        clip: true
                        spacing: 3
                        model: bible
                        delegate: Rectangle {
                            id: verseDelegate
                            required property int verse
                            required property string text
                            required property string reference
                            required property int index
                            width: verseList.width
                            height: verseText.implicitHeight + 20
                            radius: 6
                            color: "#151c24"
                            border.color: "#27323d"
                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 10
                                Label {
                                    text: verseDelegate.verse
                                    color: "#55d6be"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    Layout.alignment: Qt.AlignTop
                                }
                                Label {
                                    id: verseText
                                    text: verseDelegate.text
                                    color: "#dce3e9"
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: 11
                                    Layout.fillWidth: true
                                }
                                CursorButton {
                                    text: "Use"
                                    onClicked: {
                                        if (root.searching) {
                                            bible.selectSearchResult(verseDelegate.index);
                                        } else {
                                            startVerse.value = verseDelegate.verse;
                                            endVerse.value = verseDelegate.verse;
                                            bible.preparePassage(verseDelegate.verse, verseDelegate.verse);
                                        }
                                    }
                                }
                            }
                        }
                        Label {
                            anchors.centerIn: parent
                            visible: bible.resultCount === 0
                            text: bible.translations.length === 0 ? "Import a legally licensed Bible JSON dataset." : (bible.searchError || "No verses in this selection.")
                            color: "#84909e"
                            wrapMode: Text.WordWrap
                            horizontalAlignment: Text.AlignHCenter
                            width: parent.width * 0.8
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        text: "From"
                        color: "#87929e"
                    }
                    SpinBox {
                        id: startVerse
                        from: 1
                        to: Math.max(1, bible.verseCount)
                        value: Math.max(1, bible.selectedStartVerse)
                    }
                    Label {
                        text: "To"
                        color: "#87929e"
                    }
                    SpinBox {
                        id: endVerse
                        from: startVerse.value
                        to: Math.max(1, bible.verseCount)
                        value: Math.max(startVerse.value, bible.selectedEndVerse)
                    }
                    CursorButton {
                        text: "Prepare passage"
                        enabled: bible.verseCount > 0
                        onClicked: bible.preparePassage(startVerse.value, endVerse.value)
                    }
                }
            }

            ScrollView {
                Layout.preferredWidth: 410
                Layout.minimumWidth: 330
                Layout.fillHeight: true
                clip: true

                ColumnLayout {
                    width: parent.width
                    spacing: 8

                    Label {
                        text: "SCRIPTURE PREVIEW"
                        color: "#55d6be"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 230
                        color: "#080b10"
                        border.color: "#26303a"
                        radius: 8
                        clip: true

                        VideoFrameItem {
                            id: scriptureBackgroundPreview
                            anchors.fill: parent
                            fillMode: VideoFrameItem.Fill
                            visible: root.selectedBackgroundId.length > 0
                            Component.onCompleted: {
                                if (visible && backgroundPlayback.previewFrame)
                                    setFrame(backgroundPlayback.previewFrame);
                            }
                            Connections {
                                target: backgroundPlayback
                                function onPreviewFrameChanged() {
                                    if (root.selectedBackgroundId.length > 0)
                                        scriptureBackgroundPreview.setFrame(backgroundPlayback.previewFrame);
                                }
                            }
                        }
                        Rectangle {
                            anchors.fill: parent
                            color: root.panelColor
                            visible: root.selectedBackgroundId.length === 0
                        }
                        Text {
                            anchors.fill: parent
                            anchors.margins: 18
                            text: root.formattedScriptureText()
                                 || "Prepare a passage to preview it."
                            color: root.textColor
                            font.family: root.fontFamily
                            font.pixelSize: root.scriptureFontSize * 0.48
                            fontSizeMode: Text.Fit
                            minimumPixelSize: 9
                            font.weight: root.scriptureFontWeight
                            horizontalAlignment: root.alignment === "Center" ? Text.AlignHCenter : root.alignment === "Right" ? Text.AlignRight : Text.AlignLeft
                            verticalAlignment: Text.AlignVCenter
                            wrapMode: Text.WordWrap
                            lineHeight: root.lineSpacing
                            lineHeightMode: Text.ProportionalHeight
                            clip: true
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        CursorButton {
                            text: "Previous verse"
                            enabled: bible.selectedBookOrder > 0
                            onClicked: bible.moveVerse(-1)
                        }
                        CursorButton {
                            text: "Next verse"
                            enabled: bible.selectedBookOrder > 0
                            onClicked: bible.moveVerse(1)
                        }
                        CursorCheckBox {
                            text: "Show reference"
                            checked: root.showReference
                            onToggled: root.showReference = checked
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        CursorButton {
                            text: "★"
                            enabled: bible.preparedText.length > 0
                            onClicked: bible.toggleFavorite()
                        }
                        CursorComboBox {
                            id: favoriteSelector
                            Layout.fillWidth: true
                            model: bible.favorites
                            textRole: "reference"
                            onActivated: root.openSavedPassage(model[currentIndex])
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            id: collectionSelector
                            Layout.fillWidth: true
                            model: bible.collections
                            currentIndex: model.indexOf(root.selectedCollection)
                            onActivated: root.selectedCollection = currentText
                        }
                        TextField {
                            id: newCollectionName
                            Layout.preferredWidth: 115
                            placeholderText: "New collection"
                        }
                        CursorButton {
                            text: "+"
                            enabled: newCollectionName.text.trim().length > 0
                            onClicked: {
                                if (bible.createCollection(newCollectionName.text))
                                    root.selectedCollection = newCollectionName.text.trim();
                                newCollectionName.clear();
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        CursorButton {
                            text: "Add passage"
                            enabled: root.selectedCollection.length > 0 && bible.preparedText.length > 0
                            onClicked: bible.addPreparedToCollection(root.selectedCollection)
                        }
                        CursorButton {
                            text: "Remove collection"
                            enabled: root.selectedCollection.length > 0
                            onClicked: {
                                if (bible.removeCollection(root.selectedCollection))
                                    root.selectedCollection = "";
                            }
                        }
                        CursorComboBox {
                            Layout.fillWidth: true
                            model: {
                                root.savedPassagesRevision;
                                return bible.collectionItems(root.selectedCollection);
                            }
                            textRole: "reference"
                            onActivated: root.openSavedPassage(model[currentIndex])
                        }
                    }

                    CursorComboBox {
                        Layout.fillWidth: true
                        model: bible.recent
                        textRole: "reference"
                        onActivated: root.openSavedPassage(model[currentIndex])
                    }

                    Label {
                        text: "SCRIPTURE STYLE"
                        color: "#55d6be"
                        font.pixelSize: 10
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            Layout.fillWidth: true
                            model: ["Georgia", "Arial", "Segoe UI", "Times New Roman", "Verdana"]
                            currentIndex: model.indexOf(root.fontFamily)
                            onActivated: root.fontFamily = currentText
                        }
                        CursorComboBox {
                            Layout.preferredWidth: 130
                            model: ["Left", "Center", "Right"]
                            currentIndex: model.indexOf(root.alignment)
                            onActivated: root.alignment = currentText
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            text: "Text size"
                            color: "#87929e"
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: 20
                            to: 80
                            stepSize: 1
                            value: root.scriptureFontSize
                            onMoved: root.scriptureFontSize = value
                        }
                        Label {
                            text: root.scriptureFontSize
                            color: "#87929e"
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            Layout.fillWidth: true
                            model: ["Normal", "Medium", "DemiBold", "Bold"]
                            currentIndex: [50, 57, 63, 75].indexOf(root.scriptureFontWeight)
                            onActivated: root.scriptureFontWeight = [50, 57, 63, 75][currentIndex]
                        }
                        CursorButton {
                            text: "Text colour"
                            onClicked: {
                                root.colorTarget = "text";
                                colorDialog.selectedColor = root.textColor;
                                colorDialog.open();
                            }
                        }
                        CursorButton {
                            text: "Reference colour"
                            onClicked: {
                                root.colorTarget = "reference";
                                colorDialog.selectedColor = root.referenceColor;
                                colorDialog.open();
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            text: "Reference size"
                            color: "#87929e"
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: 12
                            to: 40
                            stepSize: 1
                            value: root.referenceFontSize
                            onMoved: root.referenceFontSize = value
                        }
                        Label {
                            text: root.referenceFontSize
                            color: "#87929e"
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            text: "Line spacing"
                            color: "#87929e"
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: 0.8
                            to: 2
                            stepSize: 0.1
                            value: root.lineSpacing
                            onMoved: root.lineSpacing = value
                        }
                        Label {
                            text: root.lineSpacing.toFixed(1)
                            color: "#87929e"
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            text: "Text shadow"
                            color: "#87929e"
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: 0
                            to: 40
                            stepSize: 1
                            value: root.shadowBlur
                            onMoved: root.shadowBlur = value
                        }
                        Label {
                            text: Math.round(root.shadowBlur)
                            color: "#87929e"
                        }
                        CursorButton {
                            text: "Panel colour"
                            onClicked: {
                                root.colorTarget = "panel";
                                colorDialog.selectedColor = root.panelColor;
                                colorDialog.open();
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            Layout.fillWidth: true
                            model: ["Fade", "None"]
                            currentIndex: model.indexOf(root.animation)
                            onActivated: root.animation = currentText
                        }
                        SpinBox {
                            from: 0
                            to: 5000
                            stepSize: 50
                            value: root.animationDurationMs
                            onValueModified: root.animationDurationMs = value
                        }
                        CursorCheckBox {
                            text: "Full screen"
                            checked: root.fullScreen
                            onToggled: root.fullScreen = checked
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        CursorComboBox {
                            id: backgroundSelector
                            Layout.fillWidth: true
                            enabled: root.fullScreen
                            model: {
                                root.backgroundRevision;
                                return bible.visualBackgrounds();
                            }
                            textRole: "displayName"
                            valueRole: "mediaId"
                            currentIndex: {
                                for (let i = 0; i < model.length; ++i) {
                                    if (model[i].mediaId === root.selectedBackgroundId)
                                        return i;
                                }
                                return -1;
                            }
                            onActivated: {
                                root.selectedBackgroundId = currentValue;
                                if (currentValue.length > 0) {
                                    backgroundPlayback.loadPreview(currentValue);
                                    backgroundPlayback.playPreview();
                                }
                            }
                        }
                        CursorButton {
                            text: "No background"
                            onClicked: {
                                root.selectedBackgroundId = "";
                                backgroundPlayback.stopPreview();
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        CursorButton {
                            text: "TAKE TO PROGRAM"
                            Layout.fillWidth: true
                            enabled: bible.preparedText.length > 0
                            onClicked: root.takeToProgram()
                        }
                        CursorButton {
                            text: "Clear scripture"
                            enabled: composition.hasScripture
                            onClicked: root.clearProgramScripture()
                        }
                    }
                    Label {
                        visible: bible.searchError.length > 0
                        text: bible.searchError
                        color: "#ef8c8c"
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }
}
