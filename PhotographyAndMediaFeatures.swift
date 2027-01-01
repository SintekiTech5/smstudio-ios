import AVFoundation
import CoreImage
import CoreMedia
import Foundation
import SwiftUI
import UIKit
import ZIPFoundation

enum PhotographyFilter: String, CaseIterable, Identifiable {
    case original
    case warm
    case monochrome
    case vivid
    case cool
    case negative

    var id: String { rawValue }
    var title: String {
        switch self {
        case .original: return "Original"
        case .warm: return "Warm"
        case .monochrome: return "Black & white"
        case .vivid: return "Vivid"
        case .cool: return "Cool"
        case .negative: return "Negative"
        }
    }
}

struct PhotographyItem: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let createdAt: Date
}

struct PhotographyTemplateLogo: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var uri: String
    var x: Float = 0.13
    var y: Float = 0.77
    var scale: Float = 1
    var opacity: Float = 1
    var rotation: Float = 0

    private enum CodingKeys: String, CodingKey {
        case id, uri, x, y, scale, opacity, rotation
    }

    init(
        id: String = UUID().uuidString,
        uri: String,
        x: Float = 0.13,
        y: Float = 0.77,
        scale: Float = 1,
        opacity: Float = 1,
        rotation: Float = 0
    ) {
        self.id = id
        self.uri = uri
        self.x = x
        self.y = y
        self.scale = scale
        self.opacity = opacity
        self.rotation = rotation
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        uri = try values.decodeIfPresent(String.self, forKey: .uri) ?? ""
        x = try values.decodeIfPresent(Float.self, forKey: .x) ?? 0.13
        y = try values.decodeIfPresent(Float.self, forKey: .y) ?? 0.77
        scale = try values.decodeIfPresent(Float.self, forKey: .scale) ?? 1
        opacity = try values.decodeIfPresent(Float.self, forKey: .opacity) ?? 1
        rotation = try values.decodeIfPresent(Float.self, forKey: .rotation) ?? 0
    }
}

