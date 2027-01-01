import AVFoundation
import CoreImage
import CryptoKit
import Foundation
import ImageIO
import QuartzCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import ZIPFoundation

struct GraphicsElement: Identifiable, Codable, Equatable {
    let id: UUID
    var type: String
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var text: String
    var colorHex: UInt32
    var imageFile: String?
    var textSize: Double
    var visible: Bool
    var locked: Bool
    var animateIn: String
    var animateOut: String
    var effectTimeSeconds: Double
    var animationRepeatCount: Int
    var opacity: Double
    var animationDelaySeconds: Double
    var animationDirection: String
    var animationEasing: String
    var animationLooping: Bool
    var animationSpeed: Double
    var continuousAnimation: String
    var layerName: String
    var rotationDegrees: Double
    var fontFamily: String
    var fontBold: Bool
    var gradientEndColor: UInt32?
    var gradientOrientation: String
    var shapeStyle: String
    var groupId: String?
    var repeatIntervalMinutes: Int
    var repeatDisplaySeconds: Int

    init(id: UUID = UUID(), type: String = "text", x: Double = 0.05,
         y: Double = 0.05, width: Double = 0.9, height: Double = 0.12,
         text: String = "", colorHex: UInt32 = 0xffffffff,
         imageFile: String? = nil, textSize: Double = 48,
         visible: Bool = true, locked: Bool = false,
         animateIn: String = "fade", animateOut: String = "fade",
         effectTimeSeconds: Double = 0.5, animationRepeatCount: Int = 1,
         opacity: Double = 1, animationDelaySeconds: Double = 0,
         animationDirection: String = "auto", animationEasing: String = "ease-in-out",
         animationLooping: Bool = false, animationSpeed: Double = 1,
         continuousAnimation: String = "none", layerName: String = "",
         rotationDegrees: Double = 0, fontFamily: String = "sans-serif",
         fontBold: Bool = false, gradientEndColor: UInt32? = nil,
         gradientOrientation: String = "horizontal", shapeStyle: String = "rounded",
         groupId: String? = nil, repeatIntervalMinutes: Int = 0,
         repeatDisplaySeconds: Int = 15) {
        self.id = id
        self.type = type
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.text = text
        self.colorHex = colorHex
        self.imageFile = imageFile
        self.textSize = textSize
        self.visible = visible
        self.locked = locked
        self.animateIn = animateIn
        self.animateOut = animateOut
        self.effectTimeSeconds = effectTimeSeconds
        self.animationRepeatCount = animationRepeatCount
        self.opacity = opacity
        self.animationDelaySeconds = animationDelaySeconds
        self.animationDirection = animationDirection
        self.animationEasing = animationEasing
        self.animationLooping = animationLooping
        self.animationSpeed = animationSpeed
        self.continuousAnimation = continuousAnimation
        self.layerName = layerName
        self.rotationDegrees = rotationDegrees
        self.fontFamily = fontFamily
        self.fontBold = fontBold
        self.gradientEndColor = gradientEndColor
        self.gradientOrientation = gradientOrientation
        self.shapeStyle = shapeStyle
        self.groupId = groupId
        self.repeatIntervalMinutes = repeatIntervalMinutes
        self.repeatDisplaySeconds = repeatDisplaySeconds
    }

    private enum CodingKeys: String, CodingKey {
        case id, type, x, y, width, height, text, color, colorHex, imageFile, textSize
        case visible, locked, animateIn, animateOut, effectTimeSeconds
        case animationRepeatCount, opacity, animationDelaySeconds, animationDirection
        case animationEasing, animationLooping, animationSpeed, continuousAnimation
        case layerName, rotationDegrees, fontFamily, fontBold, gradientEndColor
        case gradientOrientation, shapeStyle, groupId, repeatIntervalMinutes
        case repeatDisplaySeconds
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        type = try values.decodeIfPresent(String.self, forKey: .type) ?? "text"
        x = try values.decodeIfPresent(Double.self, forKey: .x) ?? 0.05
        y = try values.decodeIfPresent(Double.self, forKey: .y) ?? 0.05
        width = try values.decodeIfPresent(Double.self, forKey: .width) ?? 0.9
        height = try values.decodeIfPresent(Double.self, forKey: .height) ?? 0.12
        text = try values.decodeIfPresent(String.self, forKey: .text) ?? ""
        if let value = try values.decodeIfPresent(UInt32.self, forKey: .colorHex) {
            colorHex = value
        } else {
            let signedColor = try values.decodeIfPresent(Int.self, forKey: .color) ?? -1
            colorHex = UInt32(truncatingIfNeeded: signedColor)
        }
        imageFile = try values.decodeIfPresent(String.self, forKey: .imageFile)
        textSize = try values.decodeIfPresent(Double.self, forKey: .textSize) ?? 48
        visible = try values.decodeIfPresent(Bool.self, forKey: .visible) ?? true
        locked = try values.decodeIfPresent(Bool.self, forKey: .locked) ?? false
        animateIn = try values.decodeIfPresent(String.self, forKey: .animateIn) ?? "none"
        animateOut = try values.decodeIfPresent(String.self, forKey: .animateOut) ?? "none"
        effectTimeSeconds = try values.decodeIfPresent(Double.self, forKey: .effectTimeSeconds) ?? 0.5
        animationRepeatCount = try values.decodeIfPresent(Int.self, forKey: .animationRepeatCount) ?? 1
        opacity = try values.decodeIfPresent(Double.self, forKey: .opacity) ?? 1
        animationDelaySeconds = try values.decodeIfPresent(Double.self, forKey: .animationDelaySeconds) ?? 0
        animationDirection = try values.decodeIfPresent(String.self, forKey: .animationDirection) ?? "auto"
        animationEasing = try values.decodeIfPresent(String.self, forKey: .animationEasing) ?? "ease-in-out"
        animationLooping = try values.decodeIfPresent(Bool.self, forKey: .animationLooping) ?? false
        animationSpeed = try values.decodeIfPresent(Double.self, forKey: .animationSpeed) ?? 1
        continuousAnimation = try values.decodeIfPresent(String.self, forKey: .continuousAnimation) ?? "none"
        layerName = try values.decodeIfPresent(String.self, forKey: .layerName) ?? ""
        rotationDegrees = try values.decodeIfPresent(Double.self, forKey: .rotationDegrees) ?? 0
        fontFamily = try values.decodeIfPresent(String.self, forKey: .fontFamily) ?? "sans-serif"
        fontBold = try values.decodeIfPresent(Bool.self, forKey: .fontBold) ?? false
        if let color = try values.decodeIfPresent(Int.self, forKey: .gradientEndColor) {
            gradientEndColor = UInt32(truncatingIfNeeded: color)
        } else {
            gradientEndColor = nil
        }
        gradientOrientation = try values.decodeIfPresent(String.self, forKey: .gradientOrientation) ?? "horizontal"
        shapeStyle = try values.decodeIfPresent(String.self, forKey: .shapeStyle) ?? "rounded"
        groupId = try values.decodeIfPresent(String.self, forKey: .groupId)
        repeatIntervalMinutes = try values.decodeIfPresent(Int.self, forKey: .repeatIntervalMinutes) ?? 0
        repeatDisplaySeconds = try values.decodeIfPresent(Int.self, forKey: .repeatDisplaySeconds) ?? 15
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(type, forKey: .type)
        try values.encode(x, forKey: .x)
        try values.encode(y, forKey: .y)
        try values.encode(width, forKey: .width)
        try values.encode(height, forKey: .height)
        try values.encode(text, forKey: .text)
        try values.encode(Int(Int32(bitPattern: colorHex)), forKey: .color)
        try values.encode(colorHex, forKey: .colorHex)
        try values.encodeIfPresent(imageFile, forKey: .imageFile)
        try values.encode(textSize, forKey: .textSize)
        try values.encode(visible, forKey: .visible)
        try values.encode(locked, forKey: .locked)
        try values.encode(animateIn, forKey: .animateIn)
        try values.encode(animateOut, forKey: .animateOut)
        try values.encode(effectTimeSeconds, forKey: .effectTimeSeconds)
        try values.encode(animationRepeatCount, forKey: .animationRepeatCount)
        try values.encode(opacity, forKey: .opacity)
        try values.encode(animationDelaySeconds, forKey: .animationDelaySeconds)
        try values.encode(animationDirection, forKey: .animationDirection)
        try values.encode(animationEasing, forKey: .animationEasing)
        try values.encode(animationLooping, forKey: .animationLooping)
        try values.encode(animationSpeed, forKey: .animationSpeed)
        try values.encode(continuousAnimation, forKey: .continuousAnimation)
        try values.encode(layerName, forKey: .layerName)
        try values.encode(rotationDegrees, forKey: .rotationDegrees)
        try values.encode(fontFamily, forKey: .fontFamily)
        try values.encode(fontBold, forKey: .fontBold)
        try values.encodeIfPresent(gradientEndColor.map { Int(Int32(bitPattern: $0)) }, forKey: .gradientEndColor)
        try values.encode(gradientOrientation, forKey: .gradientOrientation)
        try values.encode(shapeStyle, forKey: .shapeStyle)
        try values.encodeIfPresent(groupId, forKey: .groupId)
        try values.encode(repeatIntervalMinutes, forKey: .repeatIntervalMinutes)
        try values.encode(repeatDisplaySeconds, forKey: .repeatDisplaySeconds)
    }
}

