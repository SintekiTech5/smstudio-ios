import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "components"

Item {
    id: root

    property var projects: appController.projects
    property string selectedPath: ""

    function displayName(path) {
        const parts = path.split(/[\\/]/)
        const fileName = parts.length > 0 ? parts[parts.length - 1] : path
        return fileName.replace(/\.smproj$/i, "")
    }

    FileDialog {
        id: openDialog
        title: "Open SMSTUDIO project"
        fileMode: FileDialog.OpenFile
        nameFilters: ["SMSTUDIO projects (*.smproj)"]
        onAccepted: projects.openProjectFromUi(selectedFile.toString())
    }

    FileDialog {
        id: saveDialog
        title: "Save project as"
        fileMode: FileDialog.SaveFile
        nameFilters: ["SMSTUDIO projects (*.smproj)"]
        onAccepted: projects.saveAsProject(selectedFile.toString())
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                Label {
                    text: "Projects"
                    color: "#f2f5f8"
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
                Label {
                    text: "Save scenes, graphics, transitions and display preferences for each service."
                    color: "#82909e"
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
            Label {
                text: projects.activeProjectName
                color: "#55d6be"
                font.pixelSize: 12
            }
        }

        PanelCard {
            Layout.fillWidth: true
            title: "PROJECT WORKFLOW"
            subtitle: "Project files exclude active SRT connection state."
            ColumnLayout {
                Layout.fillWidth: true
                RowLayout {
                    Layout.fillWidth: true
                    TextField {
                        id: nameField
                        Layout.fillWidth: true
                        placeholderText: "New project name"
                        text: ""
                    }
                    CursorButton {
                        text: "Create"
                        enabled: nameField.text.trim().length > 0
                        onClicked: projects.createProjectFromUi(nameField.text)
                    }
                    CursorButton {
                        text: "Open file"
                        onClicked: openDialog.open()
                    }
                    CursorButton {
                        text: "Save"
                        enabled: projects.activeProjectPath.length > 0
                        onClicked: projects.saveProjectFromUi()
                    }
                    CursorButton {
                        text: "Save as"
                        onClicked: saveDialog.open()
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    CursorButton {
                        text: "Rename active"
                        enabled: projects.activeProjectPath.length > 0
                        onClicked: {
                            if (nameField.text.trim().length > 0)
                                projects.renameProject(nameField.text)
                        }
                    }
                    CursorButton {
                        text: "Duplicate selected"
                        enabled: root.selectedPath.length > 0
                        onClicked: {
                            if (nameField.text.trim().length > 0)
                                projects.duplicateProject(root.selectedPath,
                                                          nameField.text)
                        }
                    }
                    CursorButton {
                        text: "Delete selected"
                        enabled: root.selectedPath.length > 0
                        onClicked: projects.deleteProject(root.selectedPath)
                    }
                    CursorButton {
                        text: "Recover workspace"
                        visible: projects.recoveryAvailable
                        onClicked: projects.recoverProject()
                    }
                    Item { Layout.fillWidth: true }
                }
            }
        }

        PanelCard {
            Layout.fillWidth: true
            Layout.fillHeight: true
            title: "LOCAL PROJECT LIBRARY"
            subtitle: projects.projectPaths.length + " saved project(s)"

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: projects.projectPaths
                delegate: Rectangle {
                    required property string modelData
                    width: ListView.view.width
                    height: 48
                    radius: 6
                    color: root.selectedPath === modelData ? "#1b2b35"
                                                            : hoverArea.containsMouse ? "#171d25" : "#121820"
                    border.color: root.selectedPath === modelData ? "#2b6b64" : "#252e38"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        Label {
                            Layout.fillWidth: true
                            text: root.displayName(modelData)
                            color: "#e5eaf0"
                            elide: Text.ElideRight
                        }
                        Label {
                            text: modelData === projects.activeProjectPath ? "OPEN" : "PROJECT"
                            color: modelData === projects.activeProjectPath ? "#55d6be" : "#72808c"
                            font.pixelSize: 9
                        }
                    }
                    MouseArea {
                        id: hoverArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.selectedPath = modelData
                            nameField.text = root.displayName(modelData)
                        }
                        onDoubleClicked: projects.openProjectFromUi(modelData)
                    }
                }
            }
        }

        Label {
            Layout.fillWidth: true
            visible: projects.errorMessage.length > 0
            text: projects.errorMessage
            color: "#ef8c8c"
            wrapMode: Text.WordWrap
        }
    }
}
