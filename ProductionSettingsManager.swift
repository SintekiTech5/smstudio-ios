import Combine
import Foundation

struct ProductionPreferences: Codable, Equatable {
    var resolutionWidth: Int
    var resolutionHeight: Int
    var frameRate: Int
    var selectedLayout: String
    var localMirrorEnabled: Bool
    var graphicsEnabled: Bool
    var autopilotEnabled: Bool
    var autopilotIntervalSeconds: Int
    var monitorAudioEnabled: Bool
    var recordingDailyLimitSeconds: Int?

    init(resolutionWidth: Int,
         resolutionHeight: Int,
         frameRate: Int,
         selectedLayout: String,
         localMirrorEnabled: Bool,
         graphicsEnabled: Bool,
         autopilotEnabled: Bool,
         autopilotIntervalSeconds: Int,
         monitorAudioEnabled: Bool,
         recordingDailyLimitSeconds: Int?) {
        self.resolutionWidth = resolutionWidth
        self.resolutionHeight = resolutionHeight
        self.frameRate = frameRate
        self.selectedLayout = selectedLayout
        self.localMirrorEnabled = localMirrorEnabled
        self.graphicsEnabled = graphicsEnabled
        self.autopilotEnabled = autopilotEnabled
        self.autopilotIntervalSeconds = autopilotIntervalSeconds
        self.monitorAudioEnabled = monitorAudioEnabled
        self.recordingDailyLimitSeconds = recordingDailyLimitSeconds
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self.defaults
        resolutionWidth = try values.decodeIfPresent(Int.self, forKey: .resolutionWidth)
            ?? defaults.resolutionWidth
        resolutionHeight = try values.decodeIfPresent(Int.self, forKey: .resolutionHeight)
            ?? defaults.resolutionHeight
        frameRate = try values.decodeIfPresent(Int.self, forKey: .frameRate)
            ?? defaults.frameRate
        selectedLayout = try values.decodeIfPresent(String.self, forKey: .selectedLayout)
            ?? defaults.selectedLayout
        localMirrorEnabled = try values.decodeIfPresent(Bool.self, forKey: .localMirrorEnabled)
            ?? defaults.localMirrorEnabled
        graphicsEnabled = try values.decodeIfPresent(Bool.self, forKey: .graphicsEnabled)
            ?? defaults.graphicsEnabled
        autopilotEnabled = try values.decodeIfPresent(Bool.self, forKey: .autopilotEnabled)
            ?? defaults.autopilotEnabled
        autopilotIntervalSeconds = try values.decodeIfPresent(
            Int.self,
            forKey: .autopilotIntervalSeconds
        ) ?? defaults.autopilotIntervalSeconds
        monitorAudioEnabled = try values.decodeIfPresent(Bool.self, forKey: .monitorAudioEnabled)
            ?? defaults.monitorAudioEnabled
        recordingDailyLimitSeconds = try values.decodeIfPresent(
            Int.self,
            forKey: .recordingDailyLimitSeconds
        ) ?? defaults.recordingDailyLimitSeconds
    }

    static let defaults = ProductionPreferences(
        resolutionWidth: 1920,
        resolutionHeight: 1080,
        frameRate: 30,
        selectedLayout: "full",
        localMirrorEnabled: true,
        graphicsEnabled: true,
        autopilotEnabled: false,
        autopilotIntervalSeconds: 15,
        monitorAudioEnabled: false,
        recordingDailyLimitSeconds: 600
    )
}

final class ProductionSettingsManager: ObservableObject {
    @Published var preferences: ProductionPreferences
    @Published private(set) var errorMessage: String?

    private let storageURL: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory,
                                                 in: .userDomainMask)[0]
        storageURL = documents.appendingPathComponent(
            "SMStudio/production-settings.json"
        )
        guard FileManager.default.fileExists(atPath: storageURL.path) else {
            preferences = .defaults
            return
        }
        do {
            let data = try Data(contentsOf: storageURL)
            preferences = try JSONDecoder().decode(ProductionPreferences.self,
                                                   from: data)
        } catch {
            preferences = .defaults
            errorMessage = "Unable to load saved production settings: \(error.localizedDescription)"
        }
    }

    func save() {
        preferences.resolutionWidth = preferences.resolutionWidth >= 1280
            ? preferences.resolutionWidth
            : 1280
        preferences.resolutionHeight = preferences.resolutionHeight >= 720
            ? preferences.resolutionHeight
            : 720
        preferences.frameRate = preferences.frameRate.clamped(to: 24...30)
        preferences.autopilotIntervalSeconds =
            preferences.autopilotIntervalSeconds.clamped(to: 5...3600)
        do {
            try FileManager.default.createDirectory(
                at: storageURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(preferences)
            try data.write(to: storageURL, options: .atomic)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func reset() {
        preferences = .defaults
        save()
    }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