enum GraphicsTemplateCategory: String, CaseIterable, Identifiable {
    case broadcastOverlays = "broadcast-overlays"
    case churchAndWorship = "church-and-worship"
    case introductions = "introductions"
    case productionLayouts = "production-layouts"
    case advancedGraphics = "advanced-graphics"
    case transitions

    var id: String { rawValue }

    var title: String {
        switch self {
        case .broadcastOverlays: return "Broadcast overlays"
        case .churchAndWorship: return "Church and worship"
        case .introductions: return "Introductions and full-screen"
        case .productionLayouts: return "Production layouts"
        case .advancedGraphics: return "Advanced graphics"
        case .transitions: return "Transitions"
        }
    }
}

struct GraphicsTemplate: Identifiable, Codable, Equatable {
    let id: String
    var title: String
    var category: String
    var kind: String
    var elements: [GraphicsElement]
    var behavior: String
    var behaviorValue: String
    var transitionType: Int
    var layoutPreset: String
    var canvasWidth: Int
    var canvasHeight: Int
    var backgroundColor: UInt32?
    var playbackDurationSeconds: Double
    var looping: Bool

    init(id: String = UUID().uuidString, title: String,
         category: String = "broadcast-overlays", kind: String = "overlay",
         elements: [GraphicsElement] = [], behavior: String = "static",
         behaviorValue: String = "", transitionType: Int = -1,
         layoutPreset: String = "", canvasWidth: Int = 1920,
         canvasHeight: Int = 1080, backgroundColor: UInt32? = nil,
         playbackDurationSeconds: Double = 0, looping: Bool = false) {
        self.id = id
        self.title = title
        self.category = category
        self.kind = kind
        self.elements = elements
        self.behavior = behavior
        self.behaviorValue = behaviorValue
        self.transitionType = transitionType
        self.layoutPreset = layoutPreset
        self.canvasWidth = canvasWidth
        self.canvasHeight = canvasHeight
        self.backgroundColor = backgroundColor
        self.playbackDurationSeconds = playbackDurationSeconds
        self.looping = looping
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, category, kind, behavior, behaviorValue, transitionType
        case layoutPreset, elements, canvasWidth, canvasHeight, backgroundColor
        case playbackDurationSeconds, looping
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        title = try values.decodeIfPresent(String.self, forKey: .title) ?? "Imported template"
        category = try values.decodeIfPresent(String.self, forKey: .category) ?? "broadcast-overlays"
        kind = try values.decodeIfPresent(String.self, forKey: .kind) ?? "overlay"
        behavior = try values.decodeIfPresent(String.self, forKey: .behavior) ?? "static"
        behaviorValue = try values.decodeIfPresent(String.self, forKey: .behaviorValue) ?? ""
        transitionType = try values.decodeIfPresent(Int.self, forKey: .transitionType) ?? -1
        layoutPreset = try values.decodeIfPresent(String.self, forKey: .layoutPreset) ?? ""
        elements = try values.decodeIfPresent([GraphicsElement].self, forKey: .elements) ?? []
        canvasWidth = try values.decodeIfPresent(Int.self, forKey: .canvasWidth) ?? 1920
        canvasHeight = try values.decodeIfPresent(Int.self, forKey: .canvasHeight) ?? 1080
        if let color = try values.decodeIfPresent(Int.self, forKey: .backgroundColor) {
            backgroundColor = UInt32(truncatingIfNeeded: color)
        } else {
            backgroundColor = nil
        }
        playbackDurationSeconds = try values.decodeIfPresent(Double.self, forKey: .playbackDurationSeconds) ?? 0
        looping = try values.decodeIfPresent(Bool.self, forKey: .looping) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(title, forKey: .title)
        try values.encode(category, forKey: .category)
        try values.encode(kind, forKey: .kind)
        try values.encode(behavior, forKey: .behavior)
        try values.encode(behaviorValue, forKey: .behaviorValue)
        try values.encode(transitionType, forKey: .transitionType)
        try values.encode(layoutPreset, forKey: .layoutPreset)
        try values.encode(elements, forKey: .elements)
        try values.encode(canvasWidth, forKey: .canvasWidth)
        try values.encode(canvasHeight, forKey: .canvasHeight)
        try values.encodeIfPresent(backgroundColor.map { Int(Int32(bitPattern: $0)) }, forKey: .backgroundColor)
        try values.encode(playbackDurationSeconds, forKey: .playbackDurationSeconds)
        try values.encode(looping, forKey: .looping)
    }
}

final class GraphicsTemplateManager: ObservableObject {
    @Published private(set) var library: [GraphicsTemplate] = []
    @Published private(set) var activeTemplates: [GraphicsTemplate] = []
    @Published private(set) var favoriteTemplateIDs: Set<String> = []
    @Published private(set) var imageAssets: [GraphicsImageAsset] = []
    @Published var previewTemplate: GraphicsTemplate?
    @Published var errorMessage: String?

    private let storageURL: URL
    private let favoritesURL: URL
    private let assetStore: GraphicsTemplateAssetStore

