import AVFoundation
import Foundation

struct CameraPreset: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var position: String
    var zoom: Float
    var exposureCompensation: Float
    var whiteBalanceKelvin: Int
    var iso: Float
    var shutterDenominator: Float
    var deviceID: String?
    var manualExposureEnabled: Bool?
    var exposureLocked: Bool?
    var manualFocusEnabled: Bool?
    var focusLocked: Bool?
    var focusPosition: Float?
    var whiteBalanceManual: Bool?
    var whiteBalanceMode: String?

    init(id: UUID = UUID(), name: String,
         position: AVCaptureDevice.Position,
         zoom: Float, exposureCompensation: Float,
         whiteBalanceKelvin: Int, iso: Float,
         shutterDenominator: Float, deviceID: String? = nil,
         manualExposureEnabled: Bool? = nil,
         exposureLocked: Bool? = nil,
         manualFocusEnabled: Bool? = nil, focusLocked: Bool? = nil,
         focusPosition: Float? = nil,
         whiteBalanceManual: Bool? = nil, whiteBalanceMode: String? = nil) {
        self.id = id
        self.name = name
        self.position = position == .front ? "front" : "back"
        self.zoom = zoom
        self.exposureCompensation = exposureCompensation
        self.whiteBalanceKelvin = whiteBalanceKelvin
        self.iso = iso
        self.shutterDenominator = shutterDenominator
        self.deviceID = deviceID
        self.manualExposureEnabled = manualExposureEnabled
        self.exposureLocked = exposureLocked
        self.manualFocusEnabled = manualFocusEnabled
        self.focusLocked = focusLocked
        self.focusPosition = focusPosition
        self.whiteBalanceManual = whiteBalanceManual
        self.whiteBalanceMode = whiteBalanceMode
    }
}

final class CameraPresetManager: ObservableObject {
    @Published private(set) var presets: [CameraPreset] = []
    @Published private(set) var errorMessage: String?

    private let storageURL: URL

    init(storageURL: URL? = nil) {
        let documents = FileManager.default.urls(for: .documentDirectory,
                                                 in: .userDomainMask)[0]
        self.storageURL = storageURL ?? documents.appendingPathComponent(
            "SMStudio/camera-presets.json"
        )
        load()
    }

    func save(_ preset: CameraPreset) {
        let cleaned = preset.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.count <= 80 else {
            errorMessage = "The camera preset name is invalid."
            return
        }
        var saved = preset
        saved.name = cleaned
        let previous = presets
        if let index = presets.firstIndex(where: { $0.id == preset.id }) {
            presets[index] = saved
        } else {
            presets.append(saved)
        }
        do {
            try persist()
            errorMessage = nil
        } catch {
            presets = previous
            errorMessage = "Unable to save camera preset: \(error.localizedDescription)"
        }
    }

    func delete(_ preset: CameraPreset) {
        let previous = presets
        presets.removeAll { $0.id == preset.id }
        do {
            try persist()
            errorMessage = nil
        } catch {
            presets = previous
            errorMessage = "Unable to delete camera preset: \(error.localizedDescription)"
        }
    }

    func presets(forDeviceID deviceID: String?) -> [CameraPreset] {
        guard let deviceID else { return [] }
        return presets.filter { $0.deviceID == deviceID }
    }

    func apply(_ preset: CameraPreset, camera: LocalCameraCapture) {
        if let deviceID = preset.deviceID, deviceID != camera.activeCameraID {
            camera.selectCamera(deviceID: deviceID)
        } else if preset.position == "front", camera.position != .front {
            camera.switchCamera()
        } else if preset.position == "back", camera.position != .back {
            camera.switchCamera()
        }
        if preset.manualFocusEnabled == true, let focusPosition = preset.focusPosition {
            camera.setManualFocus(position: focusPosition)
        } else {
            camera.setAutomaticFocus()
        }
        if let rawMode = preset.whiteBalanceMode,
           let mode = RemoteCameraWhiteBalancePreset(rawValue: rawMode) {
            if mode == .auto {
                camera.setAutomaticWhiteBalance()
            } else {
                camera.setWhiteBalanceKelvin(mode.temperature ?? preset.whiteBalanceKelvin)
            }
        } else if preset.whiteBalanceManual == false {
            camera.setAutomaticWhiteBalance()
        } else {
            camera.setWhiteBalanceKelvin(preset.whiteBalanceKelvin)
        }
        camera.setZoom(CGFloat(preset.zoom))
        if preset.manualExposureEnabled == false {
            camera.setAutomaticExposure()
            camera.setExposureCompensation(preset.exposureCompensation)
        } else {
            camera.setExposureCompensation(preset.exposureCompensation)
            camera.setISOAndShutter(
                iso: preset.iso,
                denominator: preset.shutterDenominator
            )
        }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else { return }
        do {
            let data = try Data(contentsOf: storageURL)
            presets = try JSONDecoder().decode([CameraPreset].self, from: data)
        } catch {
            errorMessage = "Unable to load camera presets: \(error.localizedDescription)"
        }
    }

    private func persist() throws {
        try FileManager.default.createDirectory(
            at: storageURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(presets)
        try data.write(to: storageURL, options: .atomic)
    }
}
