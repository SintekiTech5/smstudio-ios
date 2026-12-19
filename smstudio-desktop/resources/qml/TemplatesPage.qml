pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "components"

Item {
    id: templatesPage

    property string activeTemplate: "Sunday services"
    property var templateLayersByName: ({})
    property var templateMetadataByName: ({})
    property var customTemplates: []
    property var favoriteTemplates: []
    property string activeCategory: "All"
    property string searchText: ""
    property alias editorDialog: editDialog
    property var settings: null
    property var graphics: null
    property var sceneManager: null
    property var mediaLibrary: null
    property string statusMessage: ""

    signal editTemplate(string templateName)
    signal navigateToBroadcast()
    Component.onCompleted: templatesPage.loadSavedTemplates()

    function loadSavedTemplates() {
        if (!templatesPage.settings) {
            templatesPage.statusMessage = "Template storage is unavailable."
            return
        }
        let state = templatesPage.settings.value("templates/libraryState", null)
        if (state !== null && state !== undefined) {
            try {
                state = JSON.parse(JSON.stringify(state))
            } catch (error) {
                templatesPage.statusMessage =
                        "Saved template library data could not be decoded: "
                        + String(error)
                return
            }
            if (typeof state !== "object" || Array.isArray(state)
                    || !state.layers || typeof state.layers !== "object"
                    || Array.isArray(state.layers)
                    || !state.metadata || typeof state.metadata !== "object"
                    || Array.isArray(state.metadata)) {
                templatesPage.statusMessage = "Saved template library data is invalid."
                return
            }
            templatesPage.templateLayersByName = state.layers
            templatesPage.templateMetadataByName = state.metadata
            templatesPage.customTemplates = Array.isArray(state.custom)
                    ? state.custom : []
            templatesPage.favoriteTemplates = Array.isArray(state.favorites)
                    ? state.favorites : []
            return
        }
        let saved = templatesPage.settings.value("templates/eventLayouts", null)
        if (saved === null || saved === undefined) {
            templatesPage.templateLayersByName = ({})
            return
        }
        try {
            saved = JSON.parse(JSON.stringify(saved))
        } catch (error) {
            templatesPage.statusMessage =
                    "Saved template data could not be decoded: " + String(error)
            return
        }
        if (!saved || typeof saved !== "object" || Array.isArray(saved)) {
            templatesPage.statusMessage = "Saved template data is invalid."
            return
        }
        templatesPage.templateLayersByName = saved
    }

    function layersForTemplate(templateName) {
        const saved = templatesPage.templateLayersByName[templateName]
        return Array.isArray(saved) ? saved : templatesPage.defaultLayersFor(templateName)
    }

    function unprefixedLayerLabel(templateName, label) {
        const prefix = "Event template: " + templateName + " / "
        let result = String(label || "")
        while (result.indexOf(prefix) === 0)
            result = result.substring(prefix.length)
        return result
    }

    function currentGraphicsForEditing(templateName) {
        if (!templatesPage.graphics)
            return []

        const canvasWidth = 640
        const canvasHeight = 360
        const imageTypes = ["image", "background", "qrCode"]
        const shapeTypes = ["shape"]
        const textTypes = ["text", "lowerThird", "announcement", "bibleVerse",
                           "ticker", "alert", "countdown"]
        const layers = []
        for (let i = 0; i < templatesPage.graphics.layerCount; ++i) {
            const layer = templatesPage.graphics.layerAt(i)
            if (!layer || layer.visible === false)
                continue
            const isImage = imageTypes.indexOf(layer.layerType) >= 0
            const isShape = shapeTypes.indexOf(layer.layerType) >= 0
            if (!isImage && !isShape && textTypes.indexOf(layer.layerType) < 0)
                continue
            if (isImage && !layer.imageSource)
                continue

            layers.push({
                "kind": isImage ? "image" : isShape ? "shape" : "text",
                "label": layer.layerName || (isImage ? "Image Layer" : "Text Layer"),
                "source": isImage ? layer.imageSource : "",
                "textContent": isImage ? "" : (layer.content || ""),
                "xPos": Number(layer.x) * canvasWidth,
                "yPos": Number(layer.y) * canvasHeight,
                "wSize": Number(layer.width) * canvasWidth,
                "hSize": Number(layer.height) * canvasHeight,
                "cropX": layer.layerType === "image" ? Number(layer.cropX) || 0 : 0,
                "cropY": layer.layerType === "image" ? Number(layer.cropY) || 0 : 0,
                "cropWidth": layer.layerType === "image"
                             ? Number(layer.cropWidth) || 1 : 1,
                "cropHeight": layer.layerType === "image"
                              ? Number(layer.cropHeight) || 1 : 1,
                "imageWidth": Number(layer.imageWidth) || 0,
                "imageHeight": Number(layer.imageHeight) || 0,
                "imageObject": layer.layerType === "image",
                "shapeType": layer.shapeType || "rectangle",
                "outlineColor": layer.borderColor || "#FFFFFFFF",
                "outlineWidth": Number(layer.borderWidth) || 0,
                "outlineEnabled": layer.outlineEnabled === true,
                "cornerRadius": Number(layer.cornerRadius) || 0,
                "opacity": Number.isFinite(Number(layer.opacity))
                           ? Number(layer.opacity) : 1,
                "groupId": layer.groupId || "",
                "activeAfterMs": Number(layer.activeAfterMs) || 0,
                "activeDurationMs": Number(layer.activeDurationMs) || 0,
                "animationRepeat": layer.animationRepeat === true,
                "trimWhitespace": false,
                "aspectLocked": layer.aspectLocked !== false,
                "rotation": Number(layer.rotation) || 0,
                "canvasWidth": canvasWidth,
                "canvasHeight": canvasHeight,
                "textColor": layer.textColor || "#FFFFFFFF",
                "bgColor": layer.backgroundColor || "#00000000",
                "fontFamily": layer.fontFamily || "Arial",
                "fontSize": Number(layer.fontSize) || 22,
                "fontWeight": Number(layer.fontWeight) || 75,
                "alignment": layer.alignment || "Center",
                "entranceAnimation": layer.entranceAnimation || "Fade",
                "entranceSlideDirection": layer.entranceSlideDirection || "Left",
                "exitAnimation": layer.exitAnimation || "Fade",
                "animationDurationMs": Number(layer.animationDurationMs) || 550,
                "fitToContent": false
            })
        }

        const templatePrefix = "Event template: " + templateName + " /"
        const matchingLayers = layers.filter(function(layer) {
            return layer.label.indexOf(templatePrefix) === 0
        })
        return matchingLayers.length > 0 ? matchingLayers : layers
    }

    function layersForEditing(templateName) {
        const hasSavedLayers = Object.prototype.hasOwnProperty.call(
            templatesPage.templateLayersByName, templateName)
        const layers = templatesPage.layersForTemplate(templateName).map(
            function(layer) {
                const copy = Object.assign({}, layer)
                if (hasSavedLayers) {
                    copy.label = templatesPage.unprefixedLayerLabel(
                        templateName, copy.label)
                }
                return copy
            })
        if (hasSavedLayers)
            return layers

        const currentLayers = templatesPage.currentGraphicsForEditing(templateName)
        for (let i = 0; i < currentLayers.length; ++i) {
            const currentLayer = Object.assign({}, currentLayers[i])
            currentLayer.label = templatesPage.unprefixedLayerLabel(
                templateName, currentLayer.label)

            const matchingIndex = layers.findIndex(function(layer) {
                return layer.kind === currentLayer.kind
                        && layer.label === currentLayer.label
            })
            if (matchingIndex >= 0) {
                layers[matchingIndex] = Object.assign(
                    {}, layers[matchingIndex], currentLayer)
            } else {
                layers.push(currentLayer)
            }
        }
        return layers
    }

    onEditTemplate: function(templateName) {
        templatesPage.editorDialog.openForTemplate(
            templateName,
            templatesPage.layersForEditing(templateName),
            templatesPage.metadataForTemplate(templateName))
    }

    function defaultTemplateFor(name) {
        for (let i = 0; i < templateCards.length; ++i) {
            if (templateCards[i].name === name)
                return templateCards[i]
        }
        return null
    }

    function metadataForTemplate(name) {
        const defaults = templatesPage.defaultTemplateFor(name)
        const custom = templatesPage.customTemplates.find(function(item) {
            return item.name === name
        })
        const base = defaults || custom || ({})
        const saved = templatesPage.templateMetadataByName[name] || ({})
        return Object.assign({}, base, saved)
    }

    function allTemplateCards() {
        const cards = templateCards.slice(0, 5)
        for (let i = 0; i < templatesPage.customTemplates.length; ++i)
            cards.push(templatesPage.customTemplates[i])
        return cards.map(function(card) {
            return Object.assign({}, card, templatesPage.templateMetadataByName[card.name] || ({}))
        })
    }

    function filteredTemplateCards() {
        const query = templatesPage.searchText.trim().toLowerCase()
        return templatesPage.allTemplateCards().filter(function(card) {
            const matchesCategory = templatesPage.activeCategory === "All"
                    || card.category === templatesPage.activeCategory
            const matchesSearch = query.length === 0
                    || (card.name + " " + card.subtitle + " " + card.category)
                       .toLowerCase().indexOf(query) >= 0
            const matchesFavorites = !templatesPage.favoritesOnly
                    || templatesPage.favoriteTemplates.indexOf(card.name) >= 0
            return matchesCategory && matchesSearch && matchesFavorites
        })
    }

    property bool favoritesOnly: false

    function persistLibraryState(layers, metadata, custom, favorites) {
        if (!templatesPage.settings) {
            templatesPage.statusMessage = "Template storage is unavailable."
            return false
        }
        const state = {
            "layers": layers,
            "metadata": metadata,
            "custom": custom,
            "favorites": favorites
        }
        if (!templatesPage.settings.setValue("templates/libraryState", state)) {
            templatesPage.statusMessage = "Could not save the template library."
            return false
        }
        templatesPage.templateLayersByName = layers
        templatesPage.templateMetadataByName = metadata
        templatesPage.customTemplates = custom
        templatesPage.favoriteTemplates = favorites
        return true
    }

    function hasTemplateOverride(name) {
        return Object.prototype.hasOwnProperty.call(templatesPage.templateLayersByName, name)
                || Object.prototype.hasOwnProperty.call(templatesPage.templateMetadataByName, name)
    }

    function toggleFavorite(name) {
        const favorites = templatesPage.favoriteTemplates.slice()
        const index = favorites.indexOf(name)
        if (index >= 0)
            favorites.splice(index, 1)
        else
            favorites.push(name)
        if (templatesPage.persistLibraryState(templatesPage.templateLayersByName,
                                              templatesPage.templateMetadataByName,
                                              templatesPage.customTemplates, favorites)) {
            templatesPage.statusMessage = index >= 0
                    ? name + " removed from favorites."
                    : name + " added to favorites."
        }
    }

    function openNewTemplate() {
        const layer = textLayer("Title", "NEW TEMPLATE", 0.12, 0.36, 0.76, 0.24,
                                38, "#FFFFFFFF", "#00000000", "Center", "Fade")
        templatesPage.editorDialog.openForTemplate("", [layer], {
            "category": "General",
            "behavior": "static",
            "behaviorValue": ""
        })
    }

    function removeCustomTemplate(name) {
        const custom = templatesPage.customTemplates.filter(function(item) {
            return item.name !== name
        })
        const layers = Object.assign({}, templatesPage.templateLayersByName)
        const metadata = Object.assign({}, templatesPage.templateMetadataByName)
        const favorites = templatesPage.favoriteTemplates.filter(function(item) {
            return item !== name
        })
        delete layers[name]
        delete metadata[name]
        if (templatesPage.persistLibraryState(layers, metadata, custom, favorites))
            templatesPage.statusMessage = name + " deleted."
    }

    function restoreDefaultTemplate(name) {
        const layers = Object.assign({}, templatesPage.templateLayersByName)
        const metadata = Object.assign({}, templatesPage.templateMetadataByName)
        delete layers[name]
        delete metadata[name]
        if (templatesPage.persistLibraryState(layers, metadata,
                                              templatesPage.customTemplates,
                                              templatesPage.favoriteTemplates))
            templatesPage.statusMessage = name + " restored to its default."
    }

    function textLayer(label, text, x, y, width, height, size, color, background,
                       alignment, entrance, exitAnimation, duration) {
        const designWidth = 640
        const designHeight = 360
        return {
            "kind": "text",
            "label": label,
            "source": "",
            "textContent": text,
            "xPos": designWidth * x,
            "yPos": designHeight * y,
            "wSize": designWidth * width,
            "hSize": designHeight * height,
            "canvasWidth": designWidth,
            "canvasHeight": designHeight,
            "textColor": color,
            "bgColor": background,
            "fontSize": size,
            "fontWeight": 75,
            "alignment": alignment,
            "entranceAnimation": entrance,
            "exitAnimation": exitAnimation || "Fade",
            "animationDurationMs": duration || 550
        }
    }

    function defaultLayersFor(templateName) {
        switch (templateName) {
        case "Sunday services":
            return [
                textLayer("Service title", "SUNDAY WORSHIP", 0.08, 0.12, 0.84, 0.18,
                          42, "#FFFFFFFF", "#B30A1822", "Center", "Fade", "Zoom", 850),
                textLayer("Service details", "WELCOME  |  SERVICE BEGINS", 0.12, 0.72,
                          0.76, 0.14, 25, "#FFFFFFFF", "#CC0A1822",
                          "Center", "Slide", "Dissolve", 700)
            ]
        case "Worship sessions":
            return [
                textLayer("Worship heading", "WORSHIP", 0.08, 0.08, 0.84, 0.18,
                          48, "#FFFFFFFF", "#00000000",
                          "Center", "Zoom", "Fade", 800),
                textLayer("Lyric line", "LET EVERY HEART SING", 0.08, 0.70, 0.84, 0.18,
                          32, "#FFFFFFFF", "#CC111827",
                          "Center", "Slide", "Dissolve", 750)
            ]
        case "Conferences":
            return [
                textLayer("Conference title", "LEADERSHIP CONFERENCE", 0.06, 0.12,
                          0.88, 0.18, 38, "#FFFFFFFF", "#CC101827",
                          "Center", "Bounce", "Fade", 900),
                textLayer("Speaker names", "SPEAKER 1  |  SPEAKER 2", 0.10, 0.72,
                          0.80, 0.14, 25, "#FFFFFFFF", "#CC075985",
                          "Center", "Slide", "Zoom", 700)
            ]
        case "Special programmes":
            return [
                textLayer("Event label", "SPECIAL PROGRAMME", 0.08, 0.14, 0.84, 0.18,
                          40, "#FFFFFFFF", "#CC7C2D12",
                          "Center", "Dissolve", "Fade", 800),
                textLayer("Event details", "A MOMENT TO GATHER", 0.12, 0.70,
                          0.76, 0.16, 26, "#FFFFFFFF", "#B3071622",
                          "Center", "Slide", "Zoom", 750)
            ]
        case "Sermons":
            return [
                textLayer("Sermon title", "THE WORD", 0.10, 0.16, 0.80, 0.20,
                          48, "#FFFFFFFF", "#B3121725",
                          "Center", "Fade", "Zoom", 800),
                textLayer("Scripture reference", "TODAY'S MESSAGE  |  JOHN 3:16", 0.08,
                          0.72, 0.84, 0.14, 24, "#FFFFFFFF", "#CC1E293B",
                          "Center", "Slide", "Dissolve", 700)
            ]
        case "Prayer sessions":
            return [
                textLayer("Prayer heading", "A TIME OF PRAYER", 0.08, 0.16, 0.84, 0.20,
                          42, "#FFFFFFFF", "#B30C2340", "Center", "Fade"),
                textLayer("Prayer prompt", "BE STILL  |  SEEK  |  GIVE THANKS", 0.08,
                          0.72, 0.84, 0.14, 24, "#FFFFFFFF", "#CC0C2340",
                          "Center", "Slide")
            ]
        case "Announcements":
            return [
                textLayer("Announcement heading", "ANNOUNCEMENT", 0.08, 0.12, 0.84, 0.18,
                          40, "#FFFFFFFF", "#CC4C1D95", "Center", "Fade"),
                textLayer("Announcement details", "PLEASE JOIN US AFTER THE SERVICE", 0.08,
                          0.72, 0.84, 0.14, 23, "#FFFFFFFF", "#CC111827",
                          "Center", "Slide")
            ]
        case "Offering and giving information":
            return [
                textLayer("Giving heading", "GIVING", 0.10, 0.14, 0.80, 0.18,
                          44, "#FFFFFFFF", "#CC713F12", "Center", "Fade"),
                textLayer("Giving details", "GIVE WITH GRATITUDE", 0.10, 0.72,
                          0.80, 0.14, 26, "#FFFFFFFF", "#CC1F2937", "Center", "Slide")
            ]
        case "Welcome & Service Schedule":
            return [
                textLayer("Welcome", "WELCOME TO WORSHIP", 0.08, 0.16, 0.84, 0.18,
                          40, "#FFFFFFFF", "#B30A1822", "Center", "Fade"),
                textLayer("Service time", "{date}  |  {time}", 0.12, 0.72, 0.76, 0.14,
                          24, "#FFFFFFFF", "#CC0A1822", "Center", "Slide")
            ]
        case "Countdown Timer":
            return [
                textLayer("Countdown", "SERVICE STARTS IN", 0.10, 0.24, 0.80, 0.18,
                          34, "#FFFFFFFF", "#B30A1822", "Center", "Fade"),
                textLayer("Countdown value", "01:00", 0.18, 0.48, 0.64, 0.25,
                          58, "#FFFFFFFF", "#CC0A1822", "Center", "Zoom")
            ]
        case "Scrolling Announcement":
            return [
                textLayer("Announcement ticker", "PLEASE JOIN US AFTER THE SERVICE",
                          0.0, 0.84, 1.0, 0.12, 23, "#FFFFFFFF", "#CC111827",
                          "Center", "Slide")
            ]
        case "Closing Credits":
            return [
                textLayer("Credits", "THANK YOU FOR WORSHIPPING WITH US\n"
                          + "MAY GOD BLESS YOU\nSEE YOU NEXT WEEK",
                          0.12, 0.30, 0.76, 0.46, 28, "#FFFFFFFF", "#B30A1822",
                          "Center", "Fade")
            ]
        case "Sponsor Rotation":
            return [
                textLayer("Sponsor", "PROUDLY PRESENTED BY\nCOMMUNITY PARTNER",
                          0.12, 0.36, 0.76, 0.28, 32, "#FFFFFFFF", "#CC075985",
                          "Center", "Fade")
            ]
        case "Service Slides":
            return [
                textLayer("Slide rotation", "LET EVERY HEART SING",
                          0.08, 0.38, 0.84, 0.24, 38, "#FFFFFFFF", "#CC111827",
                          "Center", "Fade")
            ]
        case "Instant Replay":
            return [
                textLayer("Replay label", "INSTANT REPLAY  |  {camera}",
                          0.10, 0.08, 0.80, 0.14, 24, "#FFFFFFFF", "#CCB91C1C",
                          "Center", "Fade")
            ]
        case "Audio Visualizer":
            return [
                textLayer("Audio visualizer", "LIVE WORSHIP",
                          0.10, 0.76, 0.80, 0.12, 22, "#FFFFFFFF", "#00000000",
                          "Center", "Fade")
            ]
        case "Animated Background":
            return [
                textLayer("Animated background", "WORSHIP",
                          0.12, 0.38, 0.76, 0.24, 42, "#FFFFFFFF", "#B30A1822",
                          "Center", "Fade")
            ]
        case "Lower Third":
            return [
                textLayer("Speaker name", "PASTOR JOHN DOE", 0.06, 0.76, 0.58, 0.10,
                          26, "#FFFFFFFF", "#CC0A1822", "Left", "Slide"),
                textLayer("Speaker role", "SENIOR PASTOR", 0.06, 0.86, 0.58, 0.08,
                          17, "#D1FAE5", "#B30A1822", "Left", "Fade")
            ]
        default:
            return []
        }
    }

    function saveTemplateLayers(templateName, layers, metadata) {
        const name = templateName.trim()
        if (name.length === 0 || name.length > 80) {
            editDialog.saveErrorMessage = "Template names must be 1 to 80 characters."
            templatesPage.statusMessage = editDialog.saveErrorMessage
            return
        }
        const duplicate = templatesPage.allTemplateCards().some(function(card) {
            return card.name.toLowerCase() === name.toLowerCase()
                    && card.name !== editDialog.originalTemplateName
        })
        if (duplicate) {
            editDialog.saveErrorMessage = "A template with that name already exists."
            templatesPage.statusMessage = editDialog.saveErrorMessage
            return
        }
        if (!Array.isArray(layers) || layers.length === 0 || layers.length > 64) {
            editDialog.saveErrorMessage = "Templates must contain between 1 and 64 layers."
            templatesPage.statusMessage = editDialog.saveErrorMessage
            return
        }
        const supportedBehaviors = [
            "static", "ticker", "date-time", "countdown", "credits",
            "sponsor-rotation", "slide-rotation", "instant-replay",
            "audio-visualizer", "animated-background"
        ]
        if (!metadata || supportedBehaviors.indexOf(metadata.behavior) < 0
                || String(metadata.behaviorValue || "").length > 4096) {
            editDialog.saveErrorMessage = "Template behavior settings are invalid or too long."
            templatesPage.statusMessage = editDialog.saveErrorMessage
            return
        }
        const updated = Object.assign({}, templatesPage.templateLayersByName)
        const updatedMetadata = Object.assign({}, templatesPage.templateMetadataByName)
        const updatedCustom = templatesPage.customTemplates.slice()
        const previousCustomIndex = updatedCustom.findIndex(function(item) {
            return item.name === editDialog.originalTemplateName
        })
        let updatedFavorites = templatesPage.favoriteTemplates.slice()
        updated[name] = layers.map(function(layer) {
            const normalizedLayer = Object.assign({}, layer)
            normalizedLayer.label = templatesPage.unprefixedLayerLabel(
                name, normalizedLayer.label)
            return normalizedLayer
        })
        updatedMetadata[name] = metadata
        if (!templatesPage.defaultTemplateFor(name)) {
            if (previousCustomIndex >= 0
                    && editDialog.originalTemplateName !== name) {
                delete updated[editDialog.originalTemplateName]
                delete updatedMetadata[editDialog.originalTemplateName]
                updatedFavorites = updatedFavorites.map(function(item) {
                    return item === editDialog.originalTemplateName ? name : item
                })
            }
            const customRecord = {
                "name": name,
                "subtitle": "User-created production template.",
                "badge": "CUSTOM TEMPLATE",
                "accent": "#06B6D4",
                "category": metadata.category || "General",
                "kind": "overlay"
            }
            if (previousCustomIndex >= 0)
                updatedCustom.splice(previousCustomIndex, 1, customRecord)
            else
                updatedCustom.push(customRecord)
        }
        if (!templatesPage.persistLibraryState(updated, updatedMetadata, updatedCustom,
                                              updatedFavorites))
            return
        templatesPage.activeTemplate = name
        templatesPage.activeCategory = "All"
        templatesPage.searchText = ""
        editDialog.saveSucceeded = true
        templatesPage.statusMessage = name + " saved permanently."
    }

    function useTemplate(templateName) {
        const metadata = templatesPage.metadataForTemplate(templateName)
        if (metadata.kind === "transition") {
            if (!templatesPage.settings
                    || !templatesPage.settings.setValue(
                        "studio/defaultTransition", metadata.transitionStyle)) {
                templatesPage.statusMessage = "Could not save the selected transition."
                return
            }
            templatesPage.statusMessage =
                    metadata.transitionStyle + " is selected for the next Take."
            templatesPage.navigateToBroadcast()
            return
        }
        const layers = templatesPage.layersForTemplate(templateName)
        if (!templatesPage.graphics || !templatesPage.sceneManager) {
            templatesPage.statusMessage = "Preview graphics are unavailable."
            return
        }
        if (metadata.kind === "layout") {
            if (!templatesPage.sceneManager.setPreviewCompositionMode(
                        metadata.compositionMode)) {
                templatesPage.statusMessage =
                        templatesPage.graphics.errorMessage
                        || "Could not stage this camera layout in Preview."
                return
            }
            templatesPage.statusMessage =
                    templateName + " is staged in Preview. Update Live when ready."
            templatesPage.navigateToBroadcast()
            return
        }
        if (layers.length === 0) {
            templatesPage.statusMessage = "This template has no layers to use."
            return
        }

        for (let i = 0; i < layers.length; ++i) {
            if (layers[i].kind !== "text" && layers[i].kind !== "image"
                    && layers[i].kind !== "shape") {
                templatesPage.statusMessage =
                    "This layer type cannot be staged as a graphic overlay."
                return
            }
            if (layers[i].kind === "image" && !layers[i].source) {
                templatesPage.statusMessage = "Add an image source before using this template."
                return
            }
        }

        const createdIds = []
        const groupStartTimes = ({})
        const animationBaseTimeMs = Date.now()
        for (let i = 0; i < layers.length; ++i) {
            const item = layers[i]
            const layerType = item.kind === "shape" ? "shape"
                    : metadata.behavior === "ticker" && i === layers.length - 1
                      ? "ticker"
                    : metadata.behavior === "countdown" && i === layers.length - 1
                      ? "countdown" : "text"
            const graphicsLayer = item.kind === "image"
                    ? templatesPage.graphics.addImageLayer(item.source)
                    : templatesPage.graphics.addLayer(layerType)
            if (!graphicsLayer || !graphicsLayer.layerId) {
                for (let j = createdIds.length - 1; j >= 0; --j)
                    templatesPage.graphics.removeLayer(createdIds[j])
                templatesPage.statusMessage =
                    templatesPage.graphics.errorMessage || "Could not add template to Preview."
                return
            }
            createdIds.push(graphicsLayer.layerId)

            const sourceWidth = Number(item.canvasWidth)
                    || templatesPage.editorDialog.canvasWidth
            const sourceHeight = Number(item.canvasHeight)
                    || templatesPage.editorDialog.canvasHeight
            const activeAfterMs = Number(item.activeAfterMs) || 0
            let animationStartAtMs = animationBaseTimeMs + activeAfterMs
            if (item.groupId) {
                if (groupStartTimes[item.groupId] === undefined)
                    groupStartTimes[item.groupId] = animationStartAtMs
                animationStartAtMs = groupStartTimes[item.groupId]
            }
            const updates = [
                ["layerName", "Event template: " + templateName + " / "
                 + templatesPage.unprefixedLayerLabel(templateName, item.label)],
                ["x", item.xPos / sourceWidth],
                ["y", item.yPos / sourceHeight],
                ["width", item.wSize / sourceWidth],
                ["height", item.hSize / sourceHeight],
                ["entranceAnimation", item.entranceAnimation || "Fade"],
                ["entranceSlideDirection",
                 item.entranceSlideDirection || "Left"],
                ["exitAnimation", item.exitAnimation || "Fade"],
                ["animationDurationMs", item.animationDurationMs || 550],
                ["opacity", Number.isFinite(Number(item.opacity))
                            ? Number(item.opacity) : 1],
                ["groupId", item.groupId || ""],
                ["activeAfterMs", activeAfterMs],
                ["activeDurationMs", Number(item.activeDurationMs) || 0],
                ["animationRepeat", item.animationRepeat === true],
                ["animationStartAtMs", animationStartAtMs],
                ["templateBehavior", metadata.behavior || "static"],
                ["behaviorValue", metadata.behaviorValue || ""]
            ]
            if (item.kind === "image" && item.imageObject !== false) {
                updates.push(
                    ["rotation", Number(item.rotation) || 0],
                    ["aspectLocked", item.aspectLocked !== false])
            }
            if (item.kind === "text") {
                updates.push(
                    ["content", item.textContent],
                    ["fontFamily", item.fontFamily || "Arial"],
                    ["fontSize", item.fontSize],
                    ["fontWeight", item.fontWeight || 75],
                    ["textColor", item.textColor || "#FFFFFFFF"],
                    ["backgroundColor", item.bgColor || "#00000000"],
                    ["alignment", item.alignment || "Center"]
                )
                if (metadata.behavior === "countdown") {
                    const seconds = Number((metadata.behaviorValue || "60").split("|")[0])
                    if (layerType === "countdown") {
                        updates.push(["countdownSeconds",
                                      Number.isFinite(seconds) && seconds > 0
                                      ? Math.min(86400, seconds) : 60])
                    }
                } else if (metadata.behavior === "ticker") {
                    const speed = Number((metadata.behaviorValue || "90").split("|")[0])
                    updates.push(["tickerSpeed",
                                  Number.isFinite(speed) && speed > 0
                                  ? Math.min(500, speed) : 90])
                }
            }
            if (item.kind === "shape") {
                updates.push(
                    ["rotation", Number(item.rotation) || 0],
                    ["shapeType", item.shapeType || "rectangle"],
                    ["backgroundColor", item.bgColor || "#9960A5FA"],
                    ["borderColor", item.outlineColor || "#FFFFFFFF"],
                    ["borderWidth", item.outlineEnabled === true
                                    ? Number(item.outlineWidth) || 0 : 0],
                    ["outlineEnabled", item.outlineEnabled === true],
                    ["cornerRadius", Number(item.cornerRadius) || 0],
                    ["aspectLocked", item.aspectLocked === true])
            }
            for (let j = 0; j < updates.length; ++j) {
                if (!templatesPage.graphics.setLayerProperty(
                            graphicsLayer.layerId, updates[j][0], updates[j][1])) {
                    for (let k = createdIds.length - 1; k >= 0; --k)
                        templatesPage.graphics.removeLayer(createdIds[k])
                    templatesPage.statusMessage =
                        templatesPage.graphics.errorMessage
                        || "Could not apply template styling to Preview."
                    return
                }
            }
            if (item.kind === "image"
                    && !templatesPage.graphics.setImageCrop(
                        graphicsLayer.layerId,
                        item.imageObject === false ? 0 : item.cropX,
                        item.imageObject === false ? 0 : item.cropY,
                        item.imageObject === false ? 1 : item.cropWidth,
                        item.imageObject === false ? 1 : item.cropHeight)) {
                for (let k = createdIds.length - 1; k >= 0; --k)
                    templatesPage.graphics.removeLayer(createdIds[k])
                templatesPage.statusMessage =
                    templatesPage.graphics.errorMessage
                    || "Could not apply image crop bounds to Preview."
                return
            }
        }

        for (let i = templatesPage.graphics.layerCount - 1; i >= 0; --i) {
            const layer = templatesPage.graphics.layerAt(i)
            const name = layer.layerName || ""
            if (name.indexOf("Event template: ") !== 0
                    || createdIds.indexOf(layer.layerId) >= 0)
                continue
            if (!templatesPage.graphics.removeLayer(layer.layerId)) {
                for (let j = createdIds.length - 1; j >= 0; --j)
                    templatesPage.graphics.removeLayer(createdIds[j])
                templatesPage.statusMessage =
                    templatesPage.graphics.errorMessage
                    || "Could not replace the previous template in Preview."
                return
            }
        }

        if (!templatesPage.sceneManager.setPreviewCompositionMode("Camera with graphics")) {
            for (let i = createdIds.length - 1; i >= 0; --i)
                templatesPage.graphics.removeLayer(createdIds[i])
            templatesPage.statusMessage =
                templatesPage.graphics.errorMessage || "Could not activate template Preview."
            return
        }
        templatesPage.statusMessage =
            templateName + " is staged in Preview. Update Live when ready."
        templatesPage.navigateToBroadcast()
    }

    readonly property var templateCards: [
        {
            name: "Sunday services",
            subtitle: "Full service layout with scripture & lower third.",
            badge: "TYPOGRAPHY PRESET 01",
            accent: "#10B981",
            category: "Worship",
            kind: "overlay",
            behavior: "static",
            behaviorValue: ""
        },
        {
            name: "Worship sessions",
            subtitle: "Clean stage view with lyric overlay strip.",
            badge: "PRESET: LYRIC OVERLAY",
            accent: "#8B5CF6",
            category: "Worship",
            kind: "overlay",
            behavior: "slide-rotation",
            behaviorValue: "5000|LET EVERY HEART SING|LIFT YOUR VOICE"
        },
        {
            name: "Conferences",
            subtitle: "Dual-speaker framing & lower-third name tags.",
            badge: "PRESET: MULTI-CAM",
            accent: "#06B6D4",
            category: "Events",
            kind: "overlay",
            behavior: "sponsor-rotation",
            behaviorValue: "5000|SPEAKER 1|SPEAKER 2"
        },
        {
            name: "Special programmes",
            subtitle: "Event banner framing & featured graphic slot.",
            badge: "PRESET: EVENT BANNER",
            accent: "#F59E0B",
            category: "Events",
            kind: "overlay",
            behavior: "static",
            behaviorValue: ""
        },
        {
            name: "Sermons",
            subtitle: "Speaker focus with verse reference overlay.",
            badge: "PRESET: SERMON & REF",
            accent: "#F43F5E",
            category: "Sermons",
            kind: "overlay",
            behavior: "static",
            behaviorValue: ""
        },
        {
            name: "Prayer sessions",
            subtitle: "Calm backdrop with lower-third prayer prompt.",
            badge: "PRESET: PRAYER SCROLL",
            accent: "#38BDF8",
            category: "Worship",
            kind: "overlay",
            behavior: "static",
            behaviorValue: ""
        },
        {
            name: "Announcements",
            subtitle: "Notice card paired with side visual media.",
            badge: "PRESET: NOTICE & MEDIA",
            accent: "#A855F7",
            category: "Announcements",
            kind: "overlay",
            behavior: "ticker",
            behaviorValue: "90"
        },
        {
            name: "Offering and giving information",
            subtitle: "Giving details card with account & reference block.",
            badge: "PRESET: GIVING CARD",
            accent: "#EAB308",
            category: "Giving",
            kind: "overlay",
            behavior: "static",
            behaviorValue: ""
        },
        {
            name: "Welcome & Service Schedule",
            subtitle: "Live date and time for service broadcasts.",
            badge: "BEHAVIOR: DATE & TIME",
            accent: "#0EA5E9",
            category: "Worship",
            kind: "overlay",
            behavior: "date-time",
            behaviorValue: "yyyy-MM-dd|hh:mm:ss"
        },
        {
            name: "Countdown Timer",
            subtitle: "A live countdown to the next service segment.",
            badge: "BEHAVIOR: COUNTDOWN",
            accent: "#F97316",
            category: "Events",
            kind: "overlay",
            behavior: "countdown",
            behaviorValue: "60"
        },
        {
            name: "Scrolling Announcement",
            subtitle: "Animated announcement ticker across the screen.",
            badge: "BEHAVIOR: TICKER",
            accent: "#14B8A6",
            category: "Announcements",
            kind: "overlay",
            behavior: "ticker",
            behaviorValue: "90"
        },
        {
            name: "Closing Credits",
            subtitle: "Scroll service credits before going off air.",
            badge: "BEHAVIOR: CREDITS",
            accent: "#A78BFA",
            category: "Events",
            kind: "overlay",
            behavior: "credits",
            behaviorValue: "36"
        },
        {
            name: "Sponsor Rotation",
            subtitle: "Rotate sponsor names and partner acknowledgements.",
            badge: "BEHAVIOR: SPONSORS",
            accent: "#38BDF8",
            category: "Events",
            kind: "overlay",
            behavior: "sponsor-rotation",
            behaviorValue: "5000|COMMUNITY PARTNER|LOCAL SPONSOR"
        },
        {
            name: "Service Slides",
            subtitle: "Rotate lyrics, prompts, or service slides.",
            badge: "BEHAVIOR: SLIDE ROTATION",
            accent: "#C084FC",
            category: "Worship",
            kind: "overlay",
            behavior: "slide-rotation",
            behaviorValue: "5000|LET EVERY HEART SING|LIFT YOUR VOICE"
        },
        {
            name: "Instant Replay",
            subtitle: "A replay-style label for the selected camera.",
            badge: "BEHAVIOR: REPLAY",
            accent: "#EF4444",
            category: "Events",
            kind: "overlay",
            behavior: "instant-replay",
            behaviorValue: "CAM 1"
        },
        {
            name: "Audio Visualizer",
            subtitle: "Animated equalizer graphics for worship moments.",
            badge: "BEHAVIOR: VISUALIZER",
            accent: "#22D3EE",
            category: "Worship",
            kind: "overlay",
            behavior: "audio-visualizer",
            behaviorValue: "16"
        },
        {
            name: "Animated Background",
            subtitle: "A looping animated background treatment.",
            badge: "BEHAVIOR: ANIMATED BG",
            accent: "#818CF8",
            category: "Events",
            kind: "overlay",
            behavior: "animated-background",
            behaviorValue: "7000"
        },
        {
            name: "Lower Third",
            subtitle: "Presenter name and role with a polished entrance.",
            badge: "DEFAULT: LOWER THIRD",
            accent: "#34D399",
            category: "Worship",
            kind: "overlay",
            behavior: "static",
            behaviorValue: ""
        },
        {
            name: "Transition: Cut",
            subtitle: "Instant cut between the Preview and Program scenes.",
            badge: "TRANSITION",
            accent: "#64748B",
            category: "Transitions",
            kind: "transition",
            transitionStyle: "Cut"
        },
        {
            name: "Transition: Fade",
            subtitle: "Fade smoothly between scenes.",
            badge: "TRANSITION",
            accent: "#38BDF8",
            category: "Transitions",
            kind: "transition",
            transitionStyle: "Fade"
        },
        {
            name: "Transition: Fade to black",
            subtitle: "Fade through black between scenes.",
            badge: "TRANSITION",
            accent: "#1E293B",
            category: "Transitions",
            kind: "transition",
            transitionStyle: "Fade to black"
        },
        {
            name: "Transition: Fade from black",
            subtitle: "Reveal the next scene from black.",
            badge: "TRANSITION",
            accent: "#334155",
            category: "Transitions",
            kind: "transition",
            transitionStyle: "Fade from black"
        },
        {
            name: "Transition: Dissolve",
            subtitle: "Dissolve between the current and next scenes.",
            badge: "TRANSITION",
            accent: "#A78BFA",
            category: "Transitions",
            kind: "transition",
            transitionStyle: "Dissolve"
        },
        {
            name: "Transition: Slide",
            subtitle: "Slide the next scene into view.",
            badge: "TRANSITION",
            accent: "#06B6D4",
            category: "Transitions",
            kind: "transition",
            transitionStyle: "Slide"
        },
        {
            name: "Transition: Wipe",
            subtitle: "Wipe from the current scene to the next.",
            badge: "TRANSITION",
            accent: "#F59E0B",
            category: "Transitions",
            kind: "transition",
            transitionStyle: "Wipe"
        },
        {
            name: "Camera: Picture in Picture",
            subtitle: "Stage a picture-in-picture camera composition.",
            badge: "CAMERA LAYOUT",
            accent: "#14B8A6",
            category: "Camera layouts",
            kind: "layout",
            compositionMode: "Picture-in-picture"
        },
        {
            name: "Camera: Split Screen",
            subtitle: "Stage a split-screen camera composition.",
            badge: "CAMERA LAYOUT",
            accent: "#0EA5E9",
            category: "Camera layouts",
            kind: "layout",
            compositionMode: "Split-screen"
        },
        {
            name: "Camera: Full Screen",
            subtitle: "Stage the full camera view in Preview.",
            badge: "CAMERA LAYOUT",
            accent: "#64748B",
            category: "Camera layouts",
            kind: "layout",
            compositionMode: "Camera only"
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            Label {
                text: "MASTER PRODUCTION TEMPLATES"
                color: "#06E6D4"
                font.pixelSize: 17
                font.bold: true
                font.letterSpacing: 1.0
            }

            Label {
                Layout.fillWidth: true
                text: "Search, organize, edit, and stage reusable graphics, behaviors, transitions, and camera layouts."
                color: "#94A3B8"
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            TextField {
                Layout.fillWidth: true
                placeholderText: "Search templates"
                color: "#F8FAFC"
                leftPadding: 12
                background: Rectangle {
                    radius: 6
                    color: "#09101C"
                    border.color: "#273A56"
                }
                onTextEdited: templatesPage.searchText = text
            }

            CursorButton {
                id: favoritesButton
                text: templatesPage.favoritesOnly ? "★ Favorites" : "☆ Favorites"
                checkable: true
                checked: templatesPage.favoritesOnly
                implicitHeight: 34
                palette.buttonText: "#FFFFFF"
                onClicked: templatesPage.favoritesOnly = checked
            }

            CursorButton {
                text: "+ New Template"
                implicitHeight: 34
                palette.buttonText: "#FFFFFF"
                onClicked: templatesPage.openNewTemplate()
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: ["All", "Worship", "Sermons", "Events", "Announcements",
                        "Giving", "Transitions", "Camera layouts", "General"]

                delegate: CursorButton {
                    required property string modelData
                    text: modelData
                    checkable: true
                    checked: templatesPage.activeCategory === modelData
                    implicitHeight: 28
                    leftPadding: 10
                    rightPadding: 10
                    palette.buttonText: "#FFFFFF"
                    onClicked: templatesPage.activeCategory = modelData
                    contentItem: Label {
                        text: parent.text
                        color: "#FFFFFF"
                        font.pixelSize: 10
                        font.bold: parent.checked
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 5
                        color: parent.checked ? "#0B5B56" : "#172437"
                        border.color: parent.checked ? "#14B8A6" : "#34475F"
                    }
                }
            }
        }

        GridView {
            id: templateGrid
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            cellWidth: width / (width < 700 ? 2 : width < 1000 ? 3 : 4)
            cellHeight: 216
            model: templatesPage.filteredTemplateCards()

            delegate: Rectangle {
                id: card
                required property var modelData
                readonly property bool isActive:
                    templatesPage.activeTemplate === modelData.name
                readonly property bool isCustom:
                    templatesPage.defaultTemplateFor(modelData.name) === null
                readonly property color cardAccent: modelData.accent || "#06B6D4"
                width: templateGrid.cellWidth - 10
                height: templateGrid.cellHeight - 10
                radius: 9
                color: isActive ? "#0B1E29" : "#0D1626"
                border.width: isActive ? 2 : 1
                border.color: isActive ? cardAccent : "#1E2F47"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Label {
                            Layout.fillWidth: true
                            text: card.modelData.badge || "CUSTOM TEMPLATE"
                            color: card.cardAccent
                            font.pixelSize: 8
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        CursorToolButton {
                            text: templatesPage.favoriteTemplates.indexOf(
                                      card.modelData.name) >= 0 ? "★" : "☆"
                            implicitWidth: 24
                            implicitHeight: 22
                            palette.buttonText: "#FFFFFF"
                            onClicked: templatesPage.toggleFavorite(card.modelData.name)
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        text: card.modelData.name
                        color: "#F8FAFC"
                        font.pixelSize: 12
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Label {
                        Layout.fillWidth: true
                        text: card.modelData.category + "  ·  "
                              + (card.modelData.behavior || card.modelData.kind)
                        color: "#67E8F9"
                        font.pixelSize: 9
                        elide: Text.ElideRight
                    }

                    Label {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        text: card.modelData.subtitle
                        color: "#94A3B8"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignTop
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        CursorButton {
                            text: "Edit"
                            enabled: card.modelData.kind === "overlay"
                            Layout.fillWidth: true
                            implicitHeight: 27
                            palette.buttonText: "#FFFFFF"
                            onClicked: templatesPage.editTemplate(card.modelData.name)
                        }
                        CursorButton {
                            text: card.modelData.kind === "transition"
                                  ? "Select" : "Use"
                            Layout.fillWidth: true
                            implicitHeight: 27
                            palette.buttonText: "#FFFFFF"
                            onClicked: {
                                templatesPage.activeTemplate = card.modelData.name
                                templatesPage.useTemplate(card.modelData.name)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        CursorButton {
                            visible: !card.isCustom
                                     && templatesPage.hasTemplateOverride(
                                         card.modelData.name)
                            text: "Restore default"
                            Layout.fillWidth: true
                            implicitHeight: 24
                            palette.buttonText: "#FFFFFF"
                            onClicked:
                                templatesPage.restoreDefaultTemplate(card.modelData.name)
                        }
                        CursorButton {
                            visible: card.isCustom
                            text: "Delete"
                            Layout.fillWidth: true
                            implicitHeight: 24
                            palette.buttonText: "#FFFFFF"
                            onClicked:
                                templatesPage.removeCustomTemplate(card.modelData.name)
                        }
                    }
                }
            }
        }

        TemplateEditDialog {
            id: editDialog
            hostWidth: templatesPage.width
            hostHeight: templatesPage.height
            graphics: templatesPage.graphics
            mediaLibrary: templatesPage.mediaLibrary
            onSaveRequested: function(templateName, layers, metadata) {
                templatesPage.saveTemplateLayers(templateName, layers, metadata)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 36
            radius: 7
            color: "#0C1524"
            border.color: "#1B2B44"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Label {
                    text: "ℹ"
                    color: "#38BDF8"
                    font.pixelSize: 13
                }

                Label {
                    Layout.fillWidth: true
                    text: templatesPage.statusMessage.length > 0
                          ? templatesPage.statusMessage
                          : "Use stages a template in Preview only. Update Live when you are ready."
                    color: "#94A3B8"
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }
    }
}