    init(storageRoot: URL? = nil) {
        let documents = storageRoot
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("SMStudio/Templates", isDirectory: true)
        storageURL = documents.appendingPathComponent("templates.json")
        favoritesURL = documents.appendingPathComponent("favorites.json")
        assetStore = GraphicsTemplateAssetStore(
            directoryURL: documents.appendingPathComponent("Assets", isDirectory: true)
        )
        try? FileManager.default.createDirectory(
            at: storageURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        library = Self.builtInTemplates
        loadUserTemplates()
        loadFavorites()
        imageAssets = assetStore.assets()
    }

    static let maximumTemplates = 500

    static let builtInTemplates: [GraphicsTemplate] = [
        GraphicsTemplate(
            id: "builtin:lower-third",
            title: "Lower third",
            elements: [
                GraphicsElement(type: "panel", x: 0.035, y: 0.76, width: 0.54, height: 0.19,
                                text: "", colorHex: 0xff1477c9),
                GraphicsElement(type: "text", x: 0.065, y: 0.79, width: 0.48, height: 0.08,
                                text: "PRESENTER NAME", colorHex: 0xffffffff),
                GraphicsElement(type: "text", x: 0.065, y: 0.87, width: 0.48, height: 0.06,
                                text: "PROGRAMME TITLE", colorHex: 0xffd9ecff)
            ]
        ),
        GraphicsTemplate(
            id: "builtin:speaker-id",
            title: "Presenter and speaker ID",
            elements: [
                GraphicsElement(type: "panel", x: 0.04, y: 0.79, width: 0.48, height: 0.15,
                                text: "", colorHex: 0xff101827),
                GraphicsElement(type: "text", x: 0.075, y: 0.80, width: 0.40, height: 0.07,
                                text: "GUEST SPEAKER", colorHex: 0xffffffff),
                GraphicsElement(type: "text", x: 0.075, y: 0.875, width: 0.40, height: 0.05,
                                text: "TITLE · ORGANIZATION", colorHex: 0xffffc857)
            ]
        ),
        GraphicsTemplate(
            id: "builtin:live-indicator",
            title: "LIVE indicator",
            elements: [
                GraphicsElement(type: "panel", x: 0.82, y: 0.045, width: 0.14, height: 0.075,
                                text: "", colorHex: 0xffdb3545),
                GraphicsElement(type: "text", x: 0.835, y: 0.054, width: 0.12, height: 0.05,
                                text: "● LIVE", colorHex: 0xffffffff)
            ]
        ),
        GraphicsTemplate(
            id: "builtin:ticker",
            title: "Scrolling ticker",
            elements: [
                GraphicsElement(type: "panel", x: 0, y: 0.88, width: 1, height: 0.12,
                                colorHex: 0xff101827),
                GraphicsElement(type: "text", x: 0.03, y: 0.89, width: 0.94, height: 0.09,
                                text: "SM Studio · Live updates", colorHex: 0xffffffff)
            ],
            behavior: "ticker"
        ),
        GraphicsTemplate(
            id: "builtin:countdown",
            title: "Countdown",
            elements: [
                GraphicsElement(type: "text", x: 0.2, y: 0.38, width: 0.6, height: 0.24,
                                text: "{countdown}", textSize: 144,
                                animateIn: "zoom-in", animateOut: "zoom-out")
            ],
            behavior: "countdown",
            behaviorValue: "300"
        ),
        GraphicsTemplate(
            id: "builtin:credits",
            title: "Scrolling credits",
            elements: [
                GraphicsElement(type: "text", x: 0.12, y: 0.12, width: 0.76, height: 0.76,
                                text: "PROGRAMME CREDITS\n\nPresented by\nSM Studio",
                                textSize: 46, animateIn: "fade", animateOut: "dissolve")
            ],
            behavior: "credits",
            behaviorValue: "44"
        ),
        GraphicsTemplate(
            id: "builtin:sponsor-rotation",
            title: "Sponsor rotation",
            elements: [
                GraphicsElement(type: "panel", x: 0.68, y: 0.76, width: 0.28, height: 0.16,
                                colorHex: 0xff101827),
                GraphicsElement(type: "text", x: 0.70, y: 0.80, width: 0.24, height: 0.08,
                                text: "SPONSOR A", colorHex: 0xffffffff)
            ],
            behavior: "sponsor-rotation",
            behaviorValue: "5|SPONSOR A|SPONSOR B|SPONSOR C"
        )
    ]

    func create(title: String, elements: [GraphicsElement]) {
        guard Self.userTemplateCount(in: library) < Self.maximumTemplates else {
            errorMessage = "The template library is full."
            return
        }
        let template = GraphicsTemplate(title: title, elements: elements)
        do {
            try Self.validate(template)
            try validateImageAssets(in: template)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        library.append(template)
        saveUserTemplates()
    }

    func update(_ template: GraphicsTemplate) {
        guard let index = library.firstIndex(where: { $0.id == template.id }) else { return }
        do {
            try Self.validate(template)
            try validateImageAssets(in: template)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        library[index] = template
        if let activeIndex = activeTemplates.firstIndex(where: { $0.id == template.id }) {
            activeTemplates[activeIndex] = template
        }
        if previewTemplate?.id == template.id {
            previewTemplate = template
        }
        saveUserTemplates()
    }

    func saveEditedTemplate(_ template: GraphicsTemplate) -> Bool {
        if template.id.hasPrefix("builtin:") {
            do {
                try Self.validate(template)
                try validateImageAssets(in: template)
                guard Self.userTemplateCount(in: library) < Self.maximumTemplates else {
                    errorMessage = "The template library is full."
                    return false
                }
                library.append(copyAsUserTemplate(template))
                saveUserTemplates()
            } catch {
                errorMessage = error.localizedDescription
                return false
            }
            return errorMessage == nil
        } else {
            update(template)
            return errorMessage == nil
        }
    }

    func delete(_ template: GraphicsTemplate) {
        guard !template.id.hasPrefix("builtin:") else {
            errorMessage = "Built-in templates cannot be deleted."
            return
        }
        library.removeAll { $0.id == template.id }
        activeTemplates.removeAll { $0.id == template.id }
        if previewTemplate?.id == template.id {
            previewTemplate = nil
        }
        favoriteTemplateIDs.remove(template.id)
        saveUserTemplates()
        saveFavorites()
        cleanupUnusedAssets()
    }

    func preview(_ template: GraphicsTemplate) {
        previewTemplate = template
    }

    func activate(_ template: GraphicsTemplate) {
        if activeTemplates.contains(where: { $0.id == template.id }) { return }
        guard activeTemplates.count < 8,
              activeTemplates.reduce(0, { $0 + $1.elements.count }) + template.elements.count <= 64
        else {
            errorMessage = "The live graphics limit is 8 overlays and 64 elements."
            return
        }
        activeTemplates.append(template)
        errorMessage = nil
    }

    func deactivate(_ template: GraphicsTemplate) {
        activeTemplates.removeAll { $0.id == template.id }
    }

    func move(_ template: GraphicsTemplate, direction: Int) {
        guard let index = activeTemplates.firstIndex(where: { $0.id == template.id }) else { return }
        let destination = index + direction
        guard destination >= 0, destination < activeTemplates.count else { return }
        activeTemplates.swapAt(index, destination)
    }

    func clear() {
        activeTemplates.removeAll()
        previewTemplate = nil
    }

    func isFavorite(_ template: GraphicsTemplate) -> Bool {
        favoriteTemplateIDs.contains(template.id)
    }

    func setFavorite(_ template: GraphicsTemplate, isFavorite: Bool) {
        guard library.contains(where: { $0.id == template.id }) else { return }
        if isFavorite {
            favoriteTemplateIDs.insert(template.id)
        } else {
            favoriteTemplateIDs.remove(template.id)
        }
        saveFavorites()
    }

    func importImage(from url: URL) throws -> GraphicsImageAsset {
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let asset = try assetStore.importImage(from: url)
        imageAssets = assetStore.assets()
        return asset
    }

    func addImage(_ asset: GraphicsImageAsset, to template: GraphicsTemplate) {
        var updated = template
        updated.elements.append(
            GraphicsElement(
                type: "watermark",
                x: 0.35,
                y: 0.3,
                width: 0.3,
                height: 0.3,
                imageFile: asset.relativePath
            )
        )
        update(updated)
    }

    func imageURL(for relativePath: String) -> URL? {
        try? assetStore.resolve(relativePath)
    }

    func exportTemplate(_ template: GraphicsTemplate, to url: URL) throws {
        try Self.validate(template)
        try GraphicsTemplateArchive.write(
            templates: [template],
            format: GraphicsTemplateArchive.shareFormat,
            assetStore: assetStore,
            to: url
        )
    }

    func exportBackup(to url: URL) throws {
        let userTemplates = library.filter { !$0.id.hasPrefix("builtin:") }
        try GraphicsTemplateArchive.write(
            templates: userTemplates,
            format: GraphicsTemplateArchive.backupFormat,
            assetStore: assetStore,
            to: url
        )
    }

    func importTemplate(from url: URL) throws {
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        if Self.isZIPArchive(url) {
            let format = try GraphicsTemplateArchive.archiveFormat(at: url)
            guard format == GraphicsTemplateArchive.shareFormat else {
                throw GraphicsTemplateAssetStore.archiveError(
                    "Choose a single-template share archive to import a template."
                )
            }
            let templates: [GraphicsTemplate]
            do {
                templates = try GraphicsTemplateArchive.read(
                    from: url,
                    expectedFormat: format,
                    assetStore: assetStore
                )
            } catch {
                cleanupUnusedAssets()
                throw error
            }
            imageAssets = assetStore.assets()
            guard templates.count == 1 else {
                cleanupUnusedAssets()
                throw GraphicsTemplateAssetStore.archiveError(
                    "Choose a single-template share archive to import a template."
                )
            }
            appendImportedTemplate(templates[0])
            return
        }
        let data = try Self.readJSONFile(at: url)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let object,
              object["format"] as? String == "smstudio-template",
              object["version"] as? Int == 1,
              let templateObject = object["template"] else {
            throw NSError(domain: "GraphicsTemplateManager", code: 1,
                          userInfo: [NSLocalizedDescriptionKey:
                            "The template file format or version is not supported."])
        }
        let templateData = try JSONSerialization.data(withJSONObject: templateObject)
        var template = try JSONDecoder().decode(GraphicsTemplate.self, from: templateData)
        try Self.validate(template)
        try validateImageAssets(in: template)
        appendImportedTemplate(template)
    }

    func restoreBackup(from url: URL) throws {
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let imported: [GraphicsTemplate]
        if Self.isZIPArchive(url) {
            do {
                imported = try GraphicsTemplateArchive.read(
                    from: url,
                    expectedFormat: GraphicsTemplateArchive.backupFormat,
                    assetStore: assetStore
                )
            } catch {
                cleanupUnusedAssets()
                throw error
            }
        } else {
            let data = try Self.readJSONFile(at: url)
            let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            guard let object,
                  object["format"] as? String == GraphicsTemplateArchive.backupFormat,
                  object["version"] as? Int == 1,
                  let templatesObject = object["templates"] else {
                throw GraphicsTemplateAssetStore.archiveError("The template backup format is unsupported.")
            }
            let templatesData = try JSONSerialization.data(withJSONObject: templatesObject)
            imported = try JSONDecoder().decode([GraphicsTemplate].self, from: templatesData)
            try imported.forEach(Self.validate)
            try imported.forEach(validateImageAssets)
        }
        guard imported.count <= Self.maximumTemplates else {
            cleanupUnusedAssets()
            throw GraphicsTemplateAssetStore.archiveError("The backup contains too many templates.")
        }
        imageAssets = assetStore.assets()
        library.removeAll { !$0.id.hasPrefix("builtin:") }
        activeTemplates.removeAll { !$0.id.hasPrefix("builtin:") }
        favoriteTemplateIDs = Set(favoriteTemplateIDs.filter { $0.hasPrefix("builtin:") })
        imported.forEach(appendImportedTemplate)
        saveUserTemplates()
        saveFavorites()
        cleanupUnusedAssets()
    }

    static func validate(_ template: GraphicsTemplate) throws {
        guard !template.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              template.title.count <= 80,
              template.id.count <= 128,
              !template.id.isEmpty,
              Self.categories.contains(template.category),
              Self.templateKinds.contains(template.kind),
              Self.templateBehaviors.contains(template.behavior),
              template.behaviorValue.count <= 4_096,
              template.elements.count <= 32,
              template.canvasWidth == 1_920,
              template.canvasHeight == 1_080,
              template.playbackDurationSeconds.isFinite,
              template.playbackDurationSeconds >= 0,
              template.playbackDurationSeconds <= 3_600,
              (template.kind != "transition" || (0...11).contains(template.transitionType)),
              (template.kind != "layout" || Self.layoutPresets.contains(template.layoutPreset)) else {
            throw GraphicsTemplateAssetStore.archiveError("The template has invalid metadata.")
        }
        for element in template.elements {
            guard Self.elementTypes.contains(element.type),
                  element.layerName.count <= 64,
                  (element.groupId.map { !$0.isEmpty && $0.count <= 64 } ?? true),
                  !element.fontFamily.isEmpty, element.fontFamily.count <= 64,
                  Self.gradientOrientations.contains(element.gradientOrientation),
                  Self.shapeStyles.contains(element.shapeStyle),
                  element.x.isFinite, element.y.isFinite,
                  element.width.isFinite, element.height.isFinite,
                  (0.0...1.0).contains(element.x), (0.0...1.0).contains(element.y),
                  (0.001...1.0).contains(element.width),
                  (0.001...1.0).contains(element.height),
                  element.x + element.width <= 1,
                  element.y + element.height <= 1,
                  element.text.count <= 256,
                  element.textSize.isFinite, (8.0...240.0).contains(element.textSize),
                  element.opacity.isFinite, (0.0...1.0).contains(element.opacity),
                  element.rotationDegrees.isFinite,
                  element.rotationDegrees >= -360, element.rotationDegrees <= 360,
                  element.effectTimeSeconds.isFinite,
                  (0.1...30.0).contains(element.effectTimeSeconds),
                  element.animationDelaySeconds.isFinite,
                  (0.0...30.0).contains(element.animationDelaySeconds),
                  element.animationSpeed.isFinite, (0.1...4.0).contains(element.animationSpeed),
                  Self.entranceAnimations.contains(element.animateIn),
                  Self.exitAnimations.contains(element.animateOut),
                  Self.animationDirections.contains(element.animationDirection),
                  Self.animationEasingCurves.contains(element.animationEasing),
                  Self.continuousAnimations.contains(element.continuousAnimation),
                  element.animationRepeatCount == -1
                    || (1...20).contains(element.animationRepeatCount),
                  element.repeatIntervalMinutes >= 0,
                  element.repeatIntervalMinutes <= 1_440,
                  element.repeatDisplaySeconds >= 1,
                  element.repeatDisplaySeconds <= 3_600,
                  (element.repeatIntervalMinutes == 0
                    || element.repeatIntervalMinutes * 60 > element.repeatDisplaySeconds),
                  (element.repeatIntervalMinutes == 0
                    || Double(element.repeatDisplaySeconds) >
                        (element.animateOut == "none"
                            ? 0
                            : element.effectTimeSeconds / element.animationSpeed
                                + element.animationDelaySeconds)) else {
                throw GraphicsTemplateAssetStore.archiveError("A template element has invalid values.")
            }
            if element.type == "text" {
                guard !element.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw GraphicsTemplateAssetStore.archiveError("Text elements cannot be blank.")
                }
            } else if element.type == "qr" {
                guard !element.text.isEmpty, element.text.count <= 2_048 else {
                    throw GraphicsTemplateAssetStore.archiveError("QR code content is invalid.")
                }
            } else if element.type == "watermark", element.imageFile == nil {
                throw GraphicsTemplateAssetStore.archiveError("An image layer has no asset reference.")
            }
            if let imageFile = element.imageFile {
                let pathParts = imageFile.split(separator: "/", omittingEmptySubsequences: false)
                guard pathParts.count == 2, pathParts[0] == "watermarks",
                      !pathParts[1].isEmpty, pathParts[1].count <= 255,
                      !imageFile.contains("\\") else {
                    throw GraphicsTemplateAssetStore.archiveError("A template image reference is invalid.")
                }
            }
        }
    }

    private func validateImageAssets(in template: GraphicsTemplate) throws {
        for reference in template.elements.compactMap(\.imageFile) {
            _ = try assetStore.resolve(reference)
        }
    }

    private func loadUserTemplates() {
        guard let data = try? Data(contentsOf: storageURL),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["format"] as? String == "smstudio-template-backup",
              let templatesObject = object["templates"],
              let templatesData = try? JSONSerialization.data(withJSONObject: templatesObject),
              let templates = try? JSONDecoder().decode([GraphicsTemplate].self, from: templatesData),
              templates.count <= Self.maximumTemplates,
              templates.allSatisfy({ (try? Self.validate($0)) != nil })
        else { return }
        library.append(contentsOf: templates)
    }

    private func loadFavorites() {
        guard let data = try? Data(contentsOf: favoritesURL),
              let ids = try? JSONDecoder().decode([String].self, from: data) else { return }
        favoriteTemplateIDs = Set(ids).intersection(Set(library.map(\.id)))
    }

    private func saveUserTemplates() {
        let userTemplates = library.filter { !$0.id.hasPrefix("builtin:") }
        do {
            let data = try JSONEncoder().encode(userTemplates)
            let wrapper: [String: Any] = [
                "format": "smstudio-template-backup",
                "version": 1,
                "templates": try JSONSerialization.jsonObject(with: data)
            ]
            let backup = try JSONSerialization.data(
                withJSONObject: wrapper,
                options: [.prettyPrinted, .sortedKeys]
            )
            try backup.write(to: storageURL, options: .atomic)
            errorMessage = nil
        } catch {
            errorMessage = "Unable to save templates: \(error.localizedDescription)"
        }
    }

    private func saveFavorites() {
        do {
            let data = try JSONEncoder().encode(favoriteTemplateIDs.sorted())
            try data.write(to: favoritesURL, options: .atomic)
        } catch {
            errorMessage = "Unable to save favorites: \(error.localizedDescription)"
        }
    }

    private func appendImportedTemplate(_ source: GraphicsTemplate) {
        guard Self.userTemplateCount(in: library) < Self.maximumTemplates else {
            errorMessage = "The template library is full."
            return
        }
        library.append(copyAsUserTemplate(source))
        saveUserTemplates()
    }

    private func copyAsUserTemplate(_ source: GraphicsTemplate) -> GraphicsTemplate {
        var template = GraphicsTemplate(
            id: UUID().uuidString,
            title: source.title,
            category: source.category,
            kind: source.kind,
            elements: source.elements,
            behavior: source.behavior,
            behaviorValue: source.behaviorValue,
            transitionType: source.transitionType,
            layoutPreset: source.layoutPreset,
            canvasWidth: source.canvasWidth,
            canvasHeight: source.canvasHeight,
            backgroundColor: source.backgroundColor,
            playbackDurationSeconds: source.playbackDurationSeconds,
            looping: source.looping
        )
        if template.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            template.title = "Imported template"
        }
        return template
    }

    private func cleanupUnusedAssets() {
        let references = Set(library.flatMap { $0.elements.compactMap(\.imageFile) })
        do {
            try assetStore.removeUnused(referencedPaths: references)
            imageAssets = assetStore.assets()
        } catch {
            errorMessage = "Unable to clean unused image assets: \(error.localizedDescription)"
        }
    }

    private static func isZIPArchive(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        return GraphicsTemplateArchive.isZIPArchive(handle.readData(ofLength: 4))
    }

    private static func readJSONFile(at url: URL) throws -> Data {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        guard (values.fileSize ?? 0) <= GraphicsTemplateAssetStore.maximumManifestBytes else {
            throw GraphicsTemplateAssetStore.archiveError("The template JSON file is too large.")
        }
        return try Data(contentsOf: url, options: [.mappedIfSafe])
    }

    private static func userTemplateCount(in templates: [GraphicsTemplate]) -> Int {
        templates.reduce(into: 0) { count, template in
            if !template.id.hasPrefix("builtin:") {
                count += 1
            }
        }
    }

    private static let categories: Set<String> = [
        "broadcast-overlays", "church-and-worship", "introductions",
        "production-layouts", "advanced-graphics", "transitions"
    ]
    private static let templateKinds: Set<String> = ["overlay", "transition", "layout"]
    private static let templateBehaviors: Set<String> = [
        "static", "ticker", "date-time", "countdown", "credits",
        "sponsor-rotation", "slide-rotation", "instant-replay",
        "audio-visualizer", "animated-background"
    ]
    private static let layoutPresets: Set<String> = ["pip", "two", "three"]
    private static let elementTypes: Set<String> = [
        "text", "watermark", "panel", "shape", "qr", "visualizer"
    ]
    private static let entranceAnimations: Set<String> = [
        "none", "fade", "slide-left", "slide-right", "slide-top", "slide-bottom",
        "zoom-in", "wipe-reveal", "flip", "bounce", "scale-reveal", "dissolve",
        "slide", "slide-up", "rotate", "pulse", "zoom", "typewriter"
    ]
    private static let exitAnimations: Set<String> = [
        "none", "fade", "slide-out", "zoom-out", "shrink", "wipe-away", "dissolve",
        "slide", "slide-up", "rotate", "pulse", "zoom", "typewriter"
    ]
    private static let animationDirections: Set<String> = ["auto", "left", "right", "top", "bottom"]
    private static let animationEasingCurves: Set<String> = ["linear", "ease-in", "ease-out", "ease-in-out", "bounce"]
    private static let continuousAnimations: Set<String> = [
        "none", "pulsing-live", "rotating-logo", "scrolling-ticker", "animated-gradient",
        "moving-particles", "glowing-borders", "progress-bar", "audio-reactive-waveform",
        "frequency-equalizer", "audio-reactive-background"
    ]
    private static let gradientOrientations: Set<String> = ["horizontal", "vertical", "diagonal"]
    private static let shapeStyles: Set<String> = ["rounded", "rectangle", "ellipse"]
}

struct BibleReference: Equatable {
    let canonicalReference: String
    let text: String
}

final class KjvBibleRepository {
    private var books: [[String: Any]] = []