struct PhotographyEventTemplate: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var name = "Event"
    var headline = ""
    var subheadline = ""
    var logoUri = ""
    var accent = Int(Int32(bitPattern: 0xff69b6ff))
    var frame = false
    var headlineX: Float = 0.5
    var headlineY: Float = 0.7
    var subheadlineX: Float = 0.5
    var subheadlineY: Float = 0.8
    var logoX: Float = 0.13
    var logoY: Float = 0.77
    var nameX: Float = 0.18
    var nameY: Float = 0.08
    var headlineScale: Float = 1
    var subheadlineScale: Float = 1
    var logoScale: Float = 1
    var nameScale: Float = 1
    var headlineRotation: Float = 0
    var subheadlineRotation: Float = 0
    var logoRotation: Float = 0
    var headlineOpacity: Float = 1
    var subheadlineOpacity: Float = 1
    var logoOpacity: Float = 1
    var additionalLogos: [PhotographyTemplateLogo] = []

    private enum CodingKeys: String, CodingKey {
        case id, name, headline, subheadline, logoUri, accent, frame
        case headlineX, headlineY, subheadlineX, subheadlineY, logoX, logoY
        case nameX, nameY, headlineScale, subheadlineScale, logoScale, nameScale
        case headlineRotation, subheadlineRotation, logoRotation
        case headlineOpacity, subheadlineOpacity, logoOpacity, additionalLogos
    }

    init(
        id: String = UUID().uuidString,
        name: String = "Event",
        headline: String = "",
        subheadline: String = "",
        logoUri: String = "",
        accent: Int = Int(Int32(bitPattern: 0xff69b6ff)),
        frame: Bool = false,
        headlineX: Float = 0.5,
        headlineY: Float = 0.7,
        subheadlineX: Float = 0.5,
        subheadlineY: Float = 0.8,
        logoX: Float = 0.13,
        logoY: Float = 0.77,
        nameX: Float = 0.18,
        nameY: Float = 0.08,
        headlineScale: Float = 1,
        subheadlineScale: Float = 1,
        logoScale: Float = 1,
        nameScale: Float = 1,
        headlineRotation: Float = 0,
        subheadlineRotation: Float = 0,
        logoRotation: Float = 0,
        headlineOpacity: Float = 1,
        subheadlineOpacity: Float = 1,
        logoOpacity: Float = 1,
        additionalLogos: [PhotographyTemplateLogo] = []
    ) {
        self.id = id
        self.name = name
        self.headline = headline
        self.subheadline = subheadline
        self.logoUri = logoUri
        self.accent = accent
        self.frame = frame
        self.headlineX = headlineX
        self.headlineY = headlineY
        self.subheadlineX = subheadlineX
        self.subheadlineY = subheadlineY
        self.logoX = logoX
        self.logoY = logoY
        self.nameX = nameX
        self.nameY = nameY
        self.headlineScale = headlineScale
        self.subheadlineScale = subheadlineScale
        self.logoScale = logoScale
        self.nameScale = nameScale
        self.headlineRotation = headlineRotation
        self.subheadlineRotation = subheadlineRotation
        self.logoRotation = logoRotation
        self.headlineOpacity = headlineOpacity
        self.subheadlineOpacity = subheadlineOpacity
        self.logoOpacity = logoOpacity
        self.additionalLogos = additionalLogos
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? "Event"
        headline = try values.decodeIfPresent(String.self, forKey: .headline) ?? ""
        subheadline = try values.decodeIfPresent(String.self, forKey: .subheadline) ?? ""
        logoUri = try values.decodeIfPresent(String.self, forKey: .logoUri) ?? ""
        accent = try values.decodeIfPresent(Int.self, forKey: .accent)
            ?? Int(Int32(bitPattern: 0xff69b6ff))
        frame = try values.decodeIfPresent(Bool.self, forKey: .frame) ?? false
        headlineX = try values.decodeIfPresent(Float.self, forKey: .headlineX) ?? 0.5
        headlineY = try values.decodeIfPresent(Float.self, forKey: .headlineY) ?? 0.7
        subheadlineX = try values.decodeIfPresent(Float.self, forKey: .subheadlineX) ?? 0.5
        subheadlineY = try values.decodeIfPresent(Float.self, forKey: .subheadlineY) ?? 0.8
        logoX = try values.decodeIfPresent(Float.self, forKey: .logoX) ?? 0.13
        logoY = try values.decodeIfPresent(Float.self, forKey: .logoY) ?? 0.77
        nameX = try values.decodeIfPresent(Float.self, forKey: .nameX) ?? 0.18
        nameY = try values.decodeIfPresent(Float.self, forKey: .nameY) ?? 0.08
        headlineScale = try values.decodeIfPresent(Float.self, forKey: .headlineScale) ?? 1
        subheadlineScale = try values.decodeIfPresent(Float.self, forKey: .subheadlineScale) ?? 1
        logoScale = try values.decodeIfPresent(Float.self, forKey: .logoScale) ?? 1
        nameScale = try values.decodeIfPresent(Float.self, forKey: .nameScale) ?? 1
        headlineRotation = try values.decodeIfPresent(Float.self, forKey: .headlineRotation) ?? 0
        subheadlineRotation = try values.decodeIfPresent(Float.self, forKey: .subheadlineRotation) ?? 0
        logoRotation = try values.decodeIfPresent(Float.self, forKey: .logoRotation) ?? 0
        headlineOpacity = try values.decodeIfPresent(Float.self, forKey: .headlineOpacity) ?? 1
        subheadlineOpacity = try values.decodeIfPresent(Float.self, forKey: .subheadlineOpacity) ?? 1
        logoOpacity = try values.decodeIfPresent(Float.self, forKey: .logoOpacity) ?? 1
        additionalLogos = try values.decodeIfPresent(
            [PhotographyTemplateLogo].self,
            forKey: .additionalLogos
        ) ?? []
    }
}

final class PhotographyPreviewView: UIView {
    private let cameraPreviewLayer = AVCaptureVideoPreviewLayer()

    var session: AVCaptureSession? {
        didSet { cameraPreviewLayer.session = session }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        cameraPreviewLayer.videoGravity = .resizeAspectFill
        layer.addSublayer(cameraPreviewLayer)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .black
        cameraPreviewLayer.videoGravity = .resizeAspectFill
        layer.addSublayer(cameraPreviewLayer)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        cameraPreviewLayer.frame = bounds
    }
}

struct PhotographyPreviewRepresentable: UIViewRepresentable {
    let previewView: PhotographyPreviewView

    func makeUIView(context: Context) -> PhotographyPreviewView {
        previewView
    }

    func updateUIView(_ uiView: PhotographyPreviewView, context: Context) {}
}

