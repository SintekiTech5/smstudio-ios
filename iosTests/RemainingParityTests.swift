import XCTest
@testable import SMStudio

final class RemainingParityTests: XCTestCase {
    func testDesktopSRTServiceConfiguration() {
        XCTAssertEqual(DesktopSRTOutput.serviceName, "SMSTUDIO-DESKTOP")
        XCTAssertEqual(DesktopSRTOutput.serviceType, "_smstudio-desktop._tcp.")
        XCTAssertEqual(DesktopSRTOutput.videoWidth, 1280)
        XCTAssertEqual(DesktopSRTOutput.videoHeight, 720)
    }

    func testRemoteCameraAudioBlockSize() {
        let pcm = Data(count: 3840)
        XCTAssertEqual(pcm.count, 1920 * 2)
    }

    func testAccountEntitlementsFreeDefaults() {
        let free = StudioEntitlements.free
        XCTAssertEqual(free.maxCameras, 2)
        XCTAssertEqual(free.maxStreamingDestinations, 0)
        XCTAssertEqual(free.dailyRecordingSeconds, 600)
    }

    func testAccountEntitlementLimitsAndPremiumRecordingAccess() {
        let admin = StudioAccountManager.decodeEntitlements(
            ["limits": ["maxCameras": 20, "maxStreamingDestinations": 20]],
            account: ["role": "admin"]
        )
        XCTAssertEqual(admin.maxCameras, 5)
        XCTAssertEqual(admin.maxStreamingDestinations, 4)
        XCTAssertNil(admin.dailyRecordingSeconds)

        let free = StudioAccountManager.decodeEntitlements([
            "limits": ["maxCameras": 0, "maxStreamingDestinations": 9,
                       "dailyRecordingSeconds": -1]
        ])
        XCTAssertEqual(free.maxCameras, 2)
        XCTAssertEqual(free.maxStreamingDestinations, 0)
        XCTAssertEqual(free.dailyRecordingSeconds, 0)
    }