    init() {
        load()
    }

    func lookup(_ reference: String) throws -> BibleReference {
        let pattern = try NSRegularExpression(
            pattern: #"^\s*([1-3]?\s*[A-Za-z][A-Za-z .]*)\s+(\d+)\s*[: ]\s*(\d+)(?:\s*[-–]\s*(\d+))?\s*$"#,
            options: [.caseInsensitive]
        )
        let range = NSRange(reference.startIndex..<reference.endIndex, in: reference)
        guard let match = pattern.firstMatch(in: reference, range: range),
              match.numberOfRanges >= 5,
              let bookRange = Range(match.range(at: 1), in: reference),
              let chapterRange = Range(match.range(at: 2), in: reference),
              let firstRange = Range(match.range(at: 3), in: reference),
              let chapter = Int(reference[chapterRange]),
              let firstVerse = Int(reference[firstRange]) else {
            throw NSError(domain: "Bible", code: 1,
                          userInfo: [NSLocalizedDescriptionKey:
                            "Use a reference such as John 3:16 or Psalm 23:1-3."])
        }
        var lastVerse = firstVerse
        if match.range(at: 4).location != NSNotFound,
           let lastRange = Range(match.range(at: 4), in: reference),
           let end = Int(reference[lastRange]) {
            lastVerse = end
        }
        guard lastVerse >= firstVerse, lastVerse - firstVerse < 10 else {
            throw NSError(domain: "Bible", code: 2,
                          userInfo: [NSLocalizedDescriptionKey:
                            "Verse ranges can include at most 10 verses."])
        }

        let requested = normalize(String(reference[bookRange]))
        let matches = books.filter { book in
            let name = normalize(book["name"] as? String ?? "")
            let abbrev = normalize(book["abbrev"] as? String ?? "")
            return name == requested || abbrev == requested
        }
        guard matches.count == 1,
              let chapters = matches[0]["chapters"] as? [[String]],
              chapter > 0, chapter <= chapters.count else {
            throw NSError(domain: "Bible", code: 3,
                          userInfo: [NSLocalizedDescriptionKey:
                            "The Bible book or chapter was not found."])
        }
        let verses = chapters[chapter - 1]
        guard firstVerse > 0, lastVerse <= verses.count else {
            throw NSError(domain: "Bible", code: 4,
                          userInfo: [NSLocalizedDescriptionKey:
                            "The requested verse is outside this chapter."])
        }
        let text = (firstVerse...lastVerse).map {
            "\($0). \(verses[$0 - 1])"
        }.joined(separator: " ")
        let suffix = firstVerse == lastVerse
            ? "\(firstVerse)"
            : "\(firstVerse)-\(lastVerse)"
        let name = matches[0]["name"] as? String ?? String(reference[bookRange])
        return BibleReference(
            canonicalReference: "\(name) \(chapter):\(suffix)",
            text: text
        )
    }