final class PhotographyManager: NSObject, ObservableObject,
                                AVCapturePhotoCaptureDelegate {
    @Published private(set) var status = "Photography stopped"
    @Published private(set) var errorMessage: String?
    @Published private(set) var items: [PhotographyItem] = []
    @Published private(set) var templates: [PhotographyEventTemplate] = []
    @Published var selectedTemplateID: String? {
        didSet {
            UserDefaults.standard.set(
                selectedTemplateID,
                forKey: "com.masterswitcher.photography.selected-template"
            )
        }
    }
    @Published var selectedFilter: PhotographyFilter = .original
    @Published var position: AVCaptureDevice.Position = .back

    var hasPremiumProvider: () -> Bool = { false }

    let previewView = PhotographyPreviewView()
    private let sessionQueue = DispatchQueue(
        label: "com.masterswitcher.photography",
        qos: .userInitiated
    )
    private let session = AVCaptureSession()
    private var input: AVCaptureDeviceInput?
    private var photoOutput = AVCapturePhotoOutput()
    private var active = false
    private let context = CIContext(options: [.useSoftwareRenderer: false,
                                                .cacheIntermediates: false])
    private let rootURL: URL
    private let templatesURL: URL
    private let templateAssetStore: GraphicsTemplateAssetStore

    override init() {
        let documents = FileManager.default.urls(for: .documentDirectory,
                                                 in: .userDomainMask)[0]
        rootURL = documents.appendingPathComponent("SMStudio/Photos",
                                                   isDirectory: true)
        let studioRoot = documents.appendingPathComponent("SMStudio", isDirectory: true)
        templatesURL = studioRoot.appendingPathComponent("photography-templates.json")
        templateAssetStore = GraphicsTemplateAssetStore(
            directoryURL: studioRoot.appendingPathComponent(
                "PhotographyAssets",
                isDirectory: true
            )
        )
        super.init()
        do {
            try FileManager.default.createDirectory(
                at: rootURL,
                withIntermediateDirectories: true
            )
            try FileManager.default.createDirectory(
                at: templatesURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            loadTemplates()
        } catch {
            errorMessage = "Unable to initialize the photography library: \(error.localizedDescription)"
        }
        let savedTemplateID = UserDefaults.standard.string(
            forKey: "com.masterswitcher.photography.selected-template"
        )
        selectedTemplateID = savedTemplateID.flatMap { savedID in
            templates.first(where: { $0.id == savedID })?.id
        } ?? templates.first?.id
        refresh()
    }

    var selectedTemplate: PhotographyEventTemplate {
        templates.first(where: { $0.id == selectedTemplateID })
            ?? templates.first
            ?? PhotographyEventTemplate()
    }

    func selectTemplate(_ id: String) {
        guard templates.contains(where: { $0.id == id }) else {
            errorMessage = "The selected photography template is unavailable."
            return
        }
        selectedTemplateID = id
    }

    func saveTemplate(_ template: PhotographyEventTemplate) {
        guard !template.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              Self.isValid(template) else {
            errorMessage = "Photography templates need a name and valid overlay positions."
            return
        }
        if let index = templates.firstIndex(where: { $0.id == template.id }) {
            templates[index] = template
        } else {
            guard templates.count < 100 else {
                errorMessage = "The photography template library is full."
                return
            }
            templates.append(template)
        }
        selectedTemplateID = template.id
        persistTemplates()
    }

    func createTemplate() -> PhotographyEventTemplate {
        PhotographyEventTemplate()
    }

    func deleteSelectedTemplate() {
        guard let selectedTemplateID,
              templates.count > 1,
              templates.contains(where: { $0.id == selectedTemplateID }) else {
            errorMessage = "Keep at least one photography template."
            return
        }
        templates.removeAll { $0.id == selectedTemplateID }
        self.selectedTemplateID = templates.first?.id
        persistTemplates()
    }

    func importTemplateLogo(from url: URL) throws -> String {
        let accessGranted = url.startAccessingSecurityScopedResource()
        defer {
            if accessGranted { url.stopAccessingSecurityScopedResource() }
        }
        let asset = try templateAssetStore.importImage(from: url)
        return asset.relativePath
    }

    func exportSelectedTemplate() throws -> URL {
        try exportTemplate(selectedTemplate)
    }

    func exportTemplate(_ template: PhotographyEventTemplate) throws -> URL {
        var seenLogoReferences = Set<String>()
        let logoReferences = ([template.logoUri] + template.additionalLogos.map(\.uri))
            .filter { !$0.isEmpty && seenLogoReferences.insert($0).inserted }
        let assetURLs = try logoReferences.map { reference in
            (reference, try templateAssetStore.resolve(reference))
        }
        var object = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(template)
        ) as? [String: Any]
        guard var manifest = object else {
            throw Self.templateError("Unable to encode the photography template.")
        }
        var assetNames: [String: String] = [:]
        for (index, item) in assetURLs.enumerated() {
            let ext = item.1.pathExtension.lowercased()
            let assetName = "assets/logo-\(index).\(ext)"
            assetNames[item.0] = assetName
        }
        manifest["logoUri"] = template.logoUri.isEmpty
            ? ""
            : assetNames[template.logoUri] ?? ""
        if var logos = manifest["additionalLogos"] as? [[String: Any]] {
            for index in logos.indices {
                let uri = logos[index]["uri"] as? String ?? ""
                logos[index]["uri"] = assetNames[uri] ?? ""
            }
            manifest["additionalLogos"] = logos
        }

        let temporaryRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-photo-template-\(UUID().uuidString)",
                                    isDirectory: true)
        try FileManager.default.createDirectory(
            at: temporaryRoot,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: temporaryRoot) }
        let manifestURL = temporaryRoot.appendingPathComponent("template.json")
        try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
            .write(to: manifestURL, options: .atomic)
        let safeName = template.name
            .replacingOccurrences(of: #"[^A-Za-z0-9._-]+"#, with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let archiveURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safeName.isEmpty ? "SMStudio-photo-template" : safeName)-\(UUID().uuidString).smphototemplate")
        let archive = try Archive(url: archiveURL, accessMode: .create)
        try archive.addEntry(
            with: "template.json",
            fileURL: manifestURL,
            compressionMethod: .deflate
        )
        for (reference, assetURL) in assetURLs {
            guard let archivePath = assetNames[reference] else { continue }
            try archive.addEntry(
                with: archivePath,
                fileURL: assetURL,
                compressionMethod: .deflate
            )
        }
        return archiveURL
    }

    func importTemplateArchive(from url: URL) throws {
        let accessGranted = url.startAccessingSecurityScopedResource()
        defer {
            if accessGranted { url.stopAccessingSecurityScopedResource() }
        }
        let archive = try Archive(url: url, accessMode: .read)
        let entries = Array(archive)
        guard entries.count <= 129,
              let manifestEntry = entries.first(where: { $0.path == "template.json" }),
              entries.filter({ $0.path == "template.json" }).count == 1,
              manifestEntry.type == .file,
              manifestEntry.uncompressedSize <= 1_048_576 else {
            throw Self.templateError("The photography template archive is invalid or too large.")
        }
        var manifestData = Data()
        try archive.extract(manifestEntry) { chunk in
            guard manifestData.count <= 1_048_576 - chunk.count else {
                throw Self.templateError("The photography template manifest is too large.")
            }
            manifestData.append(chunk)
        }
        guard var object = try JSONSerialization.jsonObject(with: manifestData) as? [String: Any] else {
            throw Self.templateError("The photography template manifest is invalid.")
        }
        var referencedAssets = Set<String>()
        if let logo = object["logoUri"] as? String, !logo.isEmpty {
            referencedAssets.insert(logo)
        }
        if let logos = object["additionalLogos"] as? [[String: Any]] {
            for logo in logos {
                if let uri = logo["uri"] as? String, !uri.isEmpty {
                    referencedAssets.insert(uri)
                }
            }
        }
        var importedAssets: [String: String] = [:]
        for entry in entries where entry.path != "template.json" {
            guard entry.type == .file,
                  entry.path.hasPrefix("assets/"),
                  !entry.path.dropFirst("assets/".count).contains("/"),
                  referencedAssets.contains(entry.path),
                  entry.uncompressedSize <= UInt64(GraphicsTemplateAssetStore.maximumImageBytes),
                  importedAssets[entry.path] == nil else {
                throw Self.templateError("The photography archive contains an unexpected asset.")
            }
            var data = Data()
            try archive.extract(entry) { chunk in
                guard data.count <= GraphicsTemplateAssetStore.maximumImageBytes - chunk.count else {
                    throw Self.templateError("A photography template image is too large.")
                }
                data.append(chunk)
            }
            let fileName = URL(fileURLWithPath: entry.path).lastPathComponent
            let asset = try templateAssetStore.importImage(
                data: data,
                expectedExtension: URL(fileURLWithPath: fileName).pathExtension
            )
            importedAssets[entry.path] = asset.relativePath
        }
        guard Set(importedAssets.keys) == referencedAssets else {
            throw Self.templateError("The photography archive is missing a referenced logo.")
        }
        if let logo = object["logoUri"] as? String, !logo.isEmpty {
            object["logoUri"] = importedAssets[logo]
        }
        if var logos = object["additionalLogos"] as? [[String: Any]] {
            for index in logos.indices {
                let uri = logos[index]["uri"] as? String ?? ""
                if !uri.isEmpty { logos[index]["uri"] = importedAssets[uri] }
            }
            object["additionalLogos"] = logos
        }
        let data = try JSONSerialization.data(withJSONObject: object)
        let template = try JSONDecoder().decode(PhotographyEventTemplate.self, from: data)
        saveTemplate(template)
        if errorMessage != nil {
            throw Self.templateError(errorMessage ?? "Unable to save the imported template.")
        }
    }

    func logoImage(for reference: String) -> UIImage? {
        guard !reference.isEmpty,
              let url = try? templateAssetStore.resolve(reference) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    func start() {
        guard !active else { return }
        guard hasPremiumProvider() else {
            status = "Premium access required"
            errorMessage = "Photography is available to Premium users."
            return
        }
        errorMessage = nil
        status = "Requesting camera permission"
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            guard let self else { return }
            guard granted else {
                DispatchQueue.main.async {
                    self.status = "Camera permission denied"
                    self.errorMessage = "Camera permission is required for photography."
                }
                return
            }
            self.sessionQueue.async {
                self.configureSession()
            }
        }
    }

    func stop() {
        active = false
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.session.stopRunning()
            self.session.inputs.forEach { self.session.removeInput($0) }
            self.session.outputs.forEach { self.session.removeOutput($0) }
            DispatchQueue.main.async {
                self.status = "Photography stopped"
                self.previewView.session = nil
            }
        }
    }

    func switchCamera() {
        guard hasPremiumProvider() else {
            status = "Premium access required"
            errorMessage = "Photography is available to Premium users."
            return
        }
        errorMessage = nil
        let nextPosition = position == .back ? AVCaptureDevice.Position.front : .back
        position = nextPosition
        guard active else { return }
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.session.stopRunning()
            self.configureSession()
        }
    }

    func capture() {
        guard hasPremiumProvider() else {
            status = "Premium access required"
            errorMessage = "Photography is available to Premium users."
            return
        }
        errorMessage = nil
        guard active else { return }
        sessionQueue.async { [weak self] in
            guard let self else { return }
            let settings = AVCapturePhotoSettings()
            settings.flashMode = .off
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    func delete(_ item: PhotographyItem) {
        try? FileManager.default.removeItem(at: item.url)
        refresh()
    }

    func refresh() {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        items = urls.compactMap { url in
            guard url.pathExtension.lowercased() == "jpg" else { return nil }
            let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
            return PhotographyItem(id: UUID(), url: url, createdAt: date)
        }.sorted { $0.createdAt > $1.createdAt }
    }

    private func configureSession() {
        do {
            session.beginConfiguration()
            session.sessionPreset = .photo
            session.inputs.forEach { session.removeInput($0) }
            session.outputs.forEach { session.removeOutput($0) }

            let discovery = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInWideAngleCamera,
                              .builtInTelephotoCamera,
                              .builtInUltraWideCamera,
                              .builtInDualCamera,
                              .builtInDualWideCamera,
                              .builtInTripleCamera],
                mediaType: .video,
                position: position
            )
            guard let device = discovery.devices.first else {
                throw NSError(domain: "Photography", code: 1,
                              userInfo: [NSLocalizedDescriptionKey:
                                "No camera is available for photography."])
            }
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else { throw NSError(domain: "Photography", code: 2) }
            session.addInput(input)
            guard session.canAddOutput(photoOutput) else {
                throw NSError(domain: "Photography", code: 3)
            }
            session.addOutput(photoOutput)
            session.commitConfiguration()
            session.startRunning()
            self.active = session.isRunning
            DispatchQueue.main.async {
                self.previewView.session = self.session
                self.status = self.active ? "Photography ready" : "Photography unavailable"
                self.errorMessage = nil
            }

        } catch {
            session.commitConfiguration()
            DispatchQueue.main.async {
                self.previewView.session = nil
                self.status = "Photography unavailable"
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        if let error {
            DispatchQueue.main.async {
                self.errorMessage = error.localizedDescription
                self.status = "Photo capture failed"
            }
            return
        }
        guard let jpeg = photo.fileDataRepresentation(),
              let source = CIImage(data: jpeg),
              let cgImage = applyFilter(source) else { return }
        guard let composedImage = applyTemplate(selectedTemplate, over: cgImage) else { return }
        let uiImage = UIImage(cgImage: composedImage)
        guard let filteredJPEG = uiImage.jpegData(compressionQuality: 0.92) else { return }
        let file = rootURL.appendingPathComponent(
            "Photo-\(DateFormatter.smStudioFilename.string(from: Date())).jpg"
        )
        do {
            try filteredJPEG.write(to: file, options: .atomic)
            DispatchQueue.main.async {
                self.refresh()
                self.status = "Photo saved"
            }
        } catch {
            DispatchQueue.main.async {
                self.errorMessage = error.localizedDescription
                self.status = "Photo capture failed"
            }
        }
    }

    private func loadTemplates() {
        guard FileManager.default.fileExists(atPath: templatesURL.path) else {
            templates = [PhotographyEventTemplate()]
            persistTemplates()
            return
        }
        do {
            let data = try Data(contentsOf: templatesURL)
            let saved = try JSONDecoder().decode([PhotographyEventTemplate].self, from: data)
            guard !saved.isEmpty, saved.count <= 100,
                  saved.allSatisfy(Self.isValid) else {
                throw Self.templateError("Saved photography templates failed validation.")
            }
            templates = saved
        } catch {
            templates = [PhotographyEventTemplate()]
            errorMessage = "Unable to load saved photography templates: \(error.localizedDescription)"
        }
    }

    private func persistTemplates() {
        do {
            let data = try JSONEncoder().encode(templates)
            try data.write(to: templatesURL, options: .atomic)
            errorMessage = nil
        } catch {
            errorMessage = "Unable to save photography templates: \(error.localizedDescription)"
        }
    }

    private static func isValid(_ template: PhotographyEventTemplate) -> Bool {
        func validPosition(_ value: Float) -> Bool {
            value.isFinite && (0...1).contains(value)
        }
        func validScale(_ value: Float) -> Bool {
            value.isFinite && (0.5...3).contains(value)
        }
        func validOpacity(_ value: Float) -> Bool {
            value.isFinite && (0.1...1).contains(value)
        }
        func validRotation(_ value: Float) -> Bool {
            value.isFinite && (-180...180).contains(value)
        }
        return !template.id.isEmpty
            && template.name.count <= 120
            && template.headline.count <= 240
            && template.subheadline.count <= 240
            && validPosition(template.headlineX) && validPosition(template.headlineY)
            && validPosition(template.subheadlineX) && validPosition(template.subheadlineY)
            && validPosition(template.logoX) && validPosition(template.logoY)
            && validPosition(template.nameX) && validPosition(template.nameY)
            && validScale(template.headlineScale) && validScale(template.subheadlineScale)
            && validScale(template.logoScale) && validScale(template.nameScale)
            && validOpacity(template.headlineOpacity)
            && validOpacity(template.subheadlineOpacity)
            && validOpacity(template.logoOpacity)
            && validRotation(template.headlineRotation)
            && validRotation(template.subheadlineRotation)
            && validRotation(template.logoRotation)
            && template.additionalLogos.count <= 16
            && template.additionalLogos.allSatisfy {
                validPosition($0.x) && validPosition($0.y)
                    && validScale($0.scale) && validOpacity($0.opacity)
                    && validRotation($0.rotation) && !$0.uri.isEmpty
            }
    }

    private func applyTemplate(
        _ template: PhotographyEventTemplate,
        over source: CGImage
    ) -> CGImage? {
        guard !template.headline.isEmpty || !template.subheadline.isEmpty
                || !template.name.isEmpty || template.frame
                || !template.logoUri.isEmpty || !template.additionalLogos.isEmpty else {
            return source
        }
        let size = CGSize(width: source.width, height: source.height)
        let renderer = UIGraphicsImageRenderer(size: size)
        let result = renderer.image { rendererContext in
            let context = rendererContext.cgContext
            UIImage(cgImage: source).draw(in: CGRect(origin: .zero, size: size))
            let color = Self.uiColor(argb: template.accent)
            if template.frame {
                context.setStrokeColor(color.cgColor)
                context.setLineWidth(max(4, size.width * 0.008))
                context.stroke(
                    CGRect(
                        x: size.width * 0.035,
                        y: size.height * 0.035,
                        width: size.width * 0.93,
                        height: size.height * 0.93
                    )
                )
                context.setFillColor(color.cgColor)
                context.fill(CGRect(x: 0, y: size.height * 0.85,
                                    width: size.width, height: size.height * 0.15))
            }
            drawTemplateText(
                template.name,
                center: CGPoint(x: CGFloat(template.nameX) * size.width,
                                y: CGFloat(template.nameY) * size.height),
                scale: template.nameScale,
                opacity: 1,
                rotation: 0,
                color: .white,
                size: size,
                context: context
            )
            drawTemplateText(
                template.headline,
                center: CGPoint(x: CGFloat(template.headlineX) * size.width,
                                y: CGFloat(template.headlineY) * size.height),
                scale: template.headlineScale,
                opacity: template.headlineOpacity,
                rotation: template.headlineRotation,
                color: color,
                size: size,
                context: context
            )
            drawTemplateText(
                template.subheadline,
                center: CGPoint(x: CGFloat(template.subheadlineX) * size.width,
                                y: CGFloat(template.subheadlineY) * size.height),
                scale: template.subheadlineScale,
                opacity: template.subheadlineOpacity,
                rotation: template.subheadlineRotation,
                color: .white,
                size: size,
                context: context
            )
            drawTemplateLogo(
                template.logoUri,
                center: CGPoint(x: CGFloat(template.logoX) * size.width,
                                y: CGFloat(template.logoY) * size.height),
                scale: template.logoScale,
                opacity: template.logoOpacity,
                rotation: template.logoRotation,
                size: size,
                context: context
            )
            for logo in template.additionalLogos {
                drawTemplateLogo(
                    logo.uri,
                    center: CGPoint(x: CGFloat(logo.x) * size.width,
                                    y: CGFloat(logo.y) * size.height),
                    scale: logo.scale,
                    opacity: logo.opacity,
                    rotation: logo.rotation,
                    size: size,
                    context: context
                )
            }
        }
        return result.cgImage
    }

    private func drawTemplateText(
        _ text: String,
        center: CGPoint,
        scale: Float,
        opacity: Float,
        rotation: Float,
        color: UIColor,
        size: CGSize,
        context: CGContext
    ) {
        guard !text.isEmpty else { return }
        let fontSize = max(18, size.width * 0.035 * CGFloat(scale))
        let bounds = CGRect(
            x: -size.width * 0.42,
            y: -fontSize,
            width: size.width * 0.84,
            height: fontSize * 2.4
        )
        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        context.rotate(by: CGFloat(rotation) * .pi / 180)
        context.setAlpha(CGFloat(opacity))
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: fontSize),
            .foregroundColor: color,
            .paragraphStyle: paragraph,
            .strokeColor: UIColor.black.withAlphaComponent(0.7),
            .strokeWidth: -2
        ]
        (text as NSString).draw(
            in: bounds,
            withAttributes: attributes
        )
        context.restoreGState()
    }

    private func drawTemplateLogo(
        _ reference: String,
        center: CGPoint,
        scale: Float,
        opacity: Float,
        rotation: Float,
        size: CGSize,
        context: CGContext
    ) {
        guard let image = logoImage(for: reference) else { return }
        let width = size.width * 0.18 * CGFloat(scale)
        let height = width * image.size.height / max(image.size.width, 1)
        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        context.rotate(by: CGFloat(rotation) * .pi / 180)
        context.setAlpha(CGFloat(opacity))
        image.draw(in: CGRect(x: -width / 2, y: -height / 2,
                              width: width, height: height))
        context.restoreGState()
    }

    private static func uiColor(argb: Int) -> UIColor {
        let value = UInt32(truncatingIfNeeded: argb)
        return UIColor(
            red: CGFloat((value >> 16) & 0xff) / 255,
            green: CGFloat((value >> 8) & 0xff) / 255,
            blue: CGFloat(value & 0xff) / 255,
            alpha: CGFloat((value >> 24) & 0xff) / 255
        )
    }

    private static func templateError(_ message: String) -> NSError {
        NSError(
            domain: "PhotographyTemplate",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: message]
        )
    }

    private func applyFilter(_ image: CIImage) -> CGImage? {
        var filtered = image
        switch selectedFilter {
        case .original:
            break
        case .warm:
            if let filter = CIFilter(name: "CISepiaTone") {
                filter.setValue(image, forKey: kCIInputImageKey)
                filter.setValue(0.35, forKey: kCIInputIntensityKey)
                filtered = filter.outputImage ?? image
            }
        case .monochrome:
            if let filter = CIFilter(name: "CIColorControls") {
                filter.setValue(image, forKey: kCIInputImageKey)
                filter.setValue(0.0, forKey: kCIInputSaturationKey)
                filtered = filter.outputImage ?? image
            }
        case .vivid:
            if let filter = CIFilter(name: "CIColorControls") {
                filter.setValue(image, forKey: kCIInputImageKey)
                filter.setValue(1.35, forKey: kCIInputContrastKey)
                filter.setValue(1.35, forKey: kCIInputSaturationKey)
                filtered = filter.outputImage ?? image
            }
        case .cool:
            if let filter = CIFilter(name: "CITemperatureAndTint") {
                filter.setValue(image, forKey: kCIInputImageKey)
                filter.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
                filter.setValue(CIVector(x: 5200, y: 0), forKey: "inputTargetNeutral")
                filtered = filter.outputImage ?? image
            }
        case .negative:
            if let filter = CIFilter(name: "CIColorInvert") {
                filter.setValue(image, forKey: kCIInputImageKey)
                filtered = filter.outputImage ?? image
            }
        }
        return context.createCGImage(filtered, from: filtered.extent)
    }
}

