import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import SMStudio.Video 1.0
import "components"

Item {
    id: root
    clip: true

    property var composition: null
    property var graphics: null
    property var sceneManager: null
    property var sceneState: null
    property var backgroundPlayback: null
    property string bus: "program"
    property bool programFrozen: false
    property string fillMode: "Fit"
    property real backgroundOpacity: 1
    property int animatedBackgroundTick: 0
    readonly property var activeComposition: root.sceneState || root.composition
    readonly property var activeGraphics: root.sceneState || root.graphics
    readonly property var activeLayers: root.sceneState
                                         ? root.sceneState.layers : root.graphics
    readonly property bool hasVisibleBibleVerseLayer: {
        if (root.sceneState) {
            const layers = root.sceneState.layers || []
            for (let i = 0; i < layers.length; ++i) {
                if (layers[i].layerType === "bibleVerse"
                        && layers[i].visible !== false) {
                    return true
                }
            }
            return false
        }
        if (!root.graphics)
            return false
        for (let i = 0; i < root.graphics.layerCount; ++i) {
            const layer = root.graphics.layerAt(i)
            if (layer.layerType === "bibleVerse" && layer.visible)
                return true
        }
        return false
    }
    readonly property bool showCompositionScripture: root.activeComposition
                                                       && root.activeComposition.hasScripture
                                                       && !root.hasVisibleBibleVerseLayer
    readonly property string activeMode: root.activeGraphics
                                         ? root.activeGraphics.compositionMode
                                         : "Camera with graphics"
    readonly property string activeBackgroundColor: root.activeGraphics
                                                     ? root.activeGraphics.backgroundColor
                                                     : "#080b10"
    readonly property var activeBackgroundGradient: root.activeGraphics
                                                       ? root.activeGraphics.backgroundGradient
                                                       : ({})
    readonly property var activeBackgroundFrame: root.sceneState
                                                  ? root.sceneState.backgroundFrame
                                                  : (root.bus === "preview"
                                                     && root.backgroundPlayback
                                                     ? root.backgroundPlayback.previewFrame
                                                     : (root.composition
                                                        ? root.composition.backgroundFrame : null))
    readonly property var activeCameraFrame: root.sceneState
                                             && root.sceneState.cameraFrame
                                             ? root.sceneState.cameraFrame
                                             : (root.composition
                                                ? root.composition.frame : null)
    readonly property bool activeHasBackground: root.sceneState
                                                 ? root.sceneState.hasBackground
                                                 : (root.bus === "preview"
                                                    && root.backgroundPlayback
                                                    ? root.backgroundPlayback.hasPreviewFrame
                                                    : (root.composition
                                                       && root.composition.hasBackground))
    function findAnimatedBackgroundLayer() {
        if (root.sceneState) {
            const layers = root.sceneState.layers || []
            for (let i = 0; i < layers.length; ++i) {
                if (layers[i].templateBehavior === "animated-background"
                        && layers[i].visible !== false)
                    return layers[i]
            }
        } else if (root.graphics) {
            for (let i = 0; i < root.graphics.layerCount; ++i) {
                const layer = root.graphics.layerAt(i)
                if (layer.templateBehavior === "animated-background"
                        && layer.visible)
                    return layer
            }
        }
        return null
    }
    readonly property var animatedBackgroundLayer: root.findAnimatedBackgroundLayer()
    readonly property int animatedBackgroundIntervalMs: {
        const configured = Number(
            String(root.animatedBackgroundLayer
                   ? root.animatedBackgroundLayer.behaviorValue : "").split("|")[0])
        return Number.isFinite(configured) && configured >= 500
                ? Math.min(60000, configured) : 1000
    }

    Timer {
        interval: root.animatedBackgroundIntervalMs
        repeat: true
        running: root.animatedBackgroundLayer !== null
        onTriggered: ++root.animatedBackgroundTick
    }

    Rectangle {
        anchors.fill: parent
        z: -2
        color: root.activeBackgroundColor
    }

    Rectangle {
        anchors.fill: parent
        z: -1.5
        visible: root.activeBackgroundGradient
                 && root.activeBackgroundGradient.enabled === true
        gradient: Gradient {
            orientation: root.activeBackgroundGradient
                         && root.activeBackgroundGradient.orientation === "Horizontal"
                         ? Gradient.Horizontal : Gradient.Vertical
            GradientStop {
                position: 0
                color: root.activeBackgroundGradient
                       ? root.activeBackgroundGradient.startColor || root.activeBackgroundColor
                       : root.activeBackgroundColor
            }
            GradientStop {
                position: 1
                color: root.activeBackgroundGradient
                       ? root.activeBackgroundGradient.endColor || root.activeBackgroundColor
                       : root.activeBackgroundColor
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        z: -0.5
        visible: root.animatedBackgroundLayer !== null
        color: ["#082F49", "#312E81", "#164E63", "#3F1D38"][
                   root.animatedBackgroundTick % 4]
        Behavior on color {
            ColorAnimation {
                duration: Math.min(1200, root.animatedBackgroundIntervalMs)
                easing.type: Easing.InOutCubic
            }
        }
    }

    VideoFrameItem {
        id: previousBackgroundSurface
        z: -1
        anchors.fill: parent
        fillMode: VideoFrameItem.Fill
        opacity: 1 - root.backgroundOpacity
        visible: root.bus === "program" && root.composition
                 && !root.sceneState
                 && root.composition.hasPreviousBackground
                 && root.backgroundOpacity < 1

        Component.onCompleted: {
            if (root.composition)
                setFrame(root.composition.previousBackgroundFrame)
        }
    }

    VideoFrameItem {
        id: backgroundSurface
        z: -1
        anchors.fill: parent
        fillMode: VideoFrameItem.Fill
        opacity: root.backgroundOpacity
        visible: root.activeHasBackground && root.activeMode !== "Camera only"

        Component.onCompleted: {
            if (root.activeHasBackground && root.activeBackgroundFrame)
                setFrame(root.activeBackgroundFrame)
        }
    }

    NumberAnimation {
        id: backgroundFade
        target: root
        property: "backgroundOpacity"
        from: 0
        to: 1
        duration: root.composition
                  ? root.composition.backgroundTransitionDurationMs : 350
        easing.type: Easing.OutCubic
    }

    VideoFrameItem {
        id: videoSurface
        z: 0
        fillMode: root.fillMode === "Fill"
                  ? VideoFrameItem.Fill : VideoFrameItem.Fit
        visible: root.activeMode !== "Full-screen background"
                 && root.activeMode !== "Full-screen announcement"
                 && root.activeMode !== "Scripture presentation"
        x: root.activeMode === "Split-screen"
           ? 0
           : root.activeMode === "Picture-in-picture"
             ? root.width * 0.66 : 0
        y: root.activeMode === "Picture-in-picture"
           ? root.height * 0.62 : 0
        width: root.activeMode === "Split-screen"
               ? root.width * 0.5
               : root.activeMode === "Picture-in-picture"
                 ? root.width * 0.30 : root.width
        height: root.activeMode === "Picture-in-picture"
                ? root.height * 0.30 : root.height

        Component.onCompleted: {
            if (root.activeCameraFrame)
                setFrame(root.activeCameraFrame)
        }
    }

    Rectangle {
        visible: root.activeMode === "Picture-in-picture"
        z: 1
        x: videoSurface.x - 2
        y: videoSurface.y - 2
        width: videoSurface.width + 4
        height: videoSurface.height + 4
        color: "transparent"
        border.color: "#f4f6f8"
        border.width: 2
    }

    Rectangle {
        visible: root.activeMode === "Split-screen"
        z: 0
        x: root.width / 2
        width: root.width / 2
        height: root.height
        color: "#151b23"
        Text {
            anchors.centerIn: parent
            text: "SECOND SOURCE"
            color: "#667482"
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
    }

    Repeater {
        model: root.activeLayers

        delegate: Item {
            id: layerItem

            property var layerData: modelData !== undefined ? modelData : model
            property string shapeType: String(layerData.shapeType || "rectangle")
            property color backgroundColor: layerData.backgroundColor || "#00000000"
            property color borderColor: layerData.borderColor || "#FFFFFFFF"
            property bool outlineEnabled: layerData.outlineEnabled === true
            property real borderWidth: layerData.layerType === "shape"
                                       && !outlineEnabled
                                       ? 0 : Number(layerData.borderWidth) || 0
            property real cornerRadius: Number(layerData.cornerRadius) || 0
            property bool entered: false
            property bool exiting: false
            property bool activationReady: false
            property bool durationExpired: false
            property real animationProgress: 0
            property real exitProgress: 1
            property int behaviorTick: 0
            readonly property real activationAtMs: Number(layerData.animationStartAtMs) > 0
                                                  ? Number(layerData.animationStartAtMs)
                                                  : Date.now()
                                                    + Math.max(0, Number(layerData.activeAfterMs) || 0)
            readonly property real activeUntilMs: activationAtMs
                                                  + Math.max(
                                                      0,
                                                      Number(layerData.activeDurationMs) || 0)
            property var behaviorStartTime: new Date()
            property real creditsOffsetY: root.height
            readonly property var behaviorSegments:
                String(layerData.behaviorValue || "").split("|")
            readonly property int behaviorIntervalMs: {
                const configured = Number(behaviorSegments[0])
                if (layerData.templateBehavior === "date-time")
                    return 1000
                if (layerData.templateBehavior === "sponsor-rotation"
                        || layerData.templateBehavior === "slide-rotation")
                    return Number.isFinite(configured) && configured >= 500
                            ? Math.min(60000, configured) : 5000
                if (layerData.templateBehavior === "audio-visualizer")
                    return 120
                if (layerData.templateBehavior === "animated-background") {
                    return Number.isFinite(configured) && configured >= 500
                            ? Math.min(60000, configured) : 1000
                }
                return 1000
            }
            readonly property string renderedText: {
                const behavior = layerData.templateBehavior
                if (behavior === "date-time") {
                    const now = new Date(behaviorStartTime.getTime()
                                         + behaviorTick * behaviorIntervalMs)
                    const dateFormat = behaviorSegments[0] || "yyyy-MM-dd"
                    const timeFormat = behaviorSegments[1] || "hh:mm:ss"
                    return String(layerData.content)
                            .replace("{date}", Qt.formatDate(now, dateFormat))
                            .replace("{time}", Qt.formatTime(now, timeFormat))
                }
                if (behavior === "sponsor-rotation"
                        || behavior === "slide-rotation") {
                    const values = behaviorSegments.slice(1)
                    if (values.length > 0)
                        return values[behaviorTick % values.length]
                }
                if (behavior === "instant-replay") {
                    return String(layerData.content).replace(
                        "{camera}", behaviorSegments[0] || "CAM 1")
                }
                return String(layerData.content)
            }
            property real baseX: layerData.x * root.width
            property real baseY: layerData.y * root.height
            property real baseHeight: layerData.height * root.height
            readonly property real bounceTravel: Math.min(48, root.height * 0.12)
            property bool songTextLayer: layerData.layerName === "Song lyrics"
            property bool templateLayer:
                String(layerData.layerName || "").indexOf("Event template: ") === 0
            property string entranceSlideDirection:
                String(layerData.entranceSlideDirection || "Left")
            property real songMaxFontSize:
                Math.max(8, Number(layerData.fontSize) || 50)
            property real songAvailableHeight: positionedAboveTicker
                                              ? Math.max(0, tickerRegion.y - 10)
                                              : root.height
            property real dragOffsetX: 0
            property real dragOffsetY: 0
            property real entryAnimationStartProgress: 0
            property real animationReplayGeneration:
                Number(layerData.animationReplayGeneration) || 0
            property bool layerVisible: layerData.visible !== false
                                        && activationReady && !durationExpired
            property bool presentationTextLayer: layerData.layerType === "text"
                                                || layerData.layerType === "bibleVerse"
            property bool positionedAboveTicker: presentationTextLayer
                                                  && tickerRegion.visible
            property real layoutY: positionedAboveTicker
                                   ? Math.max(
                                       0, tickerRegion.y + tickerTranslate.y
                                          - 10 - height)
                                   : songTextLayer
                                     ? Math.max(0, Math.min(
                                         baseY + dragOffsetY
                                             + (baseHeight - height) / 2,
                                         root.height - height))
                                   : (layerData.layerType === "bibleVerse"
                                      ? Math.max(0, Math.min(
                                          baseY + dragOffsetY
                                              - (height - baseHeight) / 2,
                                          root.height - height))
                                      : baseY + dragOffsetY)

            x: baseX + dragOffsetX
               + (layerVisible && layerData.entranceAnimation === "Slide"
                  ? entranceSlideDirection === "Left"
                    ? -(baseX + width) * (1 - animationProgress)
                    : entranceSlideDirection === "Right"
                      ? (root.width - baseX) * (1 - animationProgress) : 0
                  : 0)
               + (exiting && layerData.exitAnimation === "Slide"
                  ? width * (1 - exitProgress) : 0)
            y: layoutY
               + (layerData.templateBehavior === "credits" ? creditsOffsetY : 0)
               + (layerVisible && layerData.entranceAnimation === "Slide"
                  ? entranceSlideDirection === "Top"
                    ? -(layoutY + height) * (1 - animationProgress)
                    : entranceSlideDirection === "Bottom"
                      ? (root.height - layoutY) * (1 - animationProgress) : 0
                  : 0)
               + (layerVisible && layerData.entranceAnimation === "Bounce"
                  ? Math.max(0, Math.min(
                        root.height - height,
                        layoutY + bounceTravel * (1 - animationProgress))) - layoutY
                  : 0)
               + (exiting && layerData.exitAnimation === "Slide"
                  ? height * (1 - exitProgress) : 0)
               + (exiting && layerData.exitAnimation === "Bounce"
                  ? bounceTravel * (1 - exitProgress) : 0)
            width: layerData.width * root.width
            height: songTextLayer
                    ? Math.min(songAvailableHeight,
                               Math.max(root.height * 0.12,
                                        songTextMeasurement.implicitHeight + 24))
                    : layerData.layerType === "bibleVerse"
                      ? Math.min(root.height,
                                 Math.max(baseHeight, layerText.implicitHeight + 24))
                      : baseHeight
            rotation: (Number(layerData.rotation) || 0)
                      + (layerVisible && layerData.entranceAnimation === "Rotate"
                         ? 360 * (1 - animationProgress)
                         : exiting && layerData.exitAnimation === "Rotate"
                           ? 360 * (1 - exitProgress) : 0)
            opacity: root.activeMode !== "Camera only" && (layerVisible || exiting)
                     ? layerData.opacity
                       * (layerVisible
                          && (layerData.entranceAnimation === "Fade"
                              || layerData.entranceAnimation === "Dissolve")
                          ? animationProgress
                          : exiting
                            && (layerData.exitAnimation === "Fade"
                                || layerData.exitAnimation === "Dissolve")
                            ? exitProgress : 1)
                     : 0
            scale: layerVisible
                   && layerData.entranceAnimation === "Bounce"
                   ? 0.35 + 0.65 * animationProgress
                   : layerVisible && layerData.entranceAnimation === "Pulse"
                     ? 1 + 0.18 * Math.sin(Math.PI * animationProgress)
                   : layerVisible && layerData.entranceAnimation === "Zoom"
                     ? 0.6 + 0.4 * animationProgress
                   : exiting && layerData.exitAnimation === "Bounce"
                     ? 0.35 + 0.65 * exitProgress
                   : exiting && layerData.exitAnimation === "Pulse"
                     ? 1 + 0.18 * Math.sin(Math.PI * (1 - exitProgress))
                   : exiting && layerData.exitAnimation === "Zoom"
                     ? 0.6 + 0.4 * exitProgress : 1
            visible: root.activeMode !== "Camera only"
                     && (layerVisible || exiting)
            z: layerData.layerType === "background" ? -1 : 2
            transformOrigin: Item.Center

            function activateLayer() {
                entryAnimationStartProgress =
                        layerData.entranceAnimation === "None"
                        ? 1
                        : 0
                animationProgress = entryAnimationStartProgress
                entered = true
                activationReady = true
            }

            function restartEntranceAnimation() {
                if (!layerVisible || layerData.entranceAnimation === "None")
                    return
                entryAnimationStartProgress = 0
                animationProgress = 0
                entryAnimation.restart()
            }

            Component.onCompleted: {
                const now = Date.now()
                if (Number(layerData.activeDurationMs) > 0
                        && now >= activeUntilMs) {
                    durationExpired = true
                } else if (activationAtMs <= now) {
                    activateLayer()
                } else {
                    activationTimer.start()
                }
            }
            onLayerVisibleChanged: {
                if (!layerVisible && entered && layerData.exitAnimation !== "None") {
                    exiting = true
                    exitProgress = 1
                    exitAnimation.restart()
                    exitTimer.restart()
                } else {
                    exiting = false
                    exitTimer.stop()
                }
            }
            onAnimationReplayGenerationChanged: restartEntranceAnimation()

            Behavior on opacity {
                enabled: !layerItem.templateLayer
                NumberAnimation {
                    duration: layerData.animationDurationMs
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on x {
                enabled: !layerDragArea.pressed
                         && !entryAnimation.running && !exitAnimation.running
                NumberAnimation { duration: layerData.animationDurationMs }
            }
            Behavior on y {
                enabled: !layerDragArea.pressed
                         && !entryAnimation.running && !exitAnimation.running
                NumberAnimation { duration: layerData.animationDurationMs }
            }

            Timer {
                id: activationTimer
                interval: Math.max(1, layerItem.activationAtMs - Date.now())
                repeat: false
                onTriggered: layerItem.activateLayer()
            }

            Timer {
                interval: Math.max(1, layerItem.activeUntilMs - Date.now())
                repeat: false
                running: layerItem.layerVisible
                         && Number(layerData.activeDurationMs) > 0
                onTriggered: layerItem.durationExpired = true
            }

            NumberAnimation {
                id: entryAnimation
                target: layerItem
                property: "animationProgress"
                from: layerItem.entryAnimationStartProgress
                to: 1
                duration: Math.max(
                    1,
                    (Number(layerData.animationDurationMs) || 350)
                        * (1 - layerItem.entryAnimationStartProgress))
                loops: layerData.animationRepeat ? Animation.Infinite : 1
                running: layerItem.layerVisible
                easing.type: layerData.entranceAnimation === "Bounce"
                             ? Easing.OutBounce
                             : layerData.entranceAnimation === "Pulse"
                               ? Easing.Linear : Easing.OutCubic
            }

            NumberAnimation {
                id: exitAnimation
                target: layerItem
                property: "exitProgress"
                from: 1
                to: 0
                duration: Math.max(1, Number(layerData.animationDurationMs) || 350)
                easing.type: layerData.exitAnimation === "Bounce"
                             ? Easing.InBounce : Easing.InCubic
            }

            Timer {
                interval: layerItem.behaviorIntervalMs
                repeat: true
                running: layerItem.layerVisible
                         && (layerItem.layerData.templateBehavior === "date-time"
                             || layerItem.layerData.templateBehavior === "sponsor-rotation"
                             || layerItem.layerData.templateBehavior === "slide-rotation"
                             || layerItem.layerData.templateBehavior === "audio-visualizer"
                             || layerItem.layerData.templateBehavior === "animated-background")
                onTriggered: ++layerItem.behaviorTick
            }

            NumberAnimation {
                target: layerItem
                property: "creditsOffsetY"
                from: root.height
                to: -layerItem.height
                duration: {
                    const speed = Number(layerItem.behaviorSegments[0]) || 36
                    return Math.max(1000,
                                    Math.round((root.height + layerItem.height)
                                               / Math.max(8, speed) * 1000))
                }
                loops: Animation.Infinite
                running: layerItem.layerVisible && layerItem.entered
                         && layerItem.layerData.templateBehavior === "credits"
            }

            Timer {
                id: exitTimer
                interval: layerData.animationDurationMs
                repeat: false
                onTriggered: layerItem.exiting = false
            }

            Rectangle {
                id: layerBackground
                anchors.fill: parent
                color: layerData.backgroundColor
                border.color: layerData.borderColor
                border.width: layerData.borderWidth
                radius: layerData.layerType === "bibleVerse" ? 14 : 0
                visible: layerData.layerType !== "image"
                         && layerData.layerType !== "qrCode"
                         && layerData.layerType !== "background"
                         && layerData.layerType !== "shape"
            }

            MultiEffect {
                anchors.fill: layerBackground
                source: layerData.layerType === "shape"
                        ? shapeCanvas : layerBackground
                z: -1
                autoPaddingEnabled: true
                shadowEnabled: layerData.shadowBlur > 0
                shadowColor: layerData.shadowColor
                shadowBlur: layerData.shadowBlur
                shadowHorizontalOffset: layerData.shadowX
                shadowVerticalOffset: layerData.shadowY
            }

            Canvas {
                id: shapeCanvas
                anchors.fill: parent
                visible: layerData.layerType === "shape"
                Component.onCompleted: requestPaint()
                onPaint: {
                    const context = getContext("2d")
                    context.clearRect(0, 0, width, height)
                    context.beginPath()
                    context.fillStyle = layerItem.backgroundColor
                    context.strokeStyle = layerItem.borderColor
                    context.lineWidth = Number(layerItem.borderWidth) || 0
                    context.lineJoin = "round"
                    context.lineCap = "round"
                    const inset = context.lineWidth / 2
                    const left = inset
                    const right = width - inset
                    const top = inset
                    const bottom = height - inset
                    const centerX = width / 2
                    const centerY = height / 2
                    const polygon = function(points) {
                        context.moveTo(points[0][0], points[0][1])
                        for (let i = 1; i < points.length; ++i)
                            context.lineTo(points[i][0], points[i][1])
                        context.closePath()
                    }
                    switch (layerItem.shapeType) {
                    case "circle": {
                        const side = Math.min(right - left, bottom - top)
                        context.arc(centerX, centerY, side / 2, 0, 2 * Math.PI)
                        break
                    }
                    case "square": {
                        const side = Math.min(right - left, bottom - top)
                        const radius = Math.max(0, Math.min(
                            layerItem.cornerRadius * side, side / 2))
                        if (radius === 0) {
                            context.rect(centerX - side / 2, centerY - side / 2,
                                         side, side)
                        } else {
                            const x = centerX - side / 2
                            const y = centerY - side / 2
                            context.moveTo(x + radius, y)
                            context.lineTo(x + side - radius, y)
                            context.quadraticCurveTo(x + side, y, x + side, y + radius)
                            context.lineTo(x + side, y + side - radius)
                            context.quadraticCurveTo(
                                x + side, y + side, x + side - radius, y + side)
                            context.lineTo(x + radius, y + side)
                            context.quadraticCurveTo(x, y + side, x, y + side - radius)
                            context.lineTo(x, y + radius)
                            context.quadraticCurveTo(x, y, x + radius, y)
                            context.closePath()
                        }
                        break
                    }
                    case "rectangle": {
                        const rectWidth = right - left
                        const rectHeight = bottom - top
                        const radius = Math.max(0, Math.min(
                            layerItem.cornerRadius * Math.min(rectWidth, rectHeight),
                            rectWidth / 2, rectHeight / 2))
                        if (radius === 0) {
                            context.rect(left, top, rectWidth, rectHeight)
                        } else {
                            context.moveTo(left + radius, top)
                            context.lineTo(right - radius, top)
                            context.quadraticCurveTo(right, top, right, top + radius)
                            context.lineTo(right, bottom - radius)
                            context.quadraticCurveTo(
                                right, bottom, right - radius, bottom)
                            context.lineTo(left + radius, bottom)
                            context.quadraticCurveTo(
                                left, bottom, left, bottom - radius)
                            context.lineTo(left, top + radius)
                            context.quadraticCurveTo(left, top, left + radius, top)
                            context.closePath()
                        }
                        break
                    }
                    case "triangle":
                        polygon([[centerX, top], [right, bottom], [left, bottom]])
                        break
                    case "horizontal-line":
                        context.moveTo(left, centerY)
                        context.lineTo(right, centerY)
                        break
                    case "vertical-line":
                        context.moveTo(centerX, top)
                        context.lineTo(centerX, bottom)
                        break
                    case "vertical-lines":
                        for (let i = 1; i <= 3; ++i) {
                            const lineX = left + (right-left) * i / 4
                            context.moveTo(lineX, top)
                            context.lineTo(lineX, bottom)
                        }
                        break
                    case "trapezium":
                        polygon([[left + (right-left)*0.2, top],
                                 [right - (right-left)*0.2, top],
                                 [right, bottom], [left, bottom]])
                        break
                    case "parallelogram":
                        polygon([[left + (right-left)*0.2, top],
                                 [right, top],
                                 [right - (right-left)*0.2, bottom],
                                 [left, bottom]])
                        break
                    case "diamond":
                        polygon([[centerX, top], [right, centerY],
                                 [centerX, bottom], [left, centerY]])
                        break
                    case "arrow":
                        polygon([[left, centerY-height*0.18],
                                 [right-width*0.28, centerY-height*0.18],
                                 [right-width*0.28, top],
                                 [right, centerY],
                                 [right-width*0.28, bottom],
                                 [right-width*0.28, centerY+height*0.18],
                                 [left, centerY+height*0.18]])
                        break
                    case "pentagon":
                    case "hexagon":
                    case "star": {
                        const count = layerItem.shapeType === "pentagon" ? 5
                                    : layerItem.shapeType === "hexagon" ? 6 : 10
                        const radius = Math.min(right-left, bottom-top) / 2
                        for (let i = 0; i < count; ++i) {
                            const angle = -Math.PI / 2 + i * 2 * Math.PI / count
                            const scale = layerItem.shapeType === "star" && i % 2
                                    ? 0.44 : 1
                            const x = centerX + Math.cos(angle) * radius * scale
                            const y = centerY + Math.sin(angle) * radius * scale
                            if (i === 0)
                                context.moveTo(x, y)
                            else
                                context.lineTo(x, y)
                        }
                        context.closePath()
                        break
                    }
                    default:
                        context.rect(left, top, right - left, bottom - top)
                    }
                    if (layerItem.shapeType !== "horizontal-line"
                            && layerItem.shapeType !== "vertical-line"
                            && layerItem.shapeType !== "vertical-lines")
                        context.fill()
                    if (context.lineWidth > 0)
                        context.stroke()
                }
            }

            Connections {
                target: layerItem
                function onShapeTypeChanged() { shapeCanvas.requestPaint() }
                function onBackgroundColorChanged() { shapeCanvas.requestPaint() }
                function onBorderColorChanged() { shapeCanvas.requestPaint() }
                function onBorderWidthChanged() { shapeCanvas.requestPaint() }
                function onOutlineEnabledChanged() { shapeCanvas.requestPaint() }
                function onCornerRadiusChanged() { shapeCanvas.requestPaint() }
            }

            Image {
                id: layerImage
                anchors.fill: parent
                source: layerData.imageSource
                visible: layerData.layerType === "image"
                         || layerData.layerType === "background"
                         || layerData.layerType === "qrCode"
                fillMode: layerData.layerType === "background"
                          ? Image.PreserveAspectCrop
                          : (layerData.layerType === "image"
                             && layerData.aspectLocked === false
                             ? Image.Stretch : Image.PreserveAspectFit)
                sourceClipRect: layerData.layerType === "image"
                                && layerData.imageWidth > 0
                                && layerData.imageHeight > 0
                                ? Qt.rect(layerData.cropX * layerData.imageWidth,
                                          layerData.cropY * layerData.imageHeight,
                                          layerData.cropWidth * layerData.imageWidth,
                                          layerData.cropHeight * layerData.imageHeight)
                                : undefined
                smooth: true
                cache: true
            }

            Text {
                id: songTextMeasurement
                width: Math.max(0, layerItem.width - 24)
                text: layerItem.songTextLayer ? layerItem.renderedText : ""
                visible: false
                font.family: layerData.fontFamily
                font.pixelSize: layerItem.songMaxFontSize
                font.weight: Font.Black
                lineHeight: layerData.lineSpacing
                lineHeightMode: Text.ProportionalHeight
                wrapMode: Text.WordWrap
            }

            Text {
                id: layerText
                anchors.fill: parent
                anchors.margins: layerItem.templateLayer
                                 ? (layerItem.backgroundColor.a > 0 ? 8 : 0)
                                 : layerItem.positionedAboveTicker
                                   || layerData.layerType === "bibleVerse" ? 0 : 12
                text: layerItem.renderedText
                visible: layerData.layerType !== "image"
                         && layerData.layerType !== "background"
                         && layerData.layerType !== "qrCode"
                         && layerData.layerType !== "ticker"
                color: layerData.textColor
                font.family: layerData.fontFamily
                font.pixelSize: layerItem.songTextLayer
                                 ? layerItem.songMaxFontSize : layerData.fontSize
                fontSizeMode: layerData.layerType === "bibleVerse"
                              ? Text.FixedSize : Text.Fit
                minimumPixelSize: layerItem.songTextLayer ? 8 : 1
                font.weight: layerData.layerName === "Song lyrics"
                             ? Font.Black : layerData.fontWeight
                font.italic: layerData.fontItalic
                font.underline: layerData.underline
                horizontalAlignment: layerData.alignment === "Center"
                                     ? Text.AlignHCenter
                                     : layerData.alignment === "Right"
                                       ? Text.AlignRight
                                       : layerData.alignment === "Justify"
                                         ? Text.AlignJustify : Text.AlignLeft
                verticalAlignment: layerItem.positionedAboveTicker
                                   ? Text.AlignBottom : Text.AlignVCenter
                lineHeight: layerItem.songTextLayer
                            ? layerData.lineSpacing
                            : font.pixelSize * layerData.lineSpacing
                lineHeightMode: layerItem.songTextLayer
                                ? Text.ProportionalHeight : Text.FixedHeight
                wrapMode: Text.WrapAnywhere
                style: layerData.borderWidth > 0 ? Text.Outline : Text.Normal
                styleColor: layerData.borderColor
                clip: true
            }

            Text {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 12
                text: layerData.subtitle
                visible: layerData.subtitle.length > 0
                color: layerData.textColor
                font.family: layerData.fontFamily
                font.pixelSize: Math.max(12, layerData.fontSize * 0.55)
                horizontalAlignment: layerData.alignment === "Center"
                                     ? Text.AlignHCenter
                                     : layerData.alignment === "Right"
                                       ? Text.AlignRight
                                       : layerData.alignment === "Justify"
                                         ? Text.AlignJustify : Text.AlignLeft
                elide: Text.ElideRight
            }

            Item {
                anchors.fill: parent
                clip: true
                visible: layerData.layerType === "ticker"

                Text {
                    id: tickerText
                    text: layerItem.renderedText
                    color: layerData.textColor
                    font.family: layerData.fontFamily
                    font.pixelSize: layerData.fontSize
                    font.weight: layerData.fontWeight
                    width: implicitWidth
                    anchors.verticalCenter: parent.verticalCenter

                    NumberAnimation on x {
                        from: parent.width
                        to: -tickerText.width
                        duration: Math.max(
                            1000, Math.round(
                                (parent.width + tickerText.width)
                                / layerData.tickerSpeed * 1000))
                        loops: Animation.Infinite
                        running: layerData.visible
                    }
                }
            }

            Item {
                id: visualizer
                anchors.fill: parent
                anchors.margins: 12
                visible: layerData.templateBehavior === "audio-visualizer"
                Repeater {
                    id: visualizerBars
                    model: Math.max(4, Math.min(
                        32, Number(layerItem.behaviorSegments[0]) || 16))
                    delegate: Rectangle {
                        required property int index
                        width: visualizer.width / (visualizerBars.count * 1.5)
                        height: visualizer.height
                                * (0.12 + Math.abs(Math.sin(
                                      layerItem.behaviorTick * 0.55 + index * 0.8))
                                   * 0.48)
                        x: index * visualizer.width / visualizerBars.count
                        y: visualizer.height - height
                        radius: width / 2
                        color: ["#22D3EE", "#34D399", "#A78BFA", "#F59E0B"][
                                   index % 4]
                    }
                }
            }

            MouseArea {
                id: layerDragArea
                anchors.fill: parent
                enabled: root.bus === "preview" && !layerData.locked
                hoverEnabled: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property real pressX: 0
                property real pressY: 0
                property real itemX: 0
                property real itemY: 0

                onPressed: function(mouse) {
                    const point = mapToItem(root, mouse.x, mouse.y)
                    pressX = point.x
                    pressY = point.y
                    itemX = layerItem.x
                    itemY = layerItem.y
                }
                onPositionChanged: function(mouse) {
                    if (!pressed)
                        return
                    const point = mapToItem(root, mouse.x, mouse.y)
                    const nextX = Math.max(0, Math.min(
                        root.width - layerItem.width, itemX + point.x - pressX))
                    const nextY = Math.max(0, Math.min(
                        root.height - layerItem.height, itemY + point.y - pressY))
                    layerItem.dragOffsetX = nextX - layerItem.baseX
                    layerItem.dragOffsetY = nextY - layerItem.baseY
                }
                onReleased: {
                    if (root.graphics && layerItem.layerData.layerId) {
                        const layerId = layerItem.layerData.layerId
                        const positionUpdated = root.graphics.setLayerProperty(
                            layerId, "x",
                            Math.max(0, Math.min(
                                1 - layerItem.layerData.width,
                                layerItem.x / root.width)))
                                && root.graphics.setLayerProperty(
                            layerId, "y",
                            Math.max(0, Math.min(
                                1 - layerItem.layerData.height,
                                layerItem.y / root.height)))
                        if (positionUpdated && root.sceneManager)
                            root.sceneManager.syncProgramLayer(layerId)
                    }
                    layerItem.dragOffsetX = 0
                    layerItem.dragOffsetY = 0
                }
            }
        }
    }

    Item {
        id: scriptureLayer
        z: 8
        clip: true
        visible: root.activeComposition
                 && (root.activeComposition.hasScripture || opacity > 0.01)
        opacity: root.showCompositionScripture ? 1 : 0
        x: root.activeComposition && root.activeComposition.scriptureOverlay
           ? root.width * 0.08 : root.width * 0.05
        y: root.activeComposition && root.activeComposition.scriptureOverlay
           ? root.height * 0.60 : root.height * 0.10
        width: root.width * (root.activeComposition
                            && root.activeComposition.scriptureOverlay ? 0.84 : 0.90)
        height: root.height * (root.activeComposition
                               && root.activeComposition.scriptureOverlay ? 0.34 : 0.80)
        Behavior on opacity {
            NumberAnimation {
                duration: root.activeComposition
                          && root.activeComposition.scriptureAnimation === "Fade"
                          ? root.activeComposition.scriptureAnimationDurationMs : 0
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            z: -1
            anchors.fill: parent
            color: root.activeComposition
                   ? root.activeComposition.scripturePanelColor : "transparent"
            radius: root.activeComposition && root.activeComposition.scriptureOverlay ? 12 : 4
        }

        ColumnLayout {
            id: scriptureTextColumn
            z: 2
            anchors.fill: parent
            anchors.margins: root.activeComposition
                             && root.activeComposition.scriptureOverlay ? 22 : 34
            spacing: 4

            Text {
                id: scriptureText
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 0
                text: root.activeComposition
                      ? root.activeComposition.scriptureText : ""
                color: root.activeComposition
                       ? root.activeComposition.scriptureTextColor : "#FFFFFFFF"
                font.family: root.activeComposition
                             ? root.activeComposition.scriptureFontFamily : "Georgia"
                font.pixelSize: root.activeComposition
                                ? root.activeComposition.scriptureFontSize
                                      * root.height / 720 : 40
                fontSizeMode: Text.Fit
                minimumPixelSize: 10
                font.weight: root.activeComposition
                             ? root.activeComposition.scriptureFontWeight : Font.Medium
                horizontalAlignment: !root.activeComposition
                                     || root.activeComposition.scriptureAlignment === "Center"
                                     ? Text.AlignHCenter
                                     : root.activeComposition.scriptureAlignment === "Right"
                                       ? Text.AlignRight : Text.AlignLeft
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                lineHeight: root.activeComposition
                            ? root.activeComposition.scriptureLineSpacing : 1.2
                lineHeightMode: Text.ProportionalHeight
                style: Text.Normal
                clip: true
            }

            Text {
                Layout.fillWidth: true
                visible: false
                color: root.activeComposition
                       ? root.activeComposition.scriptureReferenceColor : "#FF55D6BE"
                font.family: root.activeComposition
                             ? root.activeComposition.scriptureFontFamily : "Georgia"
                font.pixelSize: root.activeComposition
                                ? root.activeComposition.scriptureReferenceFontSize
                                      * root.height / 720 : 24
                fontSizeMode: Text.Fit
                minimumPixelSize: 10
                font.weight: Font.DemiBold
                horizontalAlignment: !root.activeComposition
                                     || root.activeComposition.scriptureAlignment === "Center"
                                     ? Text.AlignHCenter
                                     : root.activeComposition.scriptureAlignment === "Right"
                                       ? Text.AlignRight : Text.AlignLeft
                wrapMode: Text.WordWrap
                clip: true
            }
        }

        MultiEffect {
            anchors.fill: scriptureText
            source: scriptureText
            autoPaddingEnabled: true
            shadowEnabled: root.activeComposition
                           && root.activeComposition.scriptureShadowBlur > 0
            shadowColor: root.activeComposition
                         ? root.activeComposition.scriptureShadowColor : "#99000000"
            shadowBlur: root.activeComposition
                        ? root.activeComposition.scriptureShadowBlur : 12
            shadowVerticalOffset: 3
            z: 1
        }
    }

    Item {
        id: presentationCard
        z: 9
        property var card: root.activeComposition
                    ? root.activeComposition.presentationCard : ({})
        visible: card.body !== undefined && card.body.length > 0
        x: card.fullScreen ? 0 : root.width * 0.08
        y: card.fullScreen ? 0 : root.height * 0.58
        width: card.fullScreen ? root.width : root.width * 0.84
        height: card.fullScreen ? root.height : root.height * 0.34

        Rectangle {
            anchors.fill: parent
            color: presentationCard.card.backgroundColor || "#CC101820"
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: presentationCard.card.fullScreen ? 48 : 24
            spacing: Math.max(12, root.height * 0.018)
            Text {
                Layout.fillWidth: true
                visible: (presentationCard.card.title || "").length > 0
                text: presentationCard.card.title || ""
                color: presentationCard.card.textColor || "#FFFFFFFF"
                font.family: presentationCard.card.fontFamily || "Segoe UI"
                font.pixelSize: Math.max(18, (presentationCard.card.fontSize || 48)
                                         * root.height / 720 * 0.45)
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }
            Text {
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: presentationCard.card.body || ""
                color: presentationCard.card.textColor || "#FFFFFFFF"
                font.family: presentationCard.card.fontFamily || "Segoe UI"
                font.pixelSize: Math.max(16, (presentationCard.card.fontSize || 48)
                                         * root.height / 720)
                font.weight: Font.Medium
                horizontalAlignment: (presentationCard.card.alignment || "Center") === "Left"
                                     ? Text.AlignLeft
                                     : (presentationCard.card.alignment || "Center") === "Right"
                                       ? Text.AlignRight : Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                lineHeight: 1.15
                lineHeightMode: Text.ProportionalHeight
            }
            Text {
                Layout.fillWidth: true
                visible: (presentationCard.card.section || "").length > 0
                text: presentationCard.card.section || ""
                color: presentationCard.card.textColor || "#FFFFFFFF"
                opacity: 0.82
                font.family: presentationCard.card.fontFamily || "Segoe UI"
                font.pixelSize: Math.max(14, (presentationCard.card.fontSize || 48)
                                         * root.height / 720 * 0.35)
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    Item {
        id: tickerRegion
        z: 10
        property var ticker: root.activeComposition ? root.activeComposition.tickerOverlay : ({})
        visible: ticker.visible === true
        x: root.width * (ticker.x !== undefined ? ticker.x : 0)
        y: root.height * (ticker.y !== undefined ? ticker.y : 0.88)
        width: root.width * (ticker.width !== undefined ? ticker.width : 1)
        height: Math.max(42, root.height * 0.085)
        clip: true
        opacity: ticker.exiting === true
                 || (ticker.entering === true
                     && ticker.entranceAnimation === "Fade") ? 0 : 1
        Behavior on opacity {
            NumberAnimation {
                duration: tickerRegion.ticker.animationDurationMs || 350
                easing.type: Easing.OutCubic
            }
        }
        transform: Translate {
            id: tickerTranslate
            y: tickerRegion.ticker.exiting === true
               && tickerRegion.ticker.exitAnimation === "Slide"
               || tickerRegion.ticker.entering === true
                  && tickerRegion.ticker.entranceAnimation === "Slide"
               ? tickerRegion.height : 0
            Behavior on y {
                NumberAnimation {
                    duration: tickerRegion.ticker.animationDurationMs || 350
                    easing.type: Easing.OutCubic
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            color: tickerRegion.ticker.transparent === true
                   ? "transparent"
                   : (tickerRegion.ticker.backgroundColor || "#B3000000")
        }
        AlertTickerText {
            id: programTickerText
            settings: tickerRegion.ticker
            viewportWidth: tickerRegion.width
            viewportHeight: tickerRegion.height
            fontSizeScale: root.height / 720
            y: 0
        }
        NumberAnimation {
            id: tickerAnimation
            target: programTickerText
            property: "x"
            from: tickerRegion.ticker.direction === "Right"
                  ? -programTickerText.width : tickerRegion.width
            to: tickerRegion.ticker.direction === "Right"
                ? tickerRegion.width : -programTickerText.width
            duration: Math.max(1000, Math.round(
                (tickerRegion.width + programTickerText.width)
                / Math.max(20, tickerRegion.ticker.speed || 100) * 1000))
            loops: Animation.Infinite
            running: tickerRegion.visible
            paused: tickerRegion.ticker.paused === true
        }
    }

    Item {
        id: timerRegion
        z: 11
        property var timerDisplay: root.activeComposition ? root.activeComposition.timerOverlay : ({})
        property bool blinkOn: true
        visible: timerDisplay.text !== undefined && timerDisplay.text.length > 0
        opacity: timerDisplay.completed === true
                 && timerDisplay.alertAnimation === "Blink"
                 ? (blinkOn ? 1 : 0.25) : 1
        x: root.width * (timerDisplay.x !== undefined ? timerDisplay.x : 0.35)
        y: root.height * (timerDisplay.y !== undefined ? timerDisplay.y : 0.38)
        width: root.width * 0.3
        height: root.height * 0.2
        Timer {
            interval: 350
            repeat: true
            running: timerRegion.visible
                     && timerRegion.timerDisplay.completed === true
                     && timerRegion.timerDisplay.alertAnimation === "Blink"
            onTriggered: timerRegion.blinkOn = !timerRegion.blinkOn
        }
        Rectangle {
            anchors.fill: parent
            color: timerRegion.timerDisplay.backgroundColor || "#B3000000"
        }
        Text {
            anchors.fill: parent
            anchors.margins: 12
            text: timerRegion.timerDisplay.text || ""
            color: timerRegion.timerDisplay.textColor || "#FFFFFFFF"
            font.family: timerRegion.timerDisplay.fontFamily || "Arial"
            font.pixelSize: Math.max(20, (timerRegion.timerDisplay.fontSize || 72)
                                     * root.height / 720)
            font.weight: Font.Bold
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    Rectangle {
        anchors.fill: parent
        z: 20
        color: "black"
        visible: root.activeComposition && root.activeComposition.blackedOut
    }

    Connections {
        target: root.composition
        function onFrameReady(frame) {
            if (root.bus === "preview" || !root.programFrozen)
                videoSurface.setFrame(frame)
        }
        function onBackgroundFrameChanged() {
            if (root.bus === "program") {
                if (root.composition.hasBackground)
                    backgroundSurface.setFrame(root.composition.backgroundFrame)
                else
                    backgroundSurface.clearFrame()
                if (root.composition.hasBackground
                        && root.backgroundOpacity === 0)
                    backgroundFade.restart()
            }
        }
        function onBackgroundTransitionStarted() {
            if (root.bus !== "program")
                return
            if (root.composition.hasPreviousBackground)
                previousBackgroundSurface.setFrame(
                            root.composition.previousBackgroundFrame)
            else
                previousBackgroundSurface.clearFrame()
            root.backgroundOpacity = 0
        }
    }

    Connections {
        target: root.backgroundPlayback
        function onPreviewFrameChanged() {
            if (root.bus !== "preview")
                return
            const frame = root.backgroundPlayback.previewFrame
            if (root.backgroundPlayback.hasPreviewFrame)
                backgroundSurface.setFrame(frame)
            else
                backgroundSurface.clearFrame()
        }
    }

    onActiveBackgroundFrameChanged: {
        if (root.activeHasBackground)
            backgroundSurface.setFrame(root.activeBackgroundFrame)
        else
            backgroundSurface.clearFrame()
    }

    onActiveCameraFrameChanged: {
        if (activeCameraFrame && (bus === "preview" || programFrozen))
            videoSurface.setFrame(activeCameraFrame)
    }

    onProgramFrozenChanged: {
        if (!programFrozen && composition && composition.hasFrame)
            videoSurface.setFrame(composition.frame)
    }
}