    func lookupSpokenReference(_ transcript: String) throws -> BibleReference {
        let aliases = books.flatMap { book -> [String] in
            [book["name"] as? String, book["abbrev"] as? String].compactMap { $0 }
        }
        let alternatives = aliases
            .sorted { $0.count > $1.count }
            .map { NSRegularExpression.escapedPattern(for: $0) }
            .joined(separator: "|")
        guard !alternatives.isEmpty else {
            throw NSError(domain: "Bible", code: 5,
                          userInfo: [NSLocalizedDescriptionKey: "The local KJV Bible is unavailable."])
        }
        let pattern = #"(?i)\b(?:"# + alternatives
            + #")\s+\d+\s*[: ]\s*\d+(?:\s*[-–]\s*\d+)?\b"#
        let expression = try NSRegularExpression(pattern: pattern)
        let range = NSRange(transcript.startIndex..<transcript.endIndex, in: transcript)
        guard let match = expression.firstMatch(in: transcript, range: range),
              let referenceRange = Range(match.range, in: transcript) else {
            throw NSError(domain: "Bible", code: 6,
                          userInfo: [NSLocalizedDescriptionKey:
                            "No Bible reference was recognized in the spoken phrase."])
        }
        return try lookup(String(transcript[referenceRange]))
    }

    private func load() {
        var urls = Bundle.allBundles.compactMap {
            $0.url(forResource: "en_kjv", withExtension: "json")
        }
        urls.append(contentsOf: Bundle.allFrameworks.compactMap {
            $0.url(forResource: "en_kjv", withExtension: "json")
        })
        urls.append(contentsOf: [
            Bundle.main.url(forResource: "en_kjv", withExtension: "json"),
            URL(fileURLWithPath: Bundle.main.bundlePath)
                .appendingPathComponent("../src/en_kjv.json")
        ].compactMap { $0 })
        for url in urls.compactMap({ $0 }) {
            if let data = try? Data(contentsOf: url),
               let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                books = array
                return
            }
        }
    }

    private func normalize(_ value: String) -> String {
        value.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}

enum CameraAutopilotMode: String, CaseIterable, Identifiable {
    case off
    case interval

    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: return "Off"
        case .interval: return "Timed"
        }
    }
}

extension UIColor {
    convenience init(argb: UInt32) {
        self.init(
            red: CGFloat((argb >> 16) & 0xff) / 255,
            green: CGFloat((argb >> 8) & 0xff) / 255,
            blue: CGFloat(argb & 0xff) / 255,
            alpha: CGFloat((argb >> 24) & 0xff) / 255
        )
    }
}

final class CameraAutopilotManager: ObservableObject {
        @Published var mode: CameraAutopilotMode = .off
        @Published var intervalSeconds: Double = 15

        private var timer: Timer?
        private var availableLocal = true
        private var availableRemoteIDs: [UUID] = []
        private var selectedSource: ProductionSourceKind?
        private var isSuspended = false
        var onSelectCamera: ((ProductionSourceKind) -> Void)?

        func updateSources(localAvailable: Bool, remoteIDs: [UUID]) {
            availableLocal = localAvailable
            var seen = Set<UUID>()
            availableRemoteIDs = remoteIDs.filter { seen.insert($0).inserted }
            if let selectedSource, !candidates.contains(selectedSource) {
                self.selectedSource = nil
            }
            restartTimer()
        }

        func noteSelected(_ source: ProductionSourceKind?) {
            selectedSource = source
        }

        func setSuspended(_ suspended: Bool) {
            guard isSuspended != suspended else { return }
            isSuspended = suspended
            restartTimer()
        }

        func setMode(_ mode: CameraAutopilotMode) {
            self.mode = mode
            restartTimer()
        }

        func setInterval(_ seconds: Double) {
            intervalSeconds = min(max(seconds, 5), 3600)
            restartTimer()
        }

        private var candidates: [ProductionSourceKind] {
            (availableLocal ? [.local] : [])
                + availableRemoteIDs.map { .remote($0) }
        }

        static func nextSource(
            in candidates: [ProductionSourceKind],
            after currentSource: ProductionSourceKind?
        ) -> ProductionSourceKind? {
            guard !candidates.isEmpty else { return nil }
            let currentIndex = currentSource.flatMap { candidates.firstIndex(of: $0) } ?? -1
            return candidates[(currentIndex + 1) % candidates.count]
        }

        private func restartTimer() {
            timer?.invalidate()
            timer = nil
            guard mode == .interval, !isSuspended, candidates.count > 1 else { return }
            timer = Timer.scheduledTimer(withTimeInterval: intervalSeconds,
                                         repeats: true) { [weak self] _ in
                guard let self else { return }
                let currentCandidates = self.candidates
                guard currentCandidates.count > 1 else {
                    self.restartTimer()
                    return
                }
                guard let next = Self.nextSource(
                    in: currentCandidates,
                    after: self.selectedSource
                ) else { return }
                self.selectedSource = next
                self.onSelectCamera?(next)
            }
        }

        func stop() {
            timer?.invalidate()
            timer = nil
        }
    }

final class OperatorGraphicsRenderer {
        private let context = CIContext(options: [.useSoftwareRenderer: false,
                                                    .cacheIntermediates: false])
        private let runtimeLock = NSLock()
        private var runtimeTemplates: [String: RuntimeTemplate] = [:]
        private var runtimeOrder: [String] = []
        private var replayCameraLabel = "CAM 1"
        private var audioLevel: Float = 0
        private var frequencyBands = [Float](repeating: 0, count: 10)
        private var audioWaveform = [Float](repeating: 0, count: 64)
        private let imageCache = NSCache<NSString, UIImage>()
        private let qrCache = NSCache<NSString, UIImage>()

        init() {
            imageCache.countLimit = 64
            imageCache.totalCostLimit = 32 * 1024 * 1024
            qrCache.countLimit = 64
            qrCache.totalCostLimit = 8 * 1024 * 1024
        }

        func setReplayCameraLabel(_ label: String) {
            runtimeLock.lock()
            replayCameraLabel = label
            runtimeLock.unlock()
        }

