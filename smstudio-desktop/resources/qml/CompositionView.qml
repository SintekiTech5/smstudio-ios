import QtQuick

Item {
    id: root
    clip: true

    property var composition: null
    property var graphics: null
    property var sceneManager: null
    property var backgroundPlayback: null
    property string bus: "program"
    property string fillMode: "Fit"

    readonly property var activeScene: !sceneManager ? null
                                         : bus === "preview"
                                           ? sceneManager.previewScene
                                           : sceneManager.programScene
    readonly property var transitionEngine: sceneManager
                                            ? sceneManager.transitions : null
    readonly property bool transitioning: bus === "program"
                                           && transitionEngine
                                           && transitionEngine.active
    readonly property real progress: transitionEngine
                                     ? transitionEngine.progress : 1
    readonly property string transitionStyle: transitionEngine
                                              ? transitionEngine.style : "Cut"

    CompositionScene {
        id: programScene
        anchors.fill: parent
        composition: root.composition
        graphics: root.graphics
        sceneState: root.activeScene
        sceneManager: root.sceneManager
        backgroundPlayback: root.backgroundPlayback
        bus: root.bus
        fillMode: root.fillMode
        programFrozen: root.bus === "program"
                       && root.sceneManager
                       && root.sceneManager.programFrozen
        opacity: !root.transitioning || root.transitionStyle === "Cut"
                 ? 1
                 : root.transitionStyle === "Dissolve"
                   ? root.progress
                   : root.transitionStyle === "Fade to black"
                     ? 0
                     : 1
        x: root.transitioning && root.transitionStyle === "Slide"
           ? root.width * (1 - root.progress) : 0
    }

    CompositionScene {
        id: previousScene
        anchors.fill: parent
        composition: root.composition
        graphics: root.graphics
        sceneState: root.sceneManager
                    ? root.sceneManager.previousProgramScene : null
        sceneManager: root.sceneManager
        backgroundPlayback: root.backgroundPlayback
        bus: "program"
        fillMode: root.fillMode
        programFrozen: root.sceneManager && root.sceneManager.programFrozen
        visible: root.transitioning
                 && (root.transitionStyle === "Dissolve"
                     || root.transitionStyle === "Slide"
                     || root.transitionStyle === "Wipe"
                     || root.transitionStyle === "Fade"
                     || root.transitionStyle === "Fade to black")
        opacity: root.transitionStyle === "Dissolve"
                 ? 1 - root.progress
                 : root.transitionStyle === "Fade"
                   ? (root.progress < 0.5 ? 1 : 0)
                   : 1
        x: root.transitionStyle === "Slide"
           ? -root.width * root.progress : 0
    }

    Item {
        anchors.fill: parent
        clip: true
        visible: root.transitioning && root.transitionStyle === "Wipe"

        Item {
            width: root.width * root.progress
            height: root.height
            clip: true
            CompositionScene {
                width: root.width
                height: root.height
                composition: root.composition
                graphics: root.graphics
                sceneState: root.activeScene
                sceneManager: root.sceneManager
                backgroundPlayback: root.backgroundPlayback
                bus: "program"
                fillMode: root.fillMode
                programFrozen: root.sceneManager && root.sceneManager.programFrozen
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        visible: root.transitioning
                 && (root.transitionStyle === "Fade"
                     || root.transitionStyle === "Fade to black"
                     || root.transitionStyle === "Fade from black")
        opacity: root.transitionStyle === "Fade from black"
                 ? 1 - root.progress
                 : root.transitionStyle === "Fade to black"
                   ? root.progress
                   : root.progress < 0.5
                     ? root.progress * 2 : (1 - root.progress) * 2
    }

}
