import QtQuick
import QtQuick.Controls
import "components"
import QtQuick.Layouts

ApplicationWindow {
    id: window

    width: 1440
    height: 900
    minimumWidth: 1060
    minimumHeight: 680
    visible: true
    title: "SMSTUDIO DESKTOP"
    color: "#0b111a"
    palette.window: "#0b111a"
    palette.base: "#121c2a"
    palette.alternateBase: "#182535"
    palette.text: "#E5EBF1"
    palette.windowText: "#E5EBF1"
    palette.buttonText: "#E5EBF1"
    palette.placeholderText: "#8290A0"
    palette.highlight: "#1677D2"
    palette.highlightedText: "#FFFFFF"

    property string activePage: "Studio"
    property string emergencyLiveShortcut: String(settingsManager.value("shortcuts/emergencyLive", "Ctrl+Alt+Shift+1"))
    property string emergencyAlertShortcut: String(settingsManager.value("shortcuts/emergencyAlert", "Ctrl+Alt+Shift+2"))
    property string emergencyBlackShortcut: String(settingsManager.value("shortcuts/emergencyBlack", "Ctrl+Alt+Shift+3"))
    property string emergencyBackgroundShortcut: String(settingsManager.value("shortcuts/emergencyBackground", "Ctrl+Alt+Shift+4"))
    property string emergencyRestoreShortcut: String(settingsManager.value("shortcuts/emergencyRestore", "Ctrl+Alt+Shift+5"))
    property bool firewallHelpShownForAttempt: false

    Connections {
        target: settingsManager
        function onSettingChanged(key, value) {
            if (key === "shortcuts/emergencyLive")
                window.emergencyLiveShortcut = String(value);
            else if (key === "shortcuts/emergencyAlert")
                window.emergencyAlertShortcut = String(value);
            else if (key === "shortcuts/emergencyBlack")
                window.emergencyBlackShortcut = String(value);
            else if (key === "shortcuts/emergencyBackground")
                window.emergencyBackgroundShortcut = String(value);
            else if (key === "shortcuts/emergencyRestore")
                window.emergencyRestoreShortcut = String(value);
        }
    }

    Connections {
        target: appController.receiver
        function onStatusChanged() {
            const status = String(appController.receiver.status)
            if (status === "Waiting for Android SRT Caller") {
                if (!window.firewallHelpShownForAttempt) {
                    window.firewallHelpShownForAttempt = true
                    firewallHelpDialog.open()
                }
            } else if (status === "Disconnected"
                       || status === "Connected"
                       || status === "Receiving video") {
                window.firewallHelpShownForAttempt = false
                firewallHelpDialog.close()
            }
        }
    }

    Dialog {
        id: firewallHelpDialog
        modal: true
        focus: true
        dim: true
        width: window.width * 0.5
        height: window.height * 0.5
        anchors.centerIn: Overlay.overlay
        closePolicy: Popup.CloseOnEscape
        padding: 20
        background: Rectangle {
            color: "#111925"
            radius: 10
            border.color: "#3b596c"
        }

        contentItem: ColumnLayout {
            spacing: 10

            Label {
                Layout.fillWidth: true
                text: "Master connection is still waiting"
                color: "#f4f7fb"
                font.pixelSize: 19
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
            }

            Label {
                Layout.fillWidth: true
                text: "If Android Master is already sending, Windows Firewall or the network may be blocking the SRT connection."
                color: "#b9c9d8"
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                ColumnLayout {
                    width: parent.width
                    spacing: 8

                    Label {
                        Layout.fillWidth: true
                        text: "1. Keep both devices on the same Wi-Fi or LAN. Avoid guest Wi-Fi or networks with device isolation."
                        color: "#dce6ef"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "2. Press Start, search for Windows Defender Firewall with Advanced Security, and open it."
                        color: "#dce6ef"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "3. Select Inbound Rules, then New Rule…"
                        color: "#dce6ef"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "4. Choose Port, then Next."
                        color: "#dce6ef"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "5. Select UDP, enter 9001 under Specific local ports, then Next."
                        color: "#dce6ef"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "6. Choose Allow the connection, then Next."
                        color: "#dce6ef"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "7. Check Private only, then Next."
                        color: "#dce6ef"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "8. Name the rule SMSTUDIO SRT UDP 9001, then Finish."
                        color: "#dce6ef"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "Only mark your network Private if it is trusted. Keep the firewall enabled; do not allow this on Public networks or create a router port-forwarding rule."
                        color: "#F6C56B"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "Alternatively, run PowerShell as Administrator and add this rule:"
                        color: "#dce6ef"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        Layout.fillWidth: true
                        text: 'New-NetFirewallRule -DisplayName "SMSTUDIO SRT UDP 9001" -Direction Inbound -Protocol UDP -LocalPort 9001 -Action Allow -Profile Private'
                        color: "#9FE7D5"
                        font.family: "Consolas"
                        font.pixelSize: 11
                        wrapMode: Text.WrapAnywhere
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "Then reconnect from Android Master. If it still cannot connect, check for network device isolation or ask the network administrator whether local UDP traffic is blocked."
                        color: "#dce6ef"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                }
            }

            CursorButton {
                Layout.alignment: Qt.AlignRight
                text: "GOT IT"
                implicitWidth: 110
                implicitHeight: 34
                highlighted: true
                onClicked: firewallHelpDialog.close()
            }
        }
    }

    Shortcut {
        sequence: window.emergencyLiveShortcut
        context: Qt.WindowShortcut
        enabled: window.emergencyLiveShortcut.length > 0
        onActivated: appController.emergencyAction("live")
    }
    Shortcut {
        sequence: window.emergencyAlertShortcut
        context: Qt.WindowShortcut
        enabled: window.emergencyAlertShortcut.length > 0
        onActivated: appController.emergencyAction("alert")
    }
    Shortcut {
        sequence: window.emergencyBlackShortcut
        context: Qt.WindowShortcut
        enabled: window.emergencyBlackShortcut.length > 0
        onActivated: appController.emergencyAction("black")
    }
    Shortcut {
        sequence: window.emergencyBackgroundShortcut
        context: Qt.WindowShortcut
        enabled: window.emergencyBackgroundShortcut.length > 0
        onActivated: appController.emergencyAction("background")
    }
    Shortcut {
        sequence: window.emergencyRestoreShortcut
        context: Qt.WindowShortcut
        enabled: window.emergencyRestoreShortcut.length > 0
        onActivated: appController.emergencyAction("restore")
    }

    Timer {
        id: restorePageTimer
        interval: 80
        repeat: false
        onTriggered: workspaceLoader.active = true
    }

    ListModel {
        id: navigationModel
        ListElement {
            label: "Studio"
            glyph: "ST"
        }
        ListElement {
            label: "Templates"
            glyph: "TP"
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            color: "#0d1520"
            border.color: "#202b39"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 10

                Image {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    source: "qrc:/qt/qml/SMStudio/Desktop/resources/icons/android-logo.png"
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }

                Text {
                    text: "SMSTUDIO"
                    color: "#edf5fb"
                    font.pixelSize: 12
                    font.bold: true
                    font.letterSpacing: 0.8
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 22
                    color: "#263445"
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                }

                Text {
                    text: activePage === "Studio" ? "BROADCAST" : activePage.toUpperCase()
                    color: "#b9c9d8"
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                    Layout.fillWidth: true
                }

                CursorButton {
                    text: "Refresh"
                    implicitHeight: 26
                    ToolTip.visible: hovered
                    ToolTip.text: "Disconnect SRT, refresh displays, clear temporary rendering caches, and reload this page."
                    onClicked: {
                        appController.receiver.disconnectReceiver();
                        appController.refreshWorkspace();
                        workspaceLoader.active = false;
                        restorePageTimer.restart();
                    }
                }

                StatusPill {
                    label: appController.runtimeStatus.toUpperCase()
                }
                StatusPill {
                    label: appController.receiver.status.toUpperCase()
                    accent: appController.receiver.receivingVideo ? "#52dba9" : appController.receiver.status === "Error" ? "#ef7184" : "#e9aa62"
                }
                Text {
                    text: wifiSignal.connected
                          ? wifiSignal.strengthPercent >= 0
                            ? "Wi-Fi " + wifiSignal.strengthPercent + "%"
                            : "Wi-Fi signal unavailable"
                          : "Wi-Fi --"
                    color: wifiSignal.connected && wifiSignal.strengthPercent >= 0
                           ? "#aeb8c3" : "#74808d"
                    font.pixelSize: 10
                    Layout.leftMargin: 8
                }
                Text {
                    text: "v" + appController.version
                    color: "#74808d"
                    font.pixelSize: 10
                    Layout.leftMargin: 6
                }
            }
        }

        SplitView {
            id: workspaceSplit
            Layout.fillWidth: true
            Layout.fillHeight: true
            orientation: Qt.Horizontal

            handle: Rectangle {
                implicitWidth: 5
                color: SplitHandle.pressed ? "#45d9e7" : SplitHandle.hovered ? "#2a5060" : "#101722"
            }

            Rectangle {
                id: sidebar
                SplitView.preferredWidth: 88
                SplitView.minimumWidth: 88
                SplitView.maximumWidth: 88
                color: "#0d1520"
                border.color: "#202b39"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: navigationModel
                            delegate: NavItem {
                                Layout.fillWidth: true
                                label: model.label
                                glyph: model.glyph
                                selected: model.label === window.activePage
                                onActivated: window.activePage = model.label
                            }
                        }
                    }

                    Item {
                        Layout.fillHeight: true
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: "#263445"
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62
                        radius: 6
                        color: "#102a2a"
                        border.color: "#287956"

                        Column {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                text: "STAGE 2"
                                color: "#64dca2"
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Text {
                                text: "RECEIVER"
                                color: "#64dca2"
                                font.pixelSize: 8
                                font.weight: Font.DemiBold
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: mainWorkspace
                SplitView.fillWidth: true
                SplitView.minimumWidth: 590
                color: "#111925"

                Loader {
                    id: workspaceLoader
                    anchors.fill: parent
                    anchors.margins: 14
                    sourceComponent: window.activePage === "Studio" ? studioComponent
                                     : window.activePage === "Songs" ? songsComponent
                                     : window.activePage === "Tickers" ? tickersComponent
                                     : window.activePage === "Templates" ? templatesComponent
                                     : window.activePage === "Media Library" ? mediaLibraryComponent
                                     : moduleComponent
                }
            }

            Rectangle {
                id: inspector
                SplitView.preferredWidth: 242
                SplitView.minimumWidth: 220
                SplitView.maximumWidth: 270
                color: "#0d1520"
                border.color: "#202b39"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 12

                    Text {
                        text: "MASTER"
                        color: "#e5eef7"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.1
                    }
                    Text {
                        text: "CONNECTION"
                        color: "#8395a9"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.1
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: "#263445"
                    }
                    SrtConnectionPanel {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    }
                    Text {
                        text: appController.errors.lastMessage
                        visible: text.length > 0
                        color: "#ef7184"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }

    Component {
        id: studioComponent
        AdvancedStudioWorkspace {
            settings: settingsManager
        }
    }

    Component {
        id: songsComponent
        PresentationPage {
            initialTab: "Lyrics"
        }
    }

    Component {
        id: tickersComponent
        PresentationPage {
            initialTab: "Ticker"
        }
    }

    Component {
        id: projectsComponent
        ProjectsPage {}
    }

    Component {
        id: settingsComponent
        SettingsPage {}
    }

    Component {
        id: moduleComponent
        ModulePlaceholder {
            pageName: window.activePage
        }
    }

    Component {
        id: displaysComponent
        DisplaysPage {}
    }

    Component {
        id: graphicsComponent
        GraphicsPage {}
    }

    Component {
        id: bibleComponent
        BiblePage {}
    }

    Component {
        id: worshipComponent
        PresentationPage {
            initialTab: "Announcements"
        }
    }

    Component {
        id: templatesComponent
        TemplatesPage {
            settings: settingsManager
            graphics: appController.graphics
            sceneManager: appController.scenes
            mediaLibrary: appController.mediaLibrary
            onNavigateToBroadcast: window.activePage = "Studio"
        }
    }

    Component {
        id: mediaLibraryComponent
        MediaLibraryPage {
            backgroundMode: false
        }
    }

    Component {
        id: backgroundsComponent
        MediaLibraryPage {
            backgroundMode: true
        }
    }
}