        func setAudioAnalysis(level: Float, frequencyBands: [Float], waveform: [Float]) {
            runtimeLock.lock()
            audioLevel = level.isFinite ? min(max(level, 0), 1) : 0
            self.frequencyBands = frequencyBands.prefix(32).map {
                $0.isFinite ? min(max($0, 0), 1) : 0
            }
            audioWaveform = waveform.prefix(256).map {
                $0.isFinite ? min(max($0, -1), 1) : 0
            }
            runtimeLock.unlock()
        }

        func render(_ templates: [GraphicsTemplate],
                    preview: GraphicsTemplate?,
                    baseImage: CIImage,
                    at size: CGSize) -> CIImage {
            let now = CACurrentMediaTime()
            let renderTemplates = updateRuntime(templates, preview: preview, now: now)
            guard !renderTemplates.isEmpty else { return baseImage }
            runtimeLock.lock()
            let currentAudioLevel = audioLevel
            let currentFrequencyBands = frequencyBands
            let currentWaveform = audioWaveform
            runtimeLock.unlock()

            let rendererFormat = UIGraphicsImageRendererFormat()
            rendererFormat.scale = 1
            rendererFormat.opaque = false
            let renderer = UIGraphicsImageRenderer(size: size, format: rendererFormat)
            let overlay = renderer.image { context in
                UIColor.clear.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                for runtime in renderTemplates {
                    let template = runtime.template
                    let elapsed = max(0, runtime.exitingAt.map { now - $0 } ?? (now - runtime.startedAt))
                    if let backgroundColor = template.backgroundColor {
                        UIColor(argb: backgroundColor).setFill()
                        context.fill(CGRect(origin: .zero, size: size))
                    }
                    for (elementIndex, element) in template.elements.enumerated() where element.visible {
                        guard isScheduledVisible(element, elapsed: elapsed) else { continue }
                        if template.behavior == "sponsor-rotation",
                           element.type == "watermark",
                           let sponsorIndex = sponsorLayerIndex(element.layerName),
                           sponsorIndex != rotationIndex(template, elapsed: elapsed, behavior: "sponsor-rotation") {
                            continue
                        }
                        var text = dynamicText(element.text, template: template, elapsed: elapsed)
                        if template.behavior == "instant-replay" {
                            text = text.replacingOccurrences(
                                of: "{camera}",
                                with: currentReplayCameraLabel()
                            )
                        }
                        if template.behavior == "sponsor-rotation",
                           elementIndex == template.elements.firstIndex(where: { $0.type == "text" }) {
                            text = rotationValues(template, behavior: "sponsor-rotation")
                                .values[rotationIndex(template, elapsed: elapsed, behavior: "sponsor-rotation")]
                        } else if template.behavior == "slide-rotation",
                                  elementIndex == template.elements.firstIndex(where: { $0.type == "text" }) {
                            text = rotationValues(template, behavior: "slide-rotation")
                                .values[rotationIndex(template, elapsed: elapsed, behavior: "slide-rotation")]
                        }
                        let rect = CGRect(
                            x: CGFloat(element.x) * size.width,
                            y: CGFloat(element.y) * size.height,
                            width: CGFloat(element.width) * size.width,
                            height: CGFloat(element.height) * size.height
                        )
                        let entering = runtime.exitingAt == nil
                        let animationName = entering ? element.animateIn : element.animateOut
                        let animation = animationState(
                            element,
                            animation: animationName,
                            elapsed: elapsed,
                            entering: entering
                        )
                        guard animation.alpha > 0.001 else { continue }
                        let cg = context.cgContext
                        cg.saveGState()
                        cg.translateBy(x: rect.midX, y: rect.midY)
                        cg.translateBy(x: rect.width * animation.offsetX,
                                       y: rect.height * animation.offsetY)
                        cg.rotate(by: CGFloat(element.rotationDegrees + animation.rotation) * .pi / 180)
                        cg.scaleBy(x: animation.scaleX, y: animation.scaleY)
                        cg.translateBy(x: -rect.midX, y: -rect.midY)
                        if let reveal = animation.reveal {
                            cg.clip(to: CGRect(x: rect.minX, y: rect.minY,
                                               width: rect.width * reveal, height: rect.height))
                        }
                        let baseColor = UIColor(argb: element.colorHex)
                        let audioAlpha = element.continuousAnimation == "audio-reactive-background"
                            ? CGFloat(0.2 + currentAudioLevel * 0.8)
                            : 1
                        let color = baseColor.withAlphaComponent(
                            baseColor.cgColor.alpha * CGFloat(element.opacity) * animation.alpha
                                * audioAlpha
                        )
                        if element.type == "watermark" {
                            drawImage(element.imageFile, in: rect, alpha: color.cgColor.alpha)
                        } else if element.type == "panel" || element.type == "shape" {
                            color.setFill()
                            let path: UIBezierPath
                            if element.shapeStyle == "ellipse" {
                                path = UIBezierPath(ovalIn: rect)
                            } else if element.shapeStyle == "rectangle" {
                                path = UIBezierPath(rect: rect)
                            } else {
                                path = UIBezierPath(roundedRect: rect, cornerRadius: min(12, rect.height * 0.12))
                            }
                            path.fill()
                            if let endColor = element.gradientEndColor {
                                let gradientEnd = UIColor(argb: endColor)
                                    .withAlphaComponent(CGFloat(element.opacity) * animation.alpha)
                                drawGradient(from: color, to: gradientEnd,
                                             in: rect, orientation: element.gradientOrientation,
                                             phase: element.continuousAnimation == "animated-gradient"
                                                ? continuousPhase(element, elapsed: elapsed) : 0)
                            }
                            if element.continuousAnimation == "glowing-borders" {
                                color.withAlphaComponent(0.6 + 0.4 * CGFloat(continuousPhase(element, elapsed: elapsed)))
                                    .setStroke()
                                let border = UIBezierPath(roundedRect: rect, cornerRadius: 12)
                                border.lineWidth = 3
                                border.stroke()
                            }
                        } else if element.type == "qr" {
                            UIColor.white.withAlphaComponent(animation.alpha).setFill()
                            UIBezierPath(rect: rect).fill()
                            drawQR(text, in: rect)
                        } else if element.type == "visualizer" {
                            drawAudioWaveform(
                                in: rect,
                                color: color,
                                level: currentAudioLevel,
                                samples: currentWaveform
                            )
                        } else {
                            if (template.behavior == "ticker"
                                || element.continuousAnimation == "scrolling-ticker"),
                               elementIndex == template.elements.firstIndex(where: { $0.type == "text" }) {
                                drawTicker(text, in: rect, color: color, elapsed: elapsed)
                            } else if template.behavior == "credits",
                                      elementIndex == template.elements.firstIndex(where: {
                                          $0.type == "text" && $0.text.contains("\n")
                                      }) {
                                drawCredits(text, in: rect, color: color, elapsed: elapsed,
                                            speed: creditsSpeed(template.behaviorValue))
                            } else {
                                let shownText: String
                                if animation.textProgress < 1 {
                                    let count = Int(Double(text.count) * Double(animation.textProgress))
                                    shownText = String(text.prefix(count))
                                } else {
                                    shownText = text
                                }
                                if element.type == "text" || element.type == "ticker" {
                                    drawText(shownText, in: rect, element: element, color: color)
                                } else {
                                    color.setFill()
                                    UIBezierPath(roundedRect: rect, cornerRadius: 10).fill()
                                    if !shownText.isEmpty {
                                        drawText(shownText, in: rect, element: element, color: color)
                                    }
                                }
                            }
                        }
                        if element.continuousAnimation == "pulsing-live" {
                            let phase = continuousPhase(element, elapsed: elapsed)
                            color.withAlphaComponent(CGFloat(0.5 + 0.5 * phase)).setStroke()
                            let border = UIBezierPath(roundedRect: rect.insetBy(dx: 2, dy: 2), cornerRadius: 10)
                            border.lineWidth = 2
                            border.stroke()
                        }
                        if element.continuousAnimation == "progress-bar" {
                            let phase = continuousPhase(element, elapsed: elapsed)
                            color.setFill()
                            UIBezierPath(
                                rect: CGRect(x: rect.minX, y: rect.maxY - 5,
                                             width: rect.width * CGFloat(phase), height: 5)
                            ).fill()
                        } else if element.continuousAnimation == "moving-particles" {
                            drawParticles(in: rect, color: color, phase: continuousPhase(element, elapsed: elapsed))
                        } else if element.continuousAnimation == "audio-reactive-waveform" {
                            drawAudioWaveform(
                                in: rect,
                                color: color,
                                level: currentAudioLevel,
                                samples: currentWaveform
                            )
                        } else if element.continuousAnimation == "frequency-equalizer" {
                            drawFrequencyBands(in: rect, color: color, bands: currentFrequencyBands)
                        }
                        cg.restoreGState()
                    }
                }
            }
            guard let overlayImage = CIImage(image: overlay) else { return baseImage }
            return overlayImage.composited(over: baseImage)
        }

