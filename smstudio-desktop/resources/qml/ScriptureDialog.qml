import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "components"

Dialog {
    id: root

    property var bible
    property real hostWidth: 700
    property real hostHeight: 650
    property bool showingSearchResults: false
    property bool showingBookSearchResults: false
    property var bookSearchResults: []
    property string selectedTextColor: "#50E9E0"
    property string selectedBackgroundColor: "#081321"
    property string colorTarget: "text"
    property int selectedBackgroundOpacity: 72
    property int selectedFontSize: 30
    readonly property color effectiveBackgroundColor: {
        const color = Qt.color(root.selectedBackgroundColor)
        return Qt.rgba(color.r, color.g, color.b,
                       color.a * root.selectedBackgroundOpacity / 100)
    }
    readonly property var textPalette: [
        "#50E9E0", "#F5F7FA", "#FFF0B7", "#F5C928", "#D99135"
    ]
    readonly property var backgroundPalette: [
        "#00000000", "#050B14", "#101820", "#252D36", "#4A535E", "#78828E"
    ]

    ColorDialog {
        id: customColorDialog
        title: "Choose scripture color"
        onAccepted: {
            if (root.colorTarget === "text")
                root.selectedTextColor = selectedColor.toString()
            else
                root.selectedBackgroundColor = selectedColor.toString()
        }
    }

    signal passageSelected()

    title: "Choose a Bible verse"
    modal: true
    standardButtons: Dialog.NoButton
    width: Math.min(880, hostWidth - 24)
    height: Math.min(560, hostHeight - 24)
    anchors.centerIn: Overlay.overlay
    padding: 16

    background: Rectangle {
        radius: 9
        color: "#121c2a"
        border.width: 1
        border.color: "#344355"
    }

    header: Item {
        implicitHeight: 34
        Label {
            anchors.left: parent.left
            anchors.leftMargin: 2
            anchors.verticalCenter: parent.verticalCenter
            text: root.title
            color: "#E6EDF4"
            font.pixelSize: 18
            font.weight: Font.DemiBold
        }
    }

    function searchScripture() {
        const query = searchInput.text.trim().replace(/:\s*$/, "").trim()
        if (query.length === 0) {
            bookSearchResults = []
            showingBookSearchResults = false
            showingSearchResults = false
            return
        }

        const referenceMatch = query.match(
            /^(.+?)\s+(\d+)(?:(?:\s*:\s*|\s+)(\d+)(?:\s*-\s*(\d+))?)?$/)
        if (referenceMatch) {
            const found = bible.searchReference(query)
            bookSearchResults = []
            showingBookSearchResults = false
            showingSearchResults = true

            if (found && referenceMatch[3] && bible.resultCount > 0) {
                const firstVerse = Number(referenceMatch[3])
                const lastVerse = referenceMatch[4]
                        ? Number(referenceMatch[4]) : firstVerse
                if (bible.selectSearchResult(0)
                        && bible.preparePassage(firstVerse, lastVerse)) {
                    showingSearchResults = false
                    return
                }
            }
            return
        }

        const books = bible.findBooks(query)
        if (books.length > 0) {
            bookSearchResults = books
            showingBookSearchResults = true
            showingSearchResults = false
            return
        }

        bookSearchResults = []
        showingBookSearchResults = false
        bible.searchText(query)
        showingSearchResults = true
    }

    function selectPassage() {
        if (bible.selectedBookOrder < 1
                || !bible.preparePassage(verseInput.value, verseInput.value)) {
            return
        }
        passageSelected()
        close()
    }

    onOpened: {
        searchDebounce.stop()
        searchInput.clear()
        bookSearchResults = []
        showingBookSearchResults = false
        showingSearchResults = false
    }

    Connections {
        target: root.bible
        function onSelectionChanged() {
            chapterInput.value = Math.max(1, root.bible.selectedChapter)
            verseInput.value = Math.max(1, root.bible.selectedStartVerse)
            root.bookSearchResults = []
            root.showingBookSearchResults = false
            root.showingSearchResults = false
        }
        function onPassageChanged() {
            verseInput.value = Math.max(1, root.bible.selectedStartVerse)
        }
    }

    Timer {
        id: searchDebounce
        interval: 120
        repeat: false
        onTriggered: root.searchScripture()
    }

    contentItem: ColumnLayout {
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            TextField {
                id: searchInput
                Layout.fillWidth: true
                placeholderText: "Search books, text, or references (e.g. Jn 3 16)"
                font.pixelSize: 14
                onAccepted: {
                    searchDebounce.stop()
                    root.searchScripture()
                }
                onTextEdited: searchDebounce.restart()
                background: Rectangle {
                    radius: 5
                    color: "#0D1520"
                    border.color: searchInput.activeFocus ? "#36D8D4" : "#344253"
                }
                color: "#E5EBF1"
                placeholderTextColor: "#8290A0"
            }
            CursorButton {
                text: "Search"
                implicitWidth: 82
                implicitHeight: 36
                font.pixelSize: 12
                palette.buttonText: "#07151C"
                background: Rectangle {
                    radius: 5
                    color: parent.down ? "#28B8B8" : "#35E2D9"
                }
                onClicked: {
                    searchDebounce.stop()
                    root.searchScripture()
                }
            }
            Label {
                text: "Translation"
                color: "#9EABB8"
                font.pixelSize: 11
            }
            CursorComboBox {
                id: translationSelector
                Layout.preferredWidth: 150
                Layout.minimumWidth: 120
                implicitHeight: 36
                model: root.bible.translations
                textRole: "name"
                valueRole: "id"
                currentIndex: {
                    for (let i = 0; i < model.length; ++i) {
                        if (model[i].id === root.bible.selectedTranslationId)
                            return i
                    }
                    return -1
                }
                contentItem: Text {
                    leftPadding: 8
                    rightPadding: translationSelector.indicator.width + 6
                    text: translationSelector.displayText
                    color: "#E1E7EE"
                    font.pixelSize: 12
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
                background: Rectangle {
                    radius: 5
                    color: "#0D1520"
                    border.color: "#344253"
                }
                onActivated: {
                    root.bible.selectTranslation(currentValue)
                    root.showingSearchResults = false
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 220
            spacing: 10

            Item {
                Layout.preferredWidth: 220
                Layout.fillHeight: true

                ListView {
                    id: bookList
                    anchors.fill: parent
                    visible: !root.showingSearchResults
                             && !root.showingBookSearchResults
                    clip: true
                    spacing: 3
                    model: root.bible.books
                    delegate: Rectangle {
                        required property int bookOrder
                        required property string name
                        required property int index
                        width: bookList.width
                        height: 30
                        radius: 4
                        color: root.bible.selectedBookOrder === bookOrder
                               ? "#12464A" : "#151F2B"
                        border.width: root.bible.selectedBookOrder === bookOrder ? 1 : 0
                        border.color: "#33D8D2"
                        Label {
                            anchors.fill: parent
                            anchors.leftMargin: 7
                            verticalAlignment: Text.AlignVCenter
                            text: parent.name
                            color: "#DDE5ED"
                            font.pixelSize: 12
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.bible.selectBook(parent.bookOrder)
                                root.showingSearchResults = false
                            }
                        }
                    }
                }

                ListView {
                    id: searchResultList
                    anchors.fill: parent
                    visible: root.showingSearchResults
                    clip: true
                    spacing: 4
                    model: root.bible
                    delegate: Rectangle {
                        required property int index
                        required property string reference
                        required property string text
                        width: searchResultList.width
                        height: 54
                        radius: 4
                        color: "#151F2B"
                        border.color: "#2B3A4B"
                        Label {
                            anchors.fill: parent
                            anchors.margins: 6
                            text: reference + "  " + text
                            color: "#DDE5ED"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            wrapMode: Text.WordWrap
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.bible.selectSearchResult(parent.index)
                                root.showingSearchResults = false
                            }
                        }
                    }
                }

                ListView {
                    id: bookSearchResultList
                    anchors.fill: parent
                    visible: root.showingBookSearchResults
                    clip: true
                    spacing: 3
                    model: root.bookSearchResults
                    delegate: Rectangle {
                        required property int bookOrder
                        required property string name
                        required property string abbreviation
                        width: bookSearchResultList.width
                        height: 42
                        radius: 4
                        color: "#151F2B"
                        border.color: "#2B3A4B"
                        Label {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 6
                            verticalAlignment: Text.AlignVCenter
                            text: name + "  (" + abbreviation + ")"
                            color: "#DDE5ED"
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.bible.selectBook(parent.bookOrder)
                                searchInput.clear()
                                root.bookSearchResults = []
                                root.showingBookSearchResults = false
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8

                    ColumnLayout {
                        Layout.preferredWidth: 82
                        spacing: 4
                        Label {
                            text: "Chapter"
                            color: "#AEB8C3"
                            font.pixelSize: 11
                        }
                        SpinBox {
                            id: chapterInput
                            Layout.fillWidth: true
                            from: 1
                            to: Math.max(1, root.bible.chapters.length)
                            value: Math.max(1, root.bible.selectedChapter)
                            editable: true
                            font.pixelSize: 13
                            onValueModified: root.bible.selectChapter(value)
                            background: Rectangle {
                                radius: 4
                                color: "#0D1520"
                                border.color: "#344253"
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: 74
                        spacing: 4
                        Label {
                            text: "Verse"
                            color: "#AEB8C3"
                            font.pixelSize: 11
                        }
                        SpinBox {
                            id: verseInput
                            Layout.fillWidth: true
                            from: 1
                            to: Math.max(1, root.bible.verseCount)
                            value: Math.max(1, root.bible.selectedStartVerse)
                            editable: true
                            font.pixelSize: 13
                            onValueModified: root.bible.preparePassage(value, value)
                            background: Rectangle {
                                radius: 4
                                color: "#0D1520"
                                border.color: "#344253"
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 150
                        radius: 7
                        color: root.effectiveBackgroundColor
                        border.width: 1
                        border.color: "#2C7778"

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 9
                            spacing: 4
                            Label {
                                text: "LIVE PREVIEW  " + root.bible.preparedReference
                                color: "#7D929F"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                verticalAlignment: Text.AlignVCenter
                                text: root.bible.preparedText.length > 0
                                      ? root.bible.preparedText
                                      : "Select a passage to preview."
                                color: root.bible.preparedText.length > 0
                                       ? root.selectedTextColor : "#8492A1"
                                font.pixelSize: Math.max(12, root.selectedFontSize * 0.5)
                                wrapMode: Text.WordWrap
                                maximumLineCount: 4
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14
                        ColumnLayout {
                            spacing: 3
                            Label {
                                text: "Text Color"
                                color: "#AEB8C3"
                                font.pixelSize: 11
                            }
                            RowLayout {
                                spacing: 7
                                Repeater {
                                    model: root.textPalette
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: 20
                                        height: 20
                                        radius: width / 2
                                        color: modelData
                                        border.width: root.selectedTextColor === modelData ? 2 : 1
                                        border.color: root.selectedTextColor === modelData
                                                      ? "#E5F5F5" : "#576373"
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.selectedTextColor = parent.modelData
                                        }
                                    }
                                }
                                CursorButton {
                                    text: "RGB..."
                                    implicitHeight: 26
                                    onClicked: {
                                        root.colorTarget = "text"
                                        customColorDialog.selectedColor =
                                                root.selectedTextColor
                                        customColorDialog.open()
                                    }
                                }
                            }
                        }
                        ColumnLayout {
                            spacing: 3
                            Label {
                                text: "Background Color"
                                color: "#AEB8C3"
                                font.pixelSize: 11
                            }
                            RowLayout {
                                spacing: 7
                                Repeater {
                                    model: root.backgroundPalette
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: 20
                                        height: 20
                                        radius: width / 2
                                        color: modelData
                                        border.width: root.selectedBackgroundColor === modelData ? 2 : 1
                                        border.color: root.selectedBackgroundColor === modelData
                                                      ? "#E5F5F5" : "#576373"
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.selectedBackgroundColor = parent.modelData
                                        }
                                    }
                                }
                                CursorButton {
                                    text: "RGB..."
                                    implicitHeight: 26
                                    onClicked: {
                                        root.colorTarget = "background"
                                        customColorDialog.selectedColor =
                                                root.selectedBackgroundColor
                                        customColorDialog.open()
                                    }
                                }
                                CursorButton {
                                    text: "NO BACKGROUND"
                                    implicitHeight: 26
                                    onClicked:
                                        root.selectedBackgroundColor = "#00000000"
                                }
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5
                        Label {
                            text: "Font Size"
                            color: "#AEB8C3"
                            font.pixelSize: 11
                        }
                        CursorButton {
                            text: "-"
                            implicitWidth: 28
                            implicitHeight: 28
                            onClicked: root.selectedFontSize =
                                           Math.max(12, root.selectedFontSize - 1)
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: 12
                            to: 72
                            stepSize: 1
                            value: root.selectedFontSize
                            onMoved: root.selectedFontSize = Math.round(value)
                        }
                        CursorButton {
                            text: "+"
                            implicitWidth: 28
                            implicitHeight: 28
                            onClicked: root.selectedFontSize =
                                           Math.min(72, root.selectedFontSize + 1)
                        }
                        Label {
                            text: root.selectedFontSize + " px"
                            color: "#DDE5ED"
                            font.pixelSize: 11
                            Layout.preferredWidth: 38
                            horizontalAlignment: Text.AlignRight
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5
                        Label {
                            text: "Background Opacity"
                            color: "#AEB8C3"
                            font.pixelSize: 11
                        }
                        CursorButton {
                            text: "-"
                            implicitWidth: 28
                            implicitHeight: 28
                            onClicked: root.selectedBackgroundOpacity =
                                           Math.max(0, root.selectedBackgroundOpacity - 5)
                        }
                        Slider {
                            Layout.fillWidth: true
                            from: 0
                            to: 100
                            stepSize: 5
                            value: root.selectedBackgroundOpacity
                            onMoved: root.selectedBackgroundOpacity =
                                         Math.round(value / 5) * 5
                        }
                        CursorButton {
                            text: "+"
                            implicitWidth: 28
                            implicitHeight: 28
                            onClicked: root.selectedBackgroundOpacity =
                                           Math.min(100, root.selectedBackgroundOpacity + 5)
                        }
                        Label {
                            text: root.selectedBackgroundOpacity + "%"
                            color: "#DDE5ED"
                            font.pixelSize: 11
                            Layout.preferredWidth: 32
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }
        }

        Label {
            Layout.fillWidth: true
            visible: root.bible.importing && root.bible.translations.length === 0
            text: "Loading default Bible versions..."
            color: "#E9AA62"
            font.pixelSize: 11
        }
        Label {
            Layout.fillWidth: true
            visible: !root.bible.importing && root.bible.translations.length === 0
            text: "No Bible versions loaded. Add a licensed JSON version from the Bible library."
            color: "#E9AA62"
            wrapMode: Text.WordWrap
            font.pixelSize: 11
        }
        Label {
            Layout.fillWidth: true
            visible: root.bible.searchError.length > 0
            text: root.bible.searchError
            color: "#EF8C8C"
            wrapMode: Text.WordWrap
            font.pixelSize: 11
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Item { Layout.fillWidth: true }
            CursorButton {
                text: "Close"
                implicitHeight: 36
                font.pixelSize: 12
                onClicked: root.close()
            }
            CursorButton {
                text: "Add verse to Preview"
                highlighted: true
                implicitHeight: 36
                font.pixelSize: 12
                palette.buttonText: "#07151C"
                enabled: root.bible.selectedBookOrder > 0
                background: Rectangle {
                    radius: 5
                    color: parent.down ? "#28B8B8" : "#35E2D9"
                }
                onClicked: root.selectPassage()
            }
        }
    }
}
