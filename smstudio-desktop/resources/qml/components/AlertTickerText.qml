import QtQuick

Text {
    id: root

    property var settings: ({})
    property real viewportWidth: 0
    property real viewportHeight: 0
    property real fontSizeScale: 1

    readonly property string displayText: {
        let value = String(root.settings.text || "")
        const transform = root.settings.textTransform || "None"
        if (transform === "Uppercase")
            value = value.toUpperCase()
        else if (transform === "Lowercase")
            value = value.toLowerCase()
        else if (transform === "Capitalize") {
            value = value.replace(/(^|\s)(\S)/g, function(match, space, character) {
                return space + character.toUpperCase()
            })
        }
        const isolate = root.settings.textDirection === "Right-to-Left"
                ? "\u2067" : "\u2066"
        return isolate + value + "\u2069"
    }

    text: root.displayText
    color: root.settings.textColor || "#FFFFFFFF"
    opacity: {
        const value = root.settings.textOpacity === undefined
                ? 100 : Number(root.settings.textOpacity)
        return Math.max(0, Math.min(100, value)) / 100
    }
    font.family: root.settings.fontFamily || "Arial"
    font.pixelSize: Math.max(14,
                             (Number(root.settings.fontSize) || 50)
                             * root.fontSizeScale)
    font.weight: {
        const weight = root.settings.fontWeight || "Semibold"
        if (weight === "Light")
            return Font.Light
        if (weight === "Regular")
            return Font.Normal
        if (weight === "Medium")
            return Font.Medium
        if (weight === "Bold")
            return Font.Bold
        return Font.DemiBold
    }
    font.letterSpacing: Number(root.settings.letterSpacing) || 0
    font.underline: root.settings.textDecoration === "Underline"
    font.strikeout: root.settings.textDecoration === "Strikethrough"
    horizontalAlignment: {
        const alignment = root.settings.textAlignment || "Left"
        if (alignment === "Center")
            return Text.AlignHCenter
        if (alignment === "Right")
            return Text.AlignRight
        return Text.AlignLeft
    }
    verticalAlignment: {
        const alignment = root.settings.verticalAlignment || "Center"
        if (alignment === "Top")
            return Text.AlignTop
        if (alignment === "Bottom")
            return Text.AlignBottom
        return Text.AlignVCenter
    }
    wrapMode: root.settings.textOverflow === "Wrap"
              || (root.settings.textOverflow !== "Ellipsis"
                  && root.settings.textWrapping === true)
              ? Text.WordWrap : Text.NoWrap
    elide: root.settings.textOverflow === "Ellipsis"
           ? Text.ElideRight : Text.ElideNone
    lineHeight: Number(root.settings.lineHeight) || 1.0
    lineHeightMode: Text.ProportionalHeight
    clip: true
    width: {
        if (root.viewportWidth <= 0)
            return implicitWidth
        const overflow = root.settings.textOverflow || "Clip"
        const wraps = overflow === "Wrap"
                || (overflow !== "Ellipsis"
                    && root.settings.textWrapping === true)
        if (wraps || overflow === "Ellipsis")
            return root.viewportWidth
        if ((root.settings.textAlignment || "Left") === "Left")
            return implicitWidth
        return Math.max(root.viewportWidth, implicitWidth)
    }
    height: root.viewportHeight > 0 ? root.viewportHeight : implicitHeight
}