        private func updateRuntime(
            _ templates: [GraphicsTemplate],
            preview: GraphicsTemplate?,
            now: TimeInterval
        ) -> [RuntimeSnapshot] {
            var current = templates
            if let preview, !current.contains(where: { $0.id == preview.id }) {
                current.append(preview)
            }
            runtimeLock.lock()
            defer { runtimeLock.unlock() }
            let ids = Set(current.map(\.id))
            for template in current {
                if let runtime = runtimeTemplates[template.id] {
                    runtime.template = template
                    if runtime.exitingAt != nil {
                        runtime.startedAt = now
                        runtime.exitingAt = nil
                    }
                } else {
                    runtimeTemplates[template.id] = RuntimeTemplate(
                        template: template,
                        startedAt: now
                    )
                    runtimeOrder.append(template.id)
                }
            }
            for (id, runtime) in runtimeTemplates where !ids.contains(id) && runtime.exitingAt == nil {
                runtime.exitingAt = now
            }
            runtimeOrder = runtimeOrder.filter { id in
                guard let runtime = runtimeTemplates[id] else { return false }
                if let exitingAt = runtime.exitingAt,
                   now - exitingAt > exitDuration(runtime.template) {
                    runtimeTemplates.removeValue(forKey: id)
                    return false
                }
                return true
            }
            let orderedIDs = current.map(\.id) + runtimeOrder.filter { !ids.contains($0) }
            return orderedIDs.compactMap { id in
                guard let runtime = runtimeTemplates[id] else { return nil }
                return RuntimeSnapshot(
                    template: runtime.template,
                    startedAt: runtime.startedAt,
                    exitingAt: runtime.exitingAt
                )
            }
        }

        private func animationState(
            _ element: GraphicsElement,
            animation: String,
            elapsed: TimeInterval,
            entering: Bool
        ) -> ElementAnimation {
            let duration = max(0.01, element.effectTimeSeconds / element.animationSpeed)
            let localTime = elapsed - element.animationDelaySeconds
            if entering, localTime < 0, animation != "none" {
                return ElementAnimation(
                    alpha: 0,
                    scaleX: animation == "scale-reveal" ? 0 : 1,
                    scaleY: animation == "scale-reveal" ? 0 : 1,
                    offsetX: animation.hasPrefix("slide") ? -1 : 0,
                    offsetY: animation == "slide-top" ? -1 : 0,
                    rotation: 0,
                    textProgress: 0,
                    reveal: animation == "wipe-reveal" ? 0 : nil
                )
            }
            let cycles = max(1, element.animationRepeatCount)
            let totalDuration = duration * Double(cycles)
            let exitingProgress = min(max(localTime / duration, 0), 1)
            let enteringProgress: Double
            if element.animationLooping || element.animationRepeatCount == -1 {
                enteringProgress = (localTime.truncatingRemainder(dividingBy: duration)) / duration
            } else if localTime >= totalDuration {
                enteringProgress = 1
            } else {
                enteringProgress = (localTime.truncatingRemainder(dividingBy: duration)) / duration
            }
            let raw = entering ? enteringProgress : exitingProgress
            let progress = ease(raw, curve: element.animationEasing)
            let visibility = entering ? progress : 1 - progress
            var state = ElementAnimation()
            switch animation {
            case "fade", "dissolve":
                state.alpha = CGFloat(visibility)
            case "slide", "slide-up", "slide-left", "slide-right", "slide-top", "slide-bottom", "slide-out":
                let direction = element.animationDirection == "auto"
                    ? (animation.contains("right") ? "right" : animation.contains("top") ? "top" : "left")
                    : element.animationDirection
                let amount = 1 - visibility
                if direction == "right" { state.offsetX = CGFloat(amount) }
                else if direction == "top" { state.offsetY = CGFloat(-amount) }
                else if direction == "bottom" { state.offsetY = CGFloat(amount) }
                else { state.offsetX = CGFloat(-amount) }
            case "zoom", "zoom-in", "zoom-out", "shrink", "scale-reveal":
                let scale = animation == "scale-reveal" ? visibility : 0.55 + 0.45 * visibility
                state.scaleX = CGFloat(scale)
                state.scaleY = CGFloat(scale)
            case "flip":
                state.scaleX = CGFloat(abs(cos((1 - visibility) * .pi / 2)))
            case "rotate":
                state.rotation = (1 - visibility) * 360
                state.scaleX = CGFloat(abs(cos((1 - visibility) * .pi / 2)))
            case "bounce":
                let bounce = bounceOut(progress)
                state.offsetY = CGFloat((bounce - progress) * (entering ? -0.28 : 0.28))
                state.scaleX = CGFloat(0.92 + 0.08 * bounce)
                state.scaleY = state.scaleX
            case "pulse":
                let pulse = 0.82 + 0.18 * sin(progress * .pi)
                state.scaleX = CGFloat(pulse)
                state.scaleY = CGFloat(pulse)
            case "typewriter":
                state.textProgress = visibility
            case "wipe-reveal":
                state.reveal = CGFloat(visibility)
            case "wipe-away":
                state.reveal = CGFloat(visibility)
            default:
                break
            }
            if entering, !element.animationLooping, element.animationRepeatCount != -1,
               localTime >= totalDuration {
                state = ElementAnimation()
            }
            if entering, localTime >= 0 {
                let phase = continuousPhase(element, elapsed: localTime)
                switch element.continuousAnimation {
                case "pulsing-live":
                    let pulse = 0.96 + 0.08 * phase
                    state.alpha *= CGFloat(0.55 + 0.45 * phase)
                    state.scaleX *= CGFloat(pulse)
                    state.scaleY *= CGFloat(pulse)
                case "rotating-logo":
                    state.rotation += phase * 360
                default:
                    break
                }
            }
            return state
        }

        private func exitDuration(_ template: GraphicsTemplate) -> TimeInterval {
            min(120, template.elements.filter { $0.animateOut != "none" }.map {
                $0.animationDelaySeconds + $0.effectTimeSeconds / max($0.animationSpeed, 0.01)
            }.max() ?? 0.05)
        }

        private func isScheduledVisible(_ element: GraphicsElement, elapsed: TimeInterval) -> Bool {
            guard element.repeatIntervalMinutes > 0 else { return true }
            let interval = Double(element.repeatIntervalMinutes * 60)
            return elapsed.truncatingRemainder(dividingBy: interval)
                < Double(element.repeatDisplaySeconds)
        }

        private func dynamicText(_ text: String, template: GraphicsTemplate, elapsed: TimeInterval) -> String {
            if template.behavior == "countdown", text.contains("{countdown}") {
                let duration = max(0, Int(template.behaviorValue) ?? 300)
                let remaining = max(0, duration - Int(elapsed))
                return text.replacingOccurrences(
                    of: "{countdown}",
                    with: String(format: "%02d:%02d", remaining / 60, remaining % 60)
                )
            }
            if template.behavior == "date-time" {
                return text.replacingOccurrences(of: "{date}", with: Self.dateFormatter.string(from: Date()))
                    .replacingOccurrences(of: "{time}", with: Self.timeFormatter.string(from: Date()))
            }
            return text
        }

        private func currentReplayCameraLabel() -> String {
            runtimeLock.lock()
            defer { runtimeLock.unlock() }
            return replayCameraLabel
        }

        private func rotationValues(_ template: GraphicsTemplate, behavior: String) -> (interval: Double, values: [String]) {
            let parts = template.behaviorValue.split(separator: "|").map(String.init)
            let interval = Double(parts.first ?? "") ?? (behavior == "sponsor-rotation" ? 5 : 8)
            let values = parts.dropFirst().map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let fallback = behavior == "sponsor-rotation"
                ? ["SPONSOR A", "SPONSOR B", "SPONSOR C"]
                : ["WELCOME", "SERVICE TIMES", "UPCOMING EVENTS"]
            return (min(max(interval, 1), 120), values.isEmpty ? fallback : values)
        }

        private func rotationIndex(_ template: GraphicsTemplate, elapsed: TimeInterval, behavior: String) -> Int {
            let settings = rotationValues(template, behavior: behavior)
            return Int(elapsed / settings.interval) % settings.values.count
        }

        private func sponsorLayerIndex(_ value: String) -> Int? {
            let parts = value.split(whereSeparator: { $0.isWhitespace })
            guard parts.count >= 2, parts[0].lowercased() == "sponsor",
                  let number = Int(parts[1]), number > 0 else { return nil }
            return number - 1
        }

        private func drawText(_ text: String, in rect: CGRect, element: GraphicsElement, color: UIColor) {
            let fontSize = max(8, min(rect.height * 0.7,
                                      CGFloat(element.textSize) * rect.width / 1920))
            let font = UIFont(name: element.fontFamily, size: fontSize)
                ?? (element.fontBold
                    ? UIFont.boldSystemFont(ofSize: fontSize)
                    : UIFont.systemFont(ofSize: fontSize))
            let attributes: [NSAttributedString.Key: Any] = [
                .foregroundColor: color,
                .font: font
            ]
            (text as NSString).draw(
                in: rect.insetBy(dx: 6, dy: 2),
                withAttributes: attributes
            )
        }