final class BackgroundMusicManager: ObservableObject {
    @Published private(set) var status = "No background music"
    @Published private(set) var errorMessage: String?
    @Published private(set) var interruptionStatus = "Audio focus available"
    @Published var volume: Float = 1
    @Published private(set) var isPlaying = false
    private var player: AVAudioPlayer?
    private var interruptionObserver: NSObjectProtocol?
    private var wasPlayingBeforeInterruption = false

    init() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleInterruption(notification)
        }
    }

    deinit {
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
    }

    func load(url: URL) {
        let accessGranted = url.startAccessingSecurityScopedResource()
        defer {
            if accessGranted { url.stopAccessingSecurityScopedResource() }
        }
        do {
            player = try AVAudioPlayer(contentsOf: url)
            player?.prepareToPlay()
            player?.numberOfLoops = -1
            player?.volume = volume
            status = url.deletingPathExtension().lastPathComponent
            errorMessage = nil
        } catch {
            player?.stop()
            player = nil
            isPlaying = false
            status = "Unable to load background music"
            errorMessage = error.localizedDescription
        }
    }

    func play() {
        guard let player else {
            status = "Choose a music file before playback"
            errorMessage = status
            isPlaying = false
            return
        }
        guard player.play() else {
            status = "Unable to start music playback"
            errorMessage = status
            isPlaying = false
            return
        }
        isPlaying = true
        errorMessage = nil
    }

    func pause() {
        player?.pause()
        isPlaying = false
        wasPlayingBeforeInterruption = false
    }

    func stop() {
        player?.stop()
        player?.currentTime = 0
        isPlaying = false
        wasPlayingBeforeInterruption = false
    }

    func setVolume(_ value: Float) {
        volume = min(max(value, 0), 1)
        player?.volume = volume
    }

    private func handleInterruption(_ notification: Notification) {
        guard let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
        switch type {
        case .began:
            wasPlayingBeforeInterruption = isPlaying
            if isPlaying {
                player?.pause()
                isPlaying = false
            }
            interruptionStatus = "Paused for an audio interruption"
        case .ended:
            let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let shouldResume = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
                .contains(.shouldResume)
            interruptionStatus = "Audio focus available"
            guard wasPlayingBeforeInterruption, shouldResume else {
                wasPlayingBeforeInterruption = false
                return
            }
            wasPlayingBeforeInterruption = false
            play()
        @unknown default:
            wasPlayingBeforeInterruption = false
        }
    }
}

private extension DateFormatter {
    static let smStudioFilename: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()
}