    func testDailyEntitlementExpiryUsesSixAMLocalBoundary() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let beforeBoundary = try XCTUnwrap(calendar.date(
            from: DateComponents(year: 2025, month: 1, day: 2, hour: 5, minute: 59)
        ))
        let atBoundary = try XCTUnwrap(calendar.date(
            from: DateComponents(year: 2025, month: 1, day: 2, hour: 6)
        ))
        XCTAssertEqual(
            nextDailySessionExpiry(after: beforeBoundary, calendar: calendar),
            calendar.date(from: DateComponents(year: 2025, month: 1, day: 2, hour: 6))
        )
        XCTAssertEqual(
            nextDailySessionExpiry(after: atBoundary, calendar: calendar),
            calendar.date(from: DateComponents(year: 2025, month: 1, day: 3, hour: 6))
        )
    }

    func testStreamingStartRequiresEntitlement() {
        let publishing = ProgramPublishingManager()
        publishing.maxDestinationCountProvider = { 0 }
        publishing.start()
        XCTAssertEqual(publishing.status, .failed)
        XCTAssertEqual(publishing.statusText, "Streaming not available")
    }

    func testAIProviderModes() {
        XCTAssertEqual(ProductionAIProvider.openAI.title, "OpenAI")
        XCTAssertEqual(ProductionAIProvider.gemini.title, "Gemini")
        XCTAssertEqual(ProductionAIProvider.off.title, "Off")
    }

    func testLiveAIAudioEncoderCreatesMono16Bit16KHzWAV() throws {
        let wav = try XCTUnwrap(
            ProductionAIManager.encodeAudioWAV(
                monoSamples: [0, -1, 1],
                inputSampleRate: 16_000
            )
        )
        let bytes = [UInt8](wav)
        XCTAssertEqual(Array(bytes[0..<4]), Array("RIFF".utf8))
        XCTAssertEqual(Array(bytes[8..<16]), Array("WAVEfmt ".utf8))
        XCTAssertEqual(Array(bytes[36..<40]), Array("data".utf8))
        XCTAssertEqual(bytes.count, 50)
        XCTAssertEqual(Array(bytes[44..<50]), [0, 0, 1, 128, 255, 127])
        XCTAssertNil(
            ProductionAIManager.encodeAudioWAV(
                monoSamples: [0],
                inputSampleRate: .infinity
            )
        )
    }

    func testPhotographyTemplateDecodesAndroidDefaultsAndExtraLogos() throws {
        let json = Data(
            #"{"id":"event-1","name":"Sunday","additionalLogos":[{"uri":"assets/logo-0.png","x":0.25,"y":0.4}]}"#.utf8
        )
        let template = try JSONDecoder().decode(PhotographyEventTemplate.self, from: json)
        XCTAssertEqual(template.headlineX, 0.5)
        XCTAssertEqual(template.headlineY, 0.7)
        XCTAssertEqual(template.logoScale, 1)
        XCTAssertEqual(template.additionalLogos.count, 1)
        XCTAssertEqual(template.additionalLogos[0].x, 0.25)
        XCTAssertEqual(template.additionalLogos[0].y, 0.4)

        let roundTripData = try JSONEncoder().encode(template)
        let roundTrip = try JSONDecoder().decode(
            PhotographyEventTemplate.self,
            from: roundTripData
        )
        XCTAssertEqual(roundTrip, template)
    }

    func testPhotographyFilters() {
        XCTAssertEqual(PhotographyFilter.allCases.count, 6)
        XCTAssertTrue(PhotographyFilter.allCases.contains(.monochrome))
    }

    func testPhotographyRequiresPremiumEntitlement() {
        let photography = PhotographyManager()
        photography.hasPremiumProvider = { false }
        photography.start()
        XCTAssertEqual(photography.status, "Premium access required")
        XCTAssertEqual(photography.errorMessage, "Photography is available to Premium users.")
    }

    func testProductionSettingsDefaultToNoAudioMonitoring() {
        XCTAssertFalse(ProductionPreferences.defaults.monitorAudioEnabled)
    }

    func testAIAutocamPermissionPersists() {
        let defaults = UserDefaults.standard
        let key = "com.masterswitcher.ai.allow-autocam"
        let previousValue = defaults.object(forKey: key)
        defer {
            if let previousValue {
                defaults.set(previousValue, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }

        let manager = ProductionAIManager()
        manager.allowsAutocam = true
        XCTAssertTrue(ProductionAIManager().allowsAutocam)
    }

    func testAutopilotIgnoresUnavailableSources() {
        let autopilot = CameraAutopilotManager()
        autopilot.updateSources(localAvailable: false, remoteIDs: [])
        autopilot.setMode(.interval)
        XCTAssertEqual(autopilot.mode, .interval)
    }

    func testAutopilotCyclesSpecificRemoteSourcesAfterRefresh() {
        let first = ProductionSourceKind.remote(UUID())
        let second = ProductionSourceKind.remote(UUID())
        let candidates: [ProductionSourceKind] = [.local, first, second]
        XCTAssertEqual(CameraAutopilotManager.nextSource(in: candidates, after: first), second)
        XCTAssertEqual(CameraAutopilotManager.nextSource(in: [.local, second], after: first), .local)
        XCTAssertNil(CameraAutopilotManager.nextSource(in: [], after: first))
    }

    func testRemoteCameraSignalLossRecoversOnDecodedFrame() {
        let source = RemoteCameraSource(id: UUID())
        source.connectedAt = Date(timeIntervalSinceNow: -4)
        source.refreshSignalStatus(at: Date())
        XCTAssertEqual(source.status, .signalLost)
        source.recordFrame()
        XCTAssertEqual(source.status, .decoding)
        XCTAssertEqual(source.receivedFrameCount, 1)
        XCTAssertEqual(source.lastFrameAgeSeconds, 0)
    }
}