        private func drawImage(_ relativePath: String?, in rect: CGRect, alpha: CGFloat) {
            guard let relativePath,
                  let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            else { return }
            let url = documents
                .appendingPathComponent("SMStudio/Templates/Assets", isDirectory: true)
                .appendingPathComponent(URL(fileURLWithPath: relativePath).lastPathComponent)
            guard let image = cachedImage(at: url) else { return }
            let fitted = AVMakeRect(aspectRatio: image.size, insideRect: rect)
            image.draw(in: fitted, blendMode: .normal, alpha: alpha)
        }

        private func cachedImage(at url: URL) -> UIImage? {
            if let cached = imageCache.object(forKey: url.path as NSString) { return cached }
            guard let image = UIImage(contentsOfFile: url.path) else { return nil }
            let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 1
            imageCache.setObject(image, forKey: url.path as NSString, cost: cost)
            return image
        }

        private func drawTicker(_ text: String, in rect: CGRect, color: UIColor, elapsed: TimeInterval) {
            let attributes: [NSAttributedString.Key: Any] = [.foregroundColor: color,
                .font: UIFont.systemFont(ofSize: max(12, rect.height * 0.7), weight: .semibold)]
            let measured = (text as NSString).size(withAttributes: attributes)
            let distance = rect.width + measured.width
            let offset = CGFloat(elapsed * 110).truncatingRemainder(dividingBy: max(distance, 1))
            guard let cg = UIGraphicsGetCurrentContext() else { return }
            cg.saveGState()
            cg.clip(to: rect)
            (text as NSString).draw(at: CGPoint(x: rect.maxX - offset, y: rect.minY), withAttributes: attributes)
            (text as NSString).draw(at: CGPoint(x: rect.maxX - offset + distance, y: rect.minY), withAttributes: attributes)
            cg.restoreGState()
        }

        private func drawCredits(_ text: String, in rect: CGRect, color: UIColor,
                                 elapsed: TimeInterval, speed: Double) {
            let font = UIFont.systemFont(ofSize: max(12, rect.height * 0.08))
            let attributes: [NSAttributedString.Key: Any] = [.foregroundColor: color, .font: font]
            let lines = text.components(separatedBy: "\n")
            let lineHeight = font.lineHeight
            let travel = CGFloat(elapsed * speed).truncatingRemainder(dividingBy: max(rect.height + CGFloat(lines.count) * lineHeight, 1))
            guard let cg = UIGraphicsGetCurrentContext() else { return }
            cg.saveGState()
            cg.clip(to: rect)
            for (index, line) in lines.enumerated() {
                (line as NSString).draw(
                    at: CGPoint(x: rect.minX, y: rect.maxY - travel + CGFloat(index) * lineHeight),
                    withAttributes: attributes
                )
            }
            cg.restoreGState()
        }

        private func drawGradient(
            from start: UIColor,
            to end: UIColor,
            in rect: CGRect,
            orientation: String,
            phase: Double
        ) {
            guard let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [start.cgColor, end.cgColor] as CFArray,
                locations: [0, 1]
            ), let cg = UIGraphicsGetCurrentContext() else { return }
            let vertical = orientation == "vertical"
            let shift = CGFloat(phase) * rect.width
            cg.drawLinearGradient(
                gradient,
                start: vertical ? CGPoint(x: rect.midX, y: rect.minY + shift)
                    : CGPoint(x: rect.minX + shift, y: rect.midY),
                end: vertical ? CGPoint(x: rect.midX, y: rect.maxY + shift)
                    : CGPoint(x: rect.maxX + shift, y: rect.midY),
                options: []
            )
        }

        private func drawParticles(in rect: CGRect, color: UIColor, phase: Double) {
            for index in 0..<18 {
                let offset = Double(index) / 18
                let x = (offset + phase).truncatingRemainder(dividingBy: 1)
                let y = 0.5 + 0.38 * sin((phase + offset) * 2 * .pi)
                let diameter = max(2, min(rect.width, rect.height) * 0.018)
                let particle = CGRect(
                    x: rect.minX + CGFloat(x) * rect.width,
                    y: rect.minY + CGFloat(y) * rect.height,
                    width: diameter,
                    height: diameter
                )
                color.withAlphaComponent(color.cgColor.alpha * 0.8).setFill()
                UIBezierPath(ovalIn: particle).fill()
            }
        }

        private func drawAudioWaveform(
            in rect: CGRect,
            color: UIColor,
            level: Float,
            samples: [Float]
        ) {
            guard let cg = UIGraphicsGetCurrentContext() else { return }
            let safeSamples = samples.isEmpty ? [Float](repeating: 0, count: 32) : samples
            let amplitude = CGFloat(max(0.08, min(1, level * 4)))
            let path = UIBezierPath()
            for index in safeSamples.indices {
                let x = rect.minX + rect.width * CGFloat(index)
                    / CGFloat(max(1, safeSamples.count - 1))
                let y = rect.midY - CGFloat(safeSamples[index])
                    * rect.height * 0.45 * amplitude
                if index == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
            cg.saveGState()
            cg.clip(to: rect)
            color.setStroke()
            path.lineWidth = max(1, min(4, rect.height * 0.025))
            path.stroke()
            cg.restoreGState()
        }

        private func drawFrequencyBands(in rect: CGRect, color: UIColor, bands: [Float]) {
            guard let cg = UIGraphicsGetCurrentContext(), !bands.isEmpty else { return }
            let gap = max(1, rect.width * 0.025)
            let barWidth = max(1, (rect.width - gap * CGFloat(bands.count - 1))
                / CGFloat(bands.count))
            cg.saveGState()
            cg.clip(to: rect)
            color.setFill()
            for (index, band) in bands.enumerated() {
                let height = max(1, rect.height * CGFloat(band))
                UIBezierPath(
                    roundedRect: CGRect(
                        x: rect.minX + CGFloat(index) * (barWidth + gap),
                        y: rect.maxY - height,
                        width: barWidth,
                        height: height
                    ),
                    cornerRadius: min(barWidth / 2, 4)
                ).fill()
            }
            cg.restoreGState()
        }

        private func continuousPhase(_ element: GraphicsElement, elapsed: TimeInterval) -> Double {
            let duration = max(0.01, element.effectTimeSeconds / element.animationSpeed)
            let phase = element.animationLooping || element.animationRepeatCount == -1
                ? elapsed.truncatingRemainder(dividingBy: duration) / duration
                : min(elapsed / duration, 1)
            switch element.continuousAnimation {
            case "pulsing-live", "glowing-borders":
                return 0.5 + 0.5 * sin(phase * 2 * .pi)
            case "rotating-logo":
                return phase
            default:
                return phase
            }
        }

        private func ease(_ value: Double, curve: String) -> Double {
            let t = min(max(value, 0), 1)
            switch curve {
            case "ease-in": return t * t
            case "ease-out": return 1 - (1 - t) * (1 - t)
            case "ease-in-out": return t * t * (3 - 2 * t)
            case "bounce": return bounceOut(t)
            default: return t
            }
        }

        private func bounceOut(_ value: Double) -> Double {
            let n = 7.5625
            let d = 2.75
            if value < 1 / d { return n * value * value }
            if value < 2 / d {
                let x = value - 1.5 / d
                return n * x * x + 0.75
            }
            if value < 2.5 / d {
                let x = value - 2.25 / d
                return n * x * x + 0.9375
            }
            let x = value - 2.625 / d
            return n * x * x + 0.984375
        }

        private func drawQR(_ value: String, in rect: CGRect) {
            guard !value.isEmpty else { return }
            let key = value as NSString
            if let cached = qrCache.object(forKey: key) {
                cached.draw(in: rect)
                return
            }
            guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return }
            filter.setValue(Data(value.utf8), forKey: "inputMessage")
            filter.setValue("M", forKey: "inputCorrectionLevel")
            guard let image = filter.outputImage,
                  let cgImage = context.createCGImage(
                    image.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
                    from: image.extent.applying(CGAffineTransform(scaleX: 8, y: 8))
                  ) else { return }
            let qr = UIImage(cgImage: cgImage)
            qrCache.setObject(qr, forKey: key, cost: cgImage.bytesPerRow * cgImage.height)
            qr.draw(in: rect)
        }

        private final class RuntimeTemplate {
            var template: GraphicsTemplate
            var startedAt: TimeInterval
            var exitingAt: TimeInterval?

            init(template: GraphicsTemplate, startedAt: TimeInterval, exitingAt: TimeInterval? = nil) {
                self.template = template
                self.startedAt = startedAt
                self.exitingAt = exitingAt
            }
        }

        private struct RuntimeSnapshot {
            let template: GraphicsTemplate
            let startedAt: TimeInterval
            let exitingAt: TimeInterval?
        }

        private struct ElementAnimation {
            var alpha: CGFloat = 1
            var scaleX: CGFloat = 1
            var scaleY: CGFloat = 1
            var offsetX: CGFloat = 0
            var offsetY: CGFloat = 0
            var rotation: Double = 0
            var textProgress: Double = 1
            var reveal: CGFloat?
        }

        private static let dateFormatter: DateFormatter = {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            return formatter
        }()
        private static let timeFormatter: DateFormatter = {
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            return formatter
        }()

        private func creditsSpeed(_ value: String) -> Double {
            min(max(Double(value) ?? 44, 10), 240)
        }
}
